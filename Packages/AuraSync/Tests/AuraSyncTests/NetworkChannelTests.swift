// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Network
import Testing

@testable import AuraSync

/// The TLS link with the household's pre-shared key, on this machine's loopback (no Bonjour):
/// the same key connects and carries a session; another key does not connect.
struct NetworkChannelTests {
    private func listen(keys: [(epoch: Int, key: Data)], household: Household?) async throws -> (
        NWListener, UInt16
    ) {
        let queue = DispatchQueue(label: "test.listener")
        let listener = try NWListener(using: SyncNetwork.parameters(keys: keys), on: .any)
        listener.newConnectionHandler = { connection in
            let channel = NetworkChannel(connection: connection, queue: queue)
            Task {
                do {
                    try await channel.open()
                    if let household {
                        _ = try await SyncSession.run(
                            household: household, channel: channel, initiator: false)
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

    @Test(.timeLimit(.minutes(1))) func aSessionRunsOverTLSWithTheHouseholdKey() async throws {
        let devices = try await HouseholdTests.household(["Fake A", "Fake B"])
        try await devices[0].store.create(type: "patient", values: ["name": .string("Fake")])
        let key = try #require(await devices[0].household.membership?.currentKey)
        let (listener, port) = try await listen(keys: [(0, key)], household: devices[0].household)
        defer { listener.cancel() }
        let connection = NWConnection(
            host: "127.0.0.1", port: try #require(NWEndpoint.Port(rawValue: port)),
            using: SyncNetwork.parameters(keys: [(0, key)]))
        let channel = NetworkChannel(
            connection: connection, queue: DispatchQueue(label: "test.client"))
        try await channel.open()
        let result = try await SyncSession.run(
            household: devices[1].household, channel: channel, initiator: true)
        #expect(result.mode == .full)
        #expect(await devices[1].store.records(ofType: "patient").count == 1)
    }

    @Test(.timeLimit(.minutes(1))) func anotherKeyDoesNotConnect() async throws {
        let (listener, port) = try await listen(keys: [(0, SyncCrypto.random(32))], household: nil)
        defer { listener.cancel() }
        let connection = NWConnection(
            host: "127.0.0.1", port: try #require(NWEndpoint.Port(rawValue: port)),
            using: SyncNetwork.parameters(keys: [(0, SyncCrypto.random(32))]))
        let channel = NetworkChannel(
            connection: connection, queue: DispatchQueue(label: "test.client2"))
        await #expect(throws: (any Error).self) { try await channel.open() }
        await channel.close()
    }
}
