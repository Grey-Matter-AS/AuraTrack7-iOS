// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// A two-way link that carries whole frames (docs/spec/sync.md rule 13). The network link is TLS
/// over Bonjour; tests use a pair in memory.
public protocol SyncChannel: Sendable {
    func send(_ frame: Data) async throws
    /// The next whole frame; throws `channelClosed` when the other side is gone.
    func receive() async throws -> Data
    func close() async
}

/// Two ends of a link in memory.
public final class MemoryChannel: SyncChannel, @unchecked Sendable {
    private let lock = NSLock()
    private var inbox: [Data] = []
    private var waiters: [CheckedContinuation<Data, any Error>] = []
    private var closed = false
    fileprivate weak var other: MemoryChannel?

    public static func pair() -> (MemoryChannel, MemoryChannel) {
        let a = MemoryChannel()
        let b = MemoryChannel()
        a.other = b
        b.other = a
        return (a, b)
    }

    fileprivate func deliver(_ frame: Data) {
        lock.lock()
        if let waiter = waiters.first {
            waiters.removeFirst()
            lock.unlock()
            waiter.resume(returning: frame)
        } else {
            inbox.append(frame)
            lock.unlock()
        }
    }

    fileprivate func shut() {
        lock.lock()
        closed = true
        let pending = waiters
        waiters = []
        lock.unlock()
        for waiter in pending { waiter.resume(throwing: SyncError.channelClosed) }
    }

    public func send(_ frame: Data) async throws {
        guard let other else { throw SyncError.channelClosed }
        let isClosed = lock.withLock { closed }
        guard !isClosed else { throw SyncError.channelClosed }
        other.deliver(frame)
    }

    public func receive() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            if !inbox.isEmpty {
                let frame = inbox.removeFirst()
                lock.unlock()
                continuation.resume(returning: frame)
            } else if closed {
                lock.unlock()
                continuation.resume(throwing: SyncError.channelClosed)
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }

    public func close() async {
        shut()
        other?.shut()
    }
}
