// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Network
import Testing

@testable import AuraSync

/// The TLS link with the Care Circle's pre-shared key, on this machine's loopback (no Bonjour):
/// the same key connects and carries a session; another key does not connect.
struct NetworkChannelTests {
    private func listen(keys: [(epoch: Int, key: Data)], careCircle: CareCircle?) async throws -> (
        NWListener, UInt16
    ) {
        let queue = DispatchQueue(label: "test.listener")
        let listener = try NWListener(using: SyncNetwork.parameters(keys: keys), on: .any)
        listener.newConnectionHandler = { connection in
            let channel = NetworkChannel(connection: connection, queue: queue)
            Task {
                do {
                    try await channel.open()
                    if let careCircle {
                        _ = try await SyncSession.run(
                            careCircle: careCircle, channel: channel, initiator: false)
                    }
                } catch {
                    await channel.close()
                }
            }
        }
        let gate = OnceGate()
        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    gate.run { continuation.resume(returning: listener.port?.rawValue ?? 0) }
                case .failed: gate.run { continuation.resume(throwing: SyncError.channelClosed) }
                default: break
                }
            }
            listener.start(queue: queue)
        }
        return (listener, port)
    }

    @Test(.timeLimit(.minutes(1))) func aSessionRunsOverTLSWithTheCareCircleKey() async throws {
        let devices = try await CircleMembershipTests.careCircle(["Fake A", "Fake B"])
        try await devices[0].store.create(type: "patient", values: ["name": .string("Fake")])
        let key = try #require(await devices[0].careCircle.membership?.currentKey)
        let (listener, port) = try await listen(keys: [(0, key)], careCircle: devices[0].careCircle)
        defer { listener.cancel() }
        let connection = NWConnection(
            host: "127.0.0.1", port: try #require(NWEndpoint.Port(rawValue: port)),
            using: SyncNetwork.parameters(keys: [(0, key)]))
        let channel = NetworkChannel(
            connection: connection, queue: DispatchQueue(label: "test.client"))
        try await channel.open()
        let result = try await SyncSession.run(
            careCircle: devices[1].careCircle, channel: channel, initiator: true)
        #expect(result.mode == .full)
        #expect(await devices[1].store.records(ofType: "patient").count == 1)
    }

    @Test(.timeLimit(.minutes(1))) func anotherKeyDoesNotConnect() async throws {
        let (listener, port) = try await listen(keys: [(0, SyncCrypto.random(32))], careCircle: nil)
        defer { listener.cancel() }
        let connection = NWConnection(
            host: "127.0.0.1", port: try #require(NWEndpoint.Port(rawValue: port)),
            using: SyncNetwork.parameters(keys: [(0, SyncCrypto.random(32))]))
        let channel = NetworkChannel(
            connection: connection, queue: DispatchQueue(label: "test.client2"))
        await #expect(throws: (any Error).self) { try await channel.open() }
        await channel.close()
    }

    // MARK: A peer that misbehaves (the 2027-01-01 test round)

    /// A listener whose connections open and then do what `behave` says with the raw connection.
    private func rawListener(
        key: Data, behave: @escaping @Sendable (NWConnection) -> Void
    ) async throws -> (NWListener, UInt16) {
        let queue = DispatchQueue(label: "test.raw")
        let listener = try NWListener(using: SyncNetwork.parameters(keys: [(0, key)]), on: .any)
        listener.newConnectionHandler = { connection in
            connection.stateUpdateHandler = { state in
                if case .ready = state { behave(connection) }
            }
            connection.start(queue: queue)
        }
        let gate = OnceGate()
        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    gate.run { continuation.resume(returning: listener.port?.rawValue ?? 0) }
                case .failed: gate.run { continuation.resume(throwing: SyncError.channelClosed) }
                default: break
                }
            }
            listener.start(queue: queue)
        }
        return (listener, port)
    }

    private func client(key: Data, port: UInt16) throws -> AuraSync.NetworkChannel {
        let connection = NWConnection(
            host: "127.0.0.1", port: try #require(NWEndpoint.Port(rawValue: port)),
            using: SyncNetwork.parameters(keys: [(0, key)]))
        return AuraSync.NetworkChannel(
            connection: connection, queue: DispatchQueue(label: "test.peer"))
    }

    private static func send(_ bytes: [UInt8], on connection: NWConnection) {
        connection.send(content: Data(bytes), completion: .idempotent)
    }

    @Test(.timeLimit(.minutes(1))) func aPeerThatGoesQuietIsDroppedAfterTheTimeout() async throws {
        let key = Data(repeating: 9, count: 32)
        // Half a length header, then nothing.
        let (listener, port) = try await rawListener(key: key) { Self.send([0, 0], on: $0) }
        defer { listener.cancel() }
        let channel = try client(key: key, port: port)
        channel.readTimeout = 1
        try await channel.open()
        let started = Date()
        await #expect(throws: SyncError.channelClosed) { _ = try await channel.receive() }
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test(.timeLimit(.minutes(1))) func aFrameOverTheLimitIsRefusedBeforeItIsRead() async throws {
        let key = Data(repeating: 8, count: 32)
        let size = UInt32(AuraSync.NetworkChannel.maxFrame + 1).bigEndian
        let header = withUnsafeBytes(of: size) { Array($0) }
        let (listener, port) = try await rawListener(key: key) { Self.send(header, on: $0) }
        defer { listener.cancel() }
        let channel = try client(key: key, port: port)
        channel.readTimeout = 5
        try await channel.open()
        await #expect(throws: SyncError.damaged) { _ = try await channel.receive() }
    }

    @Test(.timeLimit(.minutes(1))) func anEmptyFrameIsRefused() async throws {
        let key = Data(repeating: 7, count: 32)
        let (listener, port) = try await rawListener(key: key) { Self.send([0, 0, 0, 0], on: $0) }
        defer { listener.cancel() }
        let channel = try client(key: key, port: port)
        channel.readTimeout = 5
        try await channel.open()
        await #expect(throws: SyncError.damaged) { _ = try await channel.receive() }
    }
}
