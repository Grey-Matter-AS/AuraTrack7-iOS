// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// The marks of a seizure record, as epoch milliseconds. Only `start` always exists
/// (docs/spec/data-model.md). The marks are what the lengths are worked out from.
public struct SeizurePhases: Sendable, Equatable {
    public var startMs: Int64
    public var auraEndMs: Int64?
    public var seizureEndMs: Int64?
    public var recoveryEndMs: Int64?

    public init(
        startMs: Int64 = 0, auraEndMs: Int64? = nil, seizureEndMs: Int64? = nil,
        recoveryEndMs: Int64? = nil
    ) {
        self.startMs = startMs
        self.auraEndMs = auraEndMs
        self.seizureEndMs = seizureEndMs
        self.recoveryEndMs = recoveryEndMs
    }
}
