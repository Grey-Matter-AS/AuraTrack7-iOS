// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// Lengths of a seizure record, in whole seconds, `nil` when unknown (docs/spec/rules.md#lengths).
public struct SeizureLengths: Sendable, Equatable {
    /// Start to the end of the seizure. An aura is part of it; recovery never is.
    public let seizureLengthSec: Int?
    public let auraSec: Int?
    public let recoverySec: Int?
    /// A breakdown only; never called the seizure length.
    public let seizurePhaseSec: Int?
    public let totalSec: Int?

    public init(_ phases: SeizurePhases) {
        seizureLengthSec = Self.seconds(from: phases.startMs, to: phases.seizureEndMs)
        auraSec = Self.seconds(from: phases.startMs, to: phases.auraEndMs)
        recoverySec = Self.seconds(from: phases.seizureEndMs, to: phases.recoveryEndMs)
        seizurePhaseSec = Self.seconds(
            from: phases.auraEndMs ?? phases.startMs, to: phases.seizureEndMs)
        totalSec = Self.seconds(
            from: phases.startMs, to: phases.recoveryEndMs ?? phases.seizureEndMs)
    }

    /// The difference rounded to the nearest second, half up, never below 0; `nil` if a mark is missing.
    static func seconds(from start: Int64?, to end: Int64?) -> Int? {
        guard let start, let end else { return nil }
        let difference = max(0, end - start)
        return Int((difference + 500) / 1000)
    }

    /// Long: the seizure length reaches the alert time, or the 12-minute rule ended it (the end is
    /// then unknown, but the seizure ran past the alert).
    public static func isLong(
        seizureLengthSec: Int?, isEmergencyStop: Bool, plan: EmergencyPlan
    ) -> Bool {
        if isEmergencyStop { return true }
        guard let seizureLengthSec else { return false }
        return seizureLengthSec >= plan.alertSec
    }
}
