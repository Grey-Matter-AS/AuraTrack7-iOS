// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS) || os(macOS)
    import Foundation
    import Network
    import Security

    /// A frame link over a Network.framework connection: a 4-byte big-endian length, then the frame
    /// (docs/spec/sync.md rule 13).
    public final class NetworkChannel: SyncChannel, @unchecked Sendable {
        static let maxFrame = 32 * 1024 * 1024
        let connection: NWConnection
        private let queue: DispatchQueue
        /// A peer that goes quiet in the middle of a session is dropped after this long, so it
        /// never holds the session (and the next sync) for ever. A parameter for the tests.
        var readTimeout: TimeInterval = 30

        init(connection: NWConnection, queue: DispatchQueue) {
            self.connection = connection
            self.queue = queue
        }

        /// Starts the connection and waits until it is ready or fails (15 seconds at most).
        func open() async throws {
            let gate = OnceGate()
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, any Error>) in
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        gate.run { continuation.resume() }
                    case .failed, .cancelled, .waiting:
                        gate.run { continuation.resume(throwing: SyncError.channelClosed) }
                    default:
                        break
                    }
                }
                connection.start(queue: queue)
                queue.asyncAfter(deadline: .now() + 15) {
                    gate.run { continuation.resume(throwing: SyncError.channelClosed) }
                }
            }
        }

        public func send(_ frame: Data) async throws {
            var length = UInt32(frame.count).bigEndian
            let data = Data(bytes: &length, count: 4) + frame
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, any Error>) in
                connection.send(
                    content: data,
                    completion: .contentProcessed { error in
                        if error != nil {
                            continuation.resume(throwing: SyncError.channelClosed)
                        } else {
                            continuation.resume()
                        }
                    })
            }
        }

        private func read(_ count: Int) async throws -> Data {
            let gate = OnceGate()
            let connection = connection
            return try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: count, maximumLength: count) {
                    data, _, _, error in
                    gate.run {
                        if let data, data.count == count, error == nil {
                            continuation.resume(returning: data)
                        } else {
                            continuation.resume(throwing: SyncError.channelClosed)
                        }
                    }
                }
                queue.asyncAfter(deadline: .now() + readTimeout) {
                    gate.run {
                        connection.cancel()
                        continuation.resume(throwing: SyncError.channelClosed)
                    }
                }
            }
        }

        public func receive() async throws -> Data {
            let header = try await read(4)
            let length = header.reduce(0) { $0 << 8 | Int($1) }
            guard length > 0, length <= Self.maxFrame else { throw SyncError.damaged }
            return try await read(length)
        }

        public func close() async {
            connection.cancel()
        }
    }

    /// Runs a closure once, from whichever callback comes first.
    final class OnceGate: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false

        func run(_ body: () -> Void) {
            let first = lock.withLock {
                defer { done = true }
                return !done
            }
            if first { body() }
        }
    }

    /// Finding the Care Circle's devices on the local network and syncing with them (rules 12 to 18),
    /// and the joining link (rule 8).
    public final class SyncNetwork: @unchecked Sendable {
        public static let serviceType = "_hhsync._tcp"

        public struct Event: Sendable {
            public var result: SyncResult?
            public var problem: String?
        }

        private let careCircle: CareCircle
        private let queue = DispatchQueue(label: "aura.sync.network")
        private let lock = NSLock()
        private var listener: NWListener?
        private var browser: NWBrowser?
        private var instance = ""
        private var busy: Set<String> = []
        private let onEvent: @Sendable (Event) -> Void

        public init(careCircle: CareCircle, onEvent: @escaping @Sendable (Event) -> Void) {
            self.careCircle = careCircle
            self.onEvent = onEvent
        }

        /// TLS 1.2 with the Care Circle's pre-shared keys (one per epoch held).
        static func parameters(keys: [(epoch: Int, key: Data)]) -> NWParameters {
            let tls = NWProtocolTLS.Options()
            let options = tls.securityProtocolOptions
            for item in keys {
                let psk = SyncCrypto.psk(careCircleKey: item.key)
                let identity = Data("auratrack-\(item.epoch)".utf8)
                sec_protocol_options_add_pre_shared_key(
                    options, psk.withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData,
                    identity.withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData)
            }
            if let suite = tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256)) {
                sec_protocol_options_append_tls_ciphersuite(options, suite)
            }
            sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
            sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
            let tcp = NWProtocolTCP.Options()
            tcp.enableKeepalive = true
            tcp.connectionTimeout = 10
            let parameters = NWParameters(tls: tls, tcp: tcp)
            parameters.includePeerToPeer = true
            return parameters
        }

        /// Starts listening and looking; stops after `seconds` (the app's minute on opening, the
        /// few minutes after a recording, a background task's half minute).
        public func start(for seconds: Double) async {
            guard let membership = await careCircle.membership, let key = membership.currentKey
            else {
                return
            }
            stop()
            let keys = membership.keys.compactMap { text, key in Int(text).map { ($0, key) } }
                .sorted { $0.0 > $1.0 }
            let tag = SyncCrypto.bonjourTag(careCircleKey: key, nonce: SyncCrypto.random(8))
            let name = SyncCrypto.random(6).hex
            do {
                let listener = try NWListener(using: Self.parameters(keys: keys))
                listener.service = NWListener.Service(
                    name: name, type: Self.serviceType, txtRecord: NWTXTRecord(["h": tag]))
                listener.newConnectionHandler = { [weak self] connection in
                    self?.accept(connection)
                }
                listener.start(queue: queue)
                let browser = NWBrowser(
                    for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil),
                    using: NWParameters())
                browser.browseResultsChangedHandler = { [weak self] results, _ in
                    self?.found(results, key: key, keys: keys)
                }
                browser.start(queue: queue)
                lock.withLock {
                    self.listener = listener
                    self.browser = browser
                    instance = name
                }
            } catch {
                onEvent(Event(result: nil, problem: "The network could not be used."))
                return
            }
            queue.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.stop() }
        }

        public func stop() {
            let (listener, browser) = lock.withLock {
                defer {
                    self.listener = nil
                    self.browser = nil
                }
                return (self.listener, self.browser)
            }
            listener?.cancel()
            browser?.cancel()
        }

        private func accept(_ connection: NWConnection) {
            let channel = NetworkChannel(connection: connection, queue: queue)
            let careCircle = careCircle
            let onEvent = onEvent
            Task {
                do {
                    try await channel.open()
                    let result = try await SyncSession.run(
                        careCircle: careCircle, channel: channel, initiator: false)
                    onEvent(Event(result: result, problem: nil))
                } catch SyncError.updateNeeded, SyncError.dataVersionDiffers {
                    await channel.close()
                    onEvent(Event(result: nil, problem: "update"))
                } catch {
                    await channel.close()
                }
            }
        }

        private func found(
            _ results: Set<NWBrowser.Result>, key: Data, keys: [(epoch: Int, key: Data)]
        ) {
            let mine = lock.withLock { instance }
            for result in results {
                guard case .bonjour(let txt) = result.metadata, let tag = txt["h"],
                    SyncCrypto.isBonjourTag(tag, careCircleKey: key),
                    case .service(let name, _, _, _) = result.endpoint, name != mine,
                    // One side starts: the smaller name (rule 12).
                    mine < name
                else { continue }
                let fresh = lock.withLock { busy.insert(name).inserted }
                guard fresh else { continue }
                connect(to: result.endpoint, name: name, keys: keys)
            }
        }

        /// Tries the current epoch's key first, then older ones (a device not yet told of a removal).
        private func connect(to endpoint: NWEndpoint, name: String, keys: [(epoch: Int, key: Data)])
        {
            let careCircle = careCircle
            let onEvent = onEvent
            let queue = queue
            Task { [weak self] in
                defer { _ = self?.lock.withLock { self?.busy.remove(name) } }
                for (index, item) in keys.prefix(3).enumerated() {
                    let connection = NWConnection(
                        to: endpoint, using: Self.parameters(keys: [item]))
                    let channel = NetworkChannel(connection: connection, queue: queue)
                    do {
                        try await channel.open()
                    } catch {
                        await channel.close()
                        continue
                    }
                    do {
                        let result = try await SyncSession.run(
                            careCircle: careCircle, channel: channel, initiator: true)
                        onEvent(Event(result: result, problem: nil))
                        if result.keysChanged || result.mode == .limited, index < 2 {
                            // After new keys, once more in full.
                            continue
                        }
                    } catch SyncError.updateNeeded, SyncError.dataVersionDiffers {
                        onEvent(Event(result: nil, problem: "update"))
                    } catch {
                        onEvent(Event(result: nil, problem: "failed"))
                    }
                    return
                }
            }
        }

        // MARK: Joining over the network (rule 8)

        /// The member's side: listens for one request for this invite; `answer` opens it.
        public func listenForJoin(
            invite: JoinInvite, answer: @escaping @Sendable (JoinRequest) async -> JoinAccept?
        ) {
            stop()
            guard let listener = try? NWListener(using: .tcp) else { return }
            listener.service = NWListener.Service(
                name: SyncCrypto.random(6).hex, type: Self.serviceType,
                txtRecord: NWTXTRecord(["j": invite.tag]))
            let queue = queue
            listener.newConnectionHandler = { connection in
                let channel = NetworkChannel(connection: connection, queue: queue)
                Task {
                    do {
                        try await channel.open()
                        let frame = try await channel.receive()
                        guard
                            let request = JoinRequest(text: String(decoding: frame, as: UTF8.self))
                        else { throw SyncError.damaged }
                        if let accept = await answer(request) {
                            try await channel.send(Data(accept.text.utf8))
                        }
                    } catch {}
                    await channel.close()
                }
            }
            listener.start(queue: queue)
            lock.withLock { self.listener = listener }
            queue.asyncAfter(deadline: .now() + Double(JoinInvite.lifetimeMs) / 1000) {
                [weak self] in
                self?.stop()
            }
        }

        /// The new device's side: finds the member showing this invite and sends the request.
        public static func sendJoin(_ request: JoinRequest, tag: String, timeout: Double = 30)
            async throws
            -> JoinAccept
        {
            let queue = DispatchQueue(label: "aura.sync.join")
            let endpoint: NWEndpoint = try await withCheckedThrowingContinuation { continuation in
                let browser = NWBrowser(
                    for: .bonjourWithTXTRecord(type: serviceType, domain: nil),
                    using: NWParameters())
                let gate = OnceGate()
                browser.browseResultsChangedHandler = { results, _ in
                    for result in results {
                        if case .bonjour(let txt) = result.metadata, txt["j"] == tag {
                            gate.run {
                                browser.cancel()
                                continuation.resume(returning: result.endpoint)
                            }
                        }
                    }
                }
                browser.start(queue: queue)
                queue.asyncAfter(deadline: .now() + timeout) {
                    gate.run {
                        browser.cancel()
                        continuation.resume(throwing: SyncError.channelClosed)
                    }
                }
            }
            let channel = NetworkChannel(
                connection: NWConnection(to: endpoint, using: .tcp), queue: queue)
            try await channel.open()
            defer { Task { await channel.close() } }
            try await channel.send(Data(request.text.utf8))
            let frame = try await channel.receive()
            guard let accept = JoinAccept(text: String(decoding: frame, as: UTF8.self)) else {
                throw SyncError.wrongPIN
            }
            return accept
        }
    }
#endif
