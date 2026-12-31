// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// Settings (docs/spec/rules.md#settings): each key has a scope, a default and the values it
/// allows. The newest valid value wins; a bad stored value never breaks a screen, the default is
/// used instead. Keys this version does not know are kept on their records and ignored.
public enum Settings {
    public enum Scope: String, Sendable {
        /// This device only.
        case device
        /// One person.
        case patient
        /// Every person and device of the household.
        case household
    }

    public struct Definition: Sendable {
        public let scope: Scope
        public let defaultValue: AuraJSON
        let valid: @Sendable (AuraJSON) -> Bool
    }

    private static func bool(_ scope: Scope, _ fallback: Bool) -> Definition {
        Definition(scope: scope, defaultValue: .bool(fallback)) { $0.boolValue != nil }
    }

    private static func int(_ scope: Scope, _ fallback: Int, _ range: ClosedRange<Int>)
        -> Definition
    {
        Definition(scope: scope, defaultValue: .int(fallback)) {
            guard case .int(let value) = $0 else { return false }
            return range.contains(value)
        }
    }

    private static func choice(_ scope: Scope, _ fallback: String, _ allowed: Set<String>)
        -> Definition
    {
        Definition(scope: scope, defaultValue: .string(fallback)) {
            $0.stringValue.map(allowed.contains) ?? false
        }
    }

    private static func text(_ scope: Scope, _ fallback: String = "", max: Int) -> Definition {
        Definition(scope: scope, defaultValue: .string(fallback)) {
            ($0.stringValue?.count ?? .max) <= max
        }
    }

    /// The keys this version reads. The emergency plan's three keys are each person's own, the same
    /// on every device that holds that person. Any whole number is kept for them; the plan clamps
    /// it to its limits (rules.md#emergency-settings), as the PWA does.
    public static let definitions: [String: Definition] = [
        // Appearance and display (the PWA's font size, language and formats follow the system).
        "theme": choice(.device, "system", ["dark", "light", "system"]),
        "historyPageSize": int(.device, 20, 5...100),
        "lastEntryWidget": bool(.device, false),
        // Recording and the emergency plan.
        // The recording screen on this device (care-circle.md rule 21): Automatic is Simple when
        // the recording's patient uses this device and can consent, else Advanced.
        "recordingMode": choice(.device, "automatic", ["automatic", "simple", "advanced"]),
        // Outside a Care Circle: the person who uses this device themselves, or "" (a caregiver's
        // device). In a circle, who uses a device comes from its signed person links instead.
        "selfPatient": text(.device, max: 64),
        "quickNoteLabels": Definition(scope: .patient, defaultValue: .array([])) {
            guard let items = $0.arrayValue, items.count <= 8 else { return false }
            return items.allSatisfy {
                ($0.stringValue.map { (1...24).contains($0.count) }) ?? false
            }
        },
        "recordingHaptics": bool(.device, true),
        // Video during a recording started from the Lock Screen (N13, F-209): off by default.
        "lockedVideo": bool(.device, false),
        // The emergency plan is each person's own (2026-12-31): one person's seizures may be focal
        // and another's tonic-clonic, so their plans differ.
        "emergencyAlertMinutes": int(.patient, 5, Int.min...Int.max),
        "clusterMinCount": int(.patient, 3, Int.min...Int.max),
        "clusterWindowMinutes": int(.patient, 8, Int.min...Int.max),
        // The emergency plan's content, per person (N12.13): the doctor's written instructions
        // in the family's own typing, never the app's advice (rules.md#emergency-plan-content).
        "planFirstAid": text(.patient, max: 1000),
        "planRescueInstructions": text(.patient, max: 500),
        "planCallWhen": text(.patient, max: 500),
        "planEmergencyNumber": Definition(scope: .patient, defaultValue: .string("")) {
            $0.stringValue.map(EmergencyPlanContent.isNumber) ?? false
        },
        "planReviewedOn": Definition(scope: .patient, defaultValue: .string("")) {
            $0.stringValue.map { $0.isEmpty || EmergencyPlanContent.isDay($0) } ?? false
        },
        "planContacts": Definition(scope: .patient, defaultValue: .array([])) {
            EmergencyPlanContent.contacts(json: $0) != nil
        },
        // What this device's Lock Screen shows is this device's choice; off by default (D-26).
        "planOnLockScreen": bool(.device, false),
        // Modules.
        "wellbeingEnabled": bool(.patient, false),
        "eegEnabled": bool(.patient, false),
        "wellbeingFactors": Definition(scope: .patient, defaultValue: .array([])) {
            guard let items = $0.arrayValue, items.count <= 40 else { return false }
            return items.allSatisfy { Wellbeing.factor(json: $0) != nil }
        },
        "wellbeingDailyReminderEnabled": bool(.device, false),
        "wellbeingReminderTime": Definition(scope: .device, defaultValue: .string("20:00")) {
            guard let text = $0.stringValue else { return false }
            return LocalTime.minutes(text) != nil
        },
        // The menstrual cycle in the check-in, per person, off by default; the app never asks or
        // stores sex or gender (N12d D4).
        "trackMenstrualCycle": bool(.patient, false),
        // Whose Apple Health data is on this device: one person's id, or "" for nobody. Read only
        // (State of Mind, Cycle Tracking) and only into that person's check-ins (N12d D5).
        "healthPersonId": text(.device, max: 120),
        // Medications (N11).
        "assumeDosesTaken": bool(.device, false),
        "assumeDosesTakenSince": text(.device, max: 40),
        "doseReminders": bool(.device, false),
        "doseReminderStyle": choice(.device, "notification", ["notification", "alarm"]),
        // Medication supply (N11b): a reminder when about this many days are left; 0 is off.
        "supplyReminderDays": int(.patient, 7, 0...60),
        // People and the clinician.
        "carerName": text(.patient, max: 120),
        "carerPhone": text(.patient, max: 120),
        "carerIsContact": bool(.patient, false),
        "neurologistName": text(.patient, max: 120),
        "neurologistInstitution": text(.patient, max: 120),
        "neurologistContact": text(.patient, max: 120),
        "reportIncludeDateOfBirth": bool(.patient, true),
        "reportNotes": text(.patient, max: 2000),
        // Backup and the app.
        "backupReminderEnabled": bool(.device, true),
        "backupReminderIntervalDays": int(.device, 30, 1...365),
        "backupSnoozedUntil": int(.device, 0, 0...Int.max),
        "lastBackupAt": int(.device, 0, 0...Int.max),
        // Automatic backup (N15, D-27): this device's own; the passphrase is in its Keychain.
        "autoBackupEnabled": bool(.device, false),
        "autoBackupIntervalDays": int(.device, 1, 1...7),
        "autoBackupKeep": int(.device, 7, 1...60),
        "autoBackupFolderName": text(.device, max: 200),
        "autoBackupLastAt": int(.device, 0, 0...Int.max),
        "autoBackupFailedAt": int(.device, 0, 0...Int.max),
        "whatsNewSeen": text(.device, max: 20),
        "appLockEnabled": bool(.device, true),
        "autoLockSeconds": int(.device, 60, 0...3600),
    ]

