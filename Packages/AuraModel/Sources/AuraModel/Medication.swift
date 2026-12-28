// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// The clinically relevant part of a medication (docs/spec/rules.md#regimen-history).
public struct Regimen: Sendable, Equatable {
    public var name: String
    public var activeIngredient: String
    public var form: String?
    /// The medicine's dose; none for a "when needed" medicine given without one. On a schedule it
    /// is the dose of the first time (what older screens and reports read).
    public var dose: Double?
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
        name: String, activeIngredient: String = "", form: String? = nil, dose: Double?,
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
public struct Medication: Sendable, Equatable, Identifiable {
    public static let type = "medication"

    public var id: String
    public var patientId: String
    public var regimen: Regimen
    public var isRescue: Bool
    /// Shown on the emergency screen (N17).
    public var showInEmergency: Bool
    public var reminderEnabled: Bool
    public var active: Bool
    public var startedAtMs: Int64?
    public var stoppedAtMs: Int64?

    public init(
        id: String, patientId: String = "", regimen: Regimen, isRescue: Bool = false,
        showInEmergency: Bool = false, reminderEnabled: Bool = false, active: Bool = true,
        startedAtMs: Int64? = nil, stoppedAtMs: Int64? = nil
    ) {
        self.id = id
        self.patientId = patientId
        self.regimen = regimen
        self.isRescue = isRescue
        self.showInEmergency = showInEmergency
        self.reminderEnabled = reminderEnabled
        self.active = active
        self.startedAtMs = startedAtMs
        self.stoppedAtMs = stoppedAtMs
    }

    public var name: String { regimen.name }
}

/// An append-only change record: the whole regimen before (`from`) and after (`to`).
public struct MedicationChange: Sendable, Equatable, Identifiable {
    public static let type = "medicationChange"

    public var id: String
    public var patientId: String
    public var medicationId: String
    /// The medicine's name when the change was made.
    public var medicationName: String
    /// `started`, `changed`, `stopped` or `correction`.
    public var type: String
    public var effectiveAtMs: Int64
    public var recordedAtMs: Int64
    public var from: Regimen?
    public var to: Regimen?
    public var changedFields: [String]
    public var note: String
    /// A record that only states how things were when tracking began (an import); not a change.
    public var isBaseline: Bool

    public init(
        id: String = "", patientId: String = "", medicationId: String = "",
        medicationName: String = "", type: String, effectiveAtMs: Int64, recordedAtMs: Int64,
        from: Regimen? = nil, to: Regimen? = nil, changedFields: [String] = [], note: String = "",
        isBaseline: Bool = false
    ) {
        self.id = id
        self.patientId = patientId
        self.medicationId = medicationId
        self.medicationName = medicationName
        self.type = type
        self.effectiveAtMs = effectiveAtMs
        self.recordedAtMs = recordedAtMs
        self.from = from
        self.to = to
        self.changedFields = changedFields
        self.note = note
        self.isBaseline = isBaseline
    }
}

/// A logged dose. An extra dose (rescue medicine, or outside the schedule) has no scheduled time.
public struct DoseLog: Sendable, Equatable, Identifiable {
    public static let type = "doseLog"

    public var id: String
    public var patientId: String
    public var medicationId: String
    public var scheduledTime: String?
    public var takenAtMs: Int64
    /// `taken`, `assumed`, `late` or `missed`; kept as stored (a newer value is shown, not changed).
    public var status: String
    public var note: String
    /// The dose and unit as they were then.
    public var doseSnapshot: Double?
    public var unitSnapshot: String

    public init(
        id: String = "", patientId: String = "", medicationId: String, scheduledTime: String?,
        takenAtMs: Int64, status: String = "taken", note: String = "",
        doseSnapshot: Double? = nil, unitSnapshot: String = ""
    ) {
        self.id = id
        self.patientId = patientId
        self.medicationId = medicationId
        self.scheduledTime = scheduledTime
        self.takenAtMs = takenAtMs
        self.status = status
        self.note = note
        self.doseSnapshot = doseSnapshot
        self.unitSnapshot = unitSnapshot
    }
}
