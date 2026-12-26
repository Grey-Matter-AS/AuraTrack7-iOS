// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// The clinically relevant part of a medication (docs/spec/rules.md#regimen-history).
public struct Regimen: Sendable, Equatable {
    public var name: String
    public var activeIngredient: String
    public var form: String?
    public var dose: Double
    public var unit: String
    /// A dose per time ("20:00" to 750); a time with no entry uses `dose`.
    public var slotDoses: [String: Double]
    public var slotUnits: [String: String]
    /// `OD`, `BD`, `TDS`, `QDS` or `PRN`.
    public var frequency: String
    public var scheduledTimes: [String]
    /// 0 = Sunday to 6 = Saturday. Empty means every day.
    public var scheduledDays: [Int]

    public init(
        name: String, activeIngredient: String = "", form: String? = nil, dose: Double,
        unit: String, slotDoses: [String: Double] = [:], slotUnits: [String: String] = [:],
        frequency: String, scheduledTimes: [String], scheduledDays: [Int] = []
    ) {
        self.name = name
        self.activeIngredient = activeIngredient
        self.form = form
        self.dose = dose
        self.unit = unit
        self.slotDoses = slotDoses
        self.slotUnits = slotUnits
        self.frequency = frequency
        self.scheduledTimes = scheduledTimes
        self.scheduledDays = scheduledDays
    }
}

/// A medication: its current regimen plus the flags that decide whether it is scheduled.
public struct Medication: Sendable, Equatable {
    public var id: String
    public var regimen: Regimen
    public var isRescue: Bool
    public var active: Bool
    public var startedAtMs: Int64?

    public init(
        id: String, regimen: Regimen, isRescue: Bool = false, active: Bool = true,
        startedAtMs: Int64? = nil
    ) {
        self.id = id
        self.regimen = regimen
        self.isRescue = isRescue
        self.active = active
        self.startedAtMs = startedAtMs
    }
}

/// An append-only change record: the whole regimen before (`from`) and after (`to`).
public struct MedicationChange: Sendable, Equatable {
    /// `started`, `changed`, `stopped` or `correction`.
    public var medicationId: String
    public var type: String
    public var effectiveAtMs: Int64
    public var recordedAtMs: Int64
    public var from: Regimen?
    public var to: Regimen?

    public init(
        medicationId: String = "", type: String, effectiveAtMs: Int64, recordedAtMs: Int64,
        from: Regimen? = nil, to: Regimen? = nil
    ) {
        self.medicationId = medicationId
        self.type = type
        self.effectiveAtMs = effectiveAtMs
        self.recordedAtMs = recordedAtMs
        self.from = from
        self.to = to
    }
}

/// A logged dose, as far as the rules need it.
public struct DoseLog: Sendable, Equatable {
    public var medicationId: String
    public var scheduledTime: String
    public var takenAtMs: Int64

    public init(medicationId: String, scheduledTime: String, takenAtMs: Int64) {
        self.medicationId = medicationId
        self.scheduledTime = scheduledTime
        self.takenAtMs = takenAtMs
    }
}
