// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// The three settings behind the emergency plan, as the person set them. A missing value is `nil`;
/// `AuraRules` clamps them (docs/spec/rules.md#emergency-settings).
public struct EmergencySettings: Sendable, Equatable {
    public var emergencyAlertMinutes: Int?
    public var clusterMinCount: Int?
    public var clusterWindowMinutes: Int?

    public init(
        emergencyAlertMinutes: Int? = nil, clusterMinCount: Int? = nil,
        clusterWindowMinutes: Int? = nil
    ) {
        self.emergencyAlertMinutes = emergencyAlertMinutes
        self.clusterMinCount = clusterMinCount
        self.clusterWindowMinutes = clusterWindowMinutes
    }
}
