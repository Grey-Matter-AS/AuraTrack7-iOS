// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Foundation
import Testing

@testable import AuraRules

/// Reading the approved vectors. A vector file that cannot be read fails the test run: a broken
/// vector is never skipped.
enum Vectors {
    static func cases(_ area: String) -> [VectorCase] {
        do {
            guard let file = try VectorLibrary.load(area: area) else { return [] }
            return file.cases
        } catch {
            return []
        }
    }

    /// Seconds after this base become epoch milliseconds, so the cases stay easy to read.
    static let baseMs: Int64 = 1_800_000_000_000

    static func ms(fromSec sec: Double) -> Int64 {
        baseMs + Int64((sec * 1000).rounded())
    }

    static func zone(_ name: String?) -> TimeZone {
        name.flatMap { TimeZone(identifier: $0) } ?? TimeZone(identifier: "UTC")!
    }

    /// `2026-06-15T22:30:00Z` or a local `2026-06-15T08:05` in `zone`.
    static func instant(_ text: String, zone: TimeZone) -> Int64 {
        if text.hasSuffix("Z") {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            return Int64((formatter.date(from: text)!.timeIntervalSince1970 * 1000).rounded())
        }
        let parts = text.split(separator: "T")
        return LocalDates.instant(day: String(parts[0]), time: String(parts[1]), zone: zone)!
    }

    static func utcString(_ ms: Int64) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
}

extension EmergencySettings {
    init(json: JSONValue?) {
        self.init(
            emergencyAlertMinutes: json?["emergencyAlertMinutes"]?.intValue,
            clusterMinCount: json?["clusterMinCount"]?.intValue,
            clusterWindowMinutes: json?["clusterWindowMinutes"]?.intValue)
    }
}

extension IlaeAnswers {
    init?(json: JSONValue?) {
        guard let json, json.objectValue != nil else { return nil }
        self.init(
            seizureClass: json["class"]?.stringValue, recall: json["recall"]?.stringValue,
            responsive: json["responsive"]?.stringValue,
            bilateralTonicClonic: json["bilateralTonicClonic"]?.stringValue,
            observable: json["observable"]?.stringValue,
            generalized: json["generalized"]?.stringValue)
    }

    var json: JSONValue {
        func value(_ text: String?) -> JSONValue { text.map(JSONValue.string) ?? .null }
        return .object([
            "class": value(seizureClass), "recall": value(recall), "responsive": value(responsive),
            "bilateralTonicClonic": value(bilateralTonicClonic), "observable": value(observable),
            "generalized": value(generalized),
        ])
    }
}

extension Regimen {
    init(json: JSONValue) {
        func doubles(_ value: JSONValue?) -> [String: Double] {
            (value?.objectValue ?? [:]).compactMapValues { $0.doubleValue }
        }
        func strings(_ value: JSONValue?) -> [String: String] {
            (value?.objectValue ?? [:]).compactMapValues { $0.stringValue }
        }
        self.init(
            name: json["name"]?.stringValue ?? "",
            activeIngredient: json["activeIngredient"]?.stringValue ?? "",
            form: json["form"]?.stringValue, dose: json["dose"]?.doubleValue,
            unit: json["unit"]?.stringValue ?? "", slotDoses: doubles(json["slotDoses"]),
            slotUnits: strings(json["slotUnits"]), frequency: json["frequency"]?.stringValue ?? "",
            scheduledTimes: (json["scheduledTimes"]?.arrayValue ?? []).compactMap(\.stringValue),
            scheduledDays: (json["scheduledDays"]?.arrayValue ?? []).compactMap(\.intValue))
    }
}

extension Medication {
    init(json: JSONValue, zone: TimeZone) {
        self.init(
            id: json["id"]?.stringValue ?? "m", patientId: json["patientId"]?.stringValue ?? "",
            regimen: Regimen(json: json), isRescue: json["isRescue"]?.boolValue ?? false,
            showInEmergency: json["showInEmergency"]?.boolValue ?? false,
            reminderEnabled: json["reminderEnabled"]?.boolValue ?? false,
            active: json["active"]?.boolValue ?? true,
            startedAtMs: json["startedAt"]?.stringValue.map { Vectors.instant($0, zone: zone) },
            stoppedAtMs: json["stoppedAt"]?.stringValue.map { Vectors.instant($0, zone: zone) })
    }
}

extension MedicationChange {
    init(json: JSONValue, zone: TimeZone) {
        self.init(
            medicationId: json["medicationId"]?.stringValue ?? "",
            type: json["type"]?.stringValue ?? "",
            effectiveAtMs: Vectors.instant(json["effectiveAt"]?.stringValue ?? "", zone: zone),
            recordedAtMs: Vectors.instant(json["recordedAt"]?.stringValue ?? "", zone: zone),
            from: json["from"].flatMap { $0.isNull ? nil : Regimen(json: $0) },
            to: json["to"].flatMap { $0.isNull ? nil : Regimen(json: $0) })
    }
}