    /// The values to use for one person on one device.
    public static func resolve(_ records: [SettingRecord], patientId: String, deviceId: String)
        -> Resolved
    {
        var values: [String: AuraJSON] = [:]
        for (key, definition) in definitions {
            let newest = holder(records, key: key, patientId: patientId, deviceId: deviceId)
            if let value = newest?.value, definition.valid(value) {
                values[key] = value
            } else {
                values[key] = definition.defaultValue
            }
        }
        return Resolved(values: values)
    }

    /// The record that holds a key now for this person and device, if any: it is changed rather
    /// than added to.
    public static func holder(
        _ records: [SettingRecord], key: String, patientId: String, deviceId: String
    ) -> SettingRecord? {
        guard let scope = definitions[key]?.scope else { return nil }
        return
            records
            .filter { record in
                guard record.key == key else { return false }
                switch scope {
                case .patient: return record.patientId == patientId
                case .device: return record.deviceId == deviceId
                case .household: return true
                }
            }
            .max { ($0.order, $0.id) < ($1.order, $1.id) }
    }

    /// Whether a value is allowed for a key (an unknown key allows nothing).
    public static func isValid(_ value: AuraJSON, for key: String) -> Bool {
        definitions[key]?.valid(value) ?? false
    }

    /// Resolved values, every known key present.
    public struct Resolved: Sendable, Equatable {
        public let values: [String: AuraJSON]

        public init(values: [String: AuraJSON] = [:]) {
            var all = values
            for (key, definition) in Settings.definitions where all[key] == nil {
                all[key] = definition.defaultValue
            }
            self.values = all
        }

        public func bool(_ key: String) -> Bool { values[key]?.boolValue ?? false }
        public func int(_ key: String) -> Int { values[key]?.intValue ?? 0 }
        public func string(_ key: String) -> String { values[key]?.stringValue ?? "" }
        public func strings(_ key: String) -> [String] {
            (values[key]?.arrayValue ?? []).compactMap(\.stringValue)
        }

        /// The person's emergency plan from its three keys.
        public var plan: EmergencyPlan {
            EmergencyPlan(
                EmergencySettings(
                    emergencyAlertMinutes: int("emergencyAlertMinutes"),
                    clusterMinCount: int("clusterMinCount"),
                    clusterWindowMinutes: int("clusterWindowMinutes")))
        }

        /// The person's emergency plan content (rules.md#emergency-plan-content).
        public var planContent: EmergencyPlanContent {
            EmergencyPlanContent(
                firstAid: string("planFirstAid"),
                rescueInstructions: string("planRescueInstructions"),
                callWhen: string("planCallWhen"), emergencyNumber: string("planEmergencyNumber"),
                reviewedOn: string("planReviewedOn"),
                contacts: EmergencyPlanContent.contacts(json: values["planContacts"] ?? .array([]))
                    ?? [])
        }

        /// The factors to ask at a check-in.
        public var wellbeingFactors: [WellbeingFactor] {
            (values["wellbeingFactors"]?.arrayValue ?? []).compactMap(Wellbeing.factor(json:))
        }
    }
}

/// "HH:MM" as minutes after midnight.
public enum LocalTime {
    public static func minutes(_ text: String) -> Int? {
        let parts = text.split(separator: ":")
        guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
            let hour = Int(parts[0]), let minute = Int(parts[1]), (0...23).contains(hour),
            (0...59).contains(minute)
        else { return nil }
        return hour * 60 + minute
    }
}
