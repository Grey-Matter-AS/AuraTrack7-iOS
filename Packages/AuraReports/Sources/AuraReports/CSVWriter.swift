// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

/// What the CSV export holds (R-5): one person's records in a period.
public struct CSVExportData: Sendable {
    public var seizures: [SeizureRecord] = []
    public var between: [InterictalEvent] = []
    public var medications: [Medication] = []
    public var doseLogs: [DoseLog] = []
    public var changes: [MedicationChange] = []
    public var wellbeing: [WellbeingEntry] = []
    public var eegSessions: [EegSession] = []
    public var eegActivities: [EegActivity] = []

    public init() {}

    /// Only what falls in the period (local days, both ends included). Medications are kept
    /// whole: their rows describe the medicine, not a day.
    public func limited(to period: ReportPeriod) -> CSVExportData {
        var copy = self
        copy.seizures = seizures.filter { period.contains(ms: $0.start.atMs) }
        copy.between = between.filter { period.contains(ms: $0.occurredAtMs) }
        copy.doseLogs = doseLogs.filter {
            period.contains(day: ReportData.day(of: $0, zone: period.zone))
        }
        copy.changes = changes.filter { period.contains(ms: $0.effectiveAtMs) }
        copy.wellbeing = wellbeing.filter { period.contains(day: $0.dayKey) }
        copy.eegSessions = eegSessions.filter { period.contains(ms: $0.startMs) }
        let sessions = Set(copy.eegSessions.map(\.id))
        copy.eegActivities = eegActivities.filter { sessions.contains($0.sessionId) }
        return copy
    }
}

/// Writes the app's own CSV (docs/spec/csv.md#export): one block per kind in a fixed order, an
/// empty block when there is nothing, the codes in their own columns and the words next to them
/// in the chosen language. UTF-8 with a byte-order mark, comma separated, CRLF line ends.
public enum CSVWriter {
    public static let lineEnd = "\r\n"

    /// The file's text, byte-order mark included. `label` gives a code's words.
    public static func text(
        _ data: CSVExportData, zone: TimeZone, label: (String) -> String = { $0 }
    ) -> String {
        var blocks: [String] = [
            [CSVFormat.versionTitle, CSVFormat.versionColumn, String(AuraData.version)]
                .joined(separator: lineEnd)
        ]
        for title in CSVFormat.titles {
            let columns = CSVFormat.columns[title] ?? []
            var lines = [title, columns.joined(separator: ",")]
            for row in rows(title, data, zone: zone, label: label) {
                lines.append(columns.map { CSVFormat.quoted(row[$0] ?? "") }.joined(separator: ","))
            }
            blocks.append(lines.joined(separator: lineEnd))
        }
        return "\u{FEFF}" + blocks.joined(separator: lineEnd + lineEnd) + lineEnd
    }

    private static func yes(_ value: Bool) -> String { value ? "true" : "false" }

    private static func joined(_ items: [String]) -> String { items.joined(separator: "|") }

    private static func rows(
        _ title: String, _ data: CSVExportData, zone: TimeZone, label: (String) -> String
    ) -> [[String: String]] {
        switch title {
        case "SEIZURES":
            return data.seizures.sorted { ($0.start.atMs, $0.id) < ($1.start.atMs, $1.id) }.map {
                seizureRow($0, label: label)
            }
        case "BETWEEN_SEIZURES":
            return data.between.sorted { ($0.occurredAtMs, $0.id) < ($1.occurredAtMs, $1.id) }
                .map { event in
                    let zone = TimeZone(identifier: event.timeZone) ?? zone
                    let local = CSVFormat.localParts(event.occurredAtMs, zone: zone)
                    return [
                        "id": event.id, "date": local.date, "time": local.time,
                        "symptom": label(event.symptomCode), "symptomCode": event.symptomCode,
                        "places": joined(BodyPlace.labels(event.places, label)),
                        "placeCodes": CSVFormat.placesToken(event.places),
                        "direction": event.direction ?? "", "notes": event.notes,
                        "recordedBy": event.recordedBy,
                    ]
                }
        case "MEDICATIONS":
            return data.medications.sorted { ($0.name, $0.id) < ($1.name, $1.id) }.map { med in
                var row = regimenRow(med.regimen, label: label)
                row["id"] = med.id
                row["rescue"] = yes(med.isRescue)
                row["showInEmergency"] = yes(med.showInEmergency)
                row["reminder"] = yes(med.reminderEnabled)
                row["active"] = yes(med.active)
                row["startedAt"] = CSVFormat.localDateTime(med.startedAtMs, zone: zone)
                row["stoppedAt"] = CSVFormat.localDateTime(med.stoppedAtMs, zone: zone)
                return row
            }
        case "MEDICATION_LOGS":
            let names = Dictionary(
                data.medications.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
            return data.doseLogs.sorted { ($0.takenAtMs, $0.id) < ($1.takenAtMs, $1.id) }.map {
                log in
                [
                    "id": log.id, "medicationId": log.medicationId,
                    "medication": names[log.medicationId] ?? "",
                    "takenAt": CSVFormat.localDateTime(log.takenAtMs, zone: zone),
                    "scheduledTime": log.scheduledTime ?? "", "status": log.status,
                    "dose": CSVFormat.number(log.doseSnapshot), "unit": log.unitSnapshot,
                    "note": log.note,
                ]
            }
        case "MEDICATION_CHANGES":
            return data.changes.sorted { ($0.effectiveAtMs, $0.id) < ($1.effectiveAtMs, $1.id) }
                .map { change in
                    var row = change.to.map { regimenRow($0, label: label) } ?? [:]
                    row["id"] = change.id
                    row["medicationId"] = change.medicationId
                    row["medication"] = change.medicationName
                    row["type"] = change.type
                    row["effectiveAt"] = CSVFormat.localDateTime(change.effectiveAtMs, zone: zone)
                    row["changedFields"] = joined(change.changedFields)
                    row["fromDose"] = CSVFormat.number(change.from?.dose)
                    row["toDose"] = CSVFormat.number(change.to?.dose)
                    row["note"] = change.note
                    return row
                }
        case "WELLBEING_ENTRIES":
            return data.wellbeing.sorted { ($0.recordedAtMs, $0.id) < ($1.recordedAtMs, $1.id) }
                .map { entry in
                    let factors = entry.factors.keys.sorted()
                    func value(_ code: String) -> String {
                        switch entry.factors[code] {
                        case .yes?: return ""
                        case .number(let number)?: return "=" + CSVFormat.number(number)
                        case nil: return ""
                        }
                    }
                    return [
                        "id": entry.id,
                        "recordedAt": CSVFormat.localDateTime(entry.recordedAtMs, zone: zone),
                        "day": entry.dayKey, "mood": label(entry.moodCode),
                        "moodCode": entry.moodCode,
                        "feelings": joined(entry.feelings.map(label)),
                        "feelingCodes": joined(entry.feelings),
                        "factors": joined(factors.map { label($0) + value($0) }),
                        "factorCodes": joined(factors.map { $0 + value($0) }),
                        "notes": entry.notes, "fromHealth": joined(entry.fromHealth),
                    ]
                }
        case "EEG_SESSIONS":
            return data.eegSessions.sorted { ($0.startMs, $0.id) < ($1.startMs, $1.id) }.map {
                session in
                [
                    "id": session.id,
                    "startTime": CSVFormat.localDateTime(session.startMs, zone: zone),
                    "plannedEndTime": CSVFormat.localDateTime(session.plannedEndMs, zone: zone),
                    "actualEndTime": CSVFormat.localDateTime(session.actualEndMs, zone: zone),
                    "durationPreset": session.durationPreset,
                    "customHours": CSVFormat.number(session.customHours), "title": session.title,
                    "status": session.status, "notes": session.notes,
                    "recorderOffsetSec": session.recorderOffsetSec.map(String.init) ?? "",
                ]
            }
        case "EEG_ACTIVITIES":
            return data.eegActivities.sorted { ($0.startMs, $0.id) < ($1.startMs, $1.id) }.map {
                activity in
                [
                    "id": activity.id, "sessionId": activity.sessionId, "kind": activity.kind,
                    "activity": activity.activityCode.map(label) ?? "",
                    "activityCode": activity.activityCode ?? "",
                    "customText": activity.customText,
                    "mood": activity.moodCode.map(label) ?? "",
                    "moodCode": activity.moodCode ?? "",
                    "feelings": joined(activity.feelings.map(label)),
                    "feelingCodes": joined(activity.feelings),
                    "startTime": CSVFormat.localDateTime(activity.startMs, zone: zone),
                    "endTime": CSVFormat.localDateTime(activity.endMs, zone: zone),
                    "durationSec": activity.durationSec.map(String.init) ?? "",
                    "linkedSeizureId": activity.linkedSeizureId ?? "",
                    "symptoms": joined(activity.symptomCodes.map(label)),
                    "symptomCodes": joined(activity.symptomCodes),
                    "eventButton": activity.eventButton.map { $0 ? "yes" : "no" } ?? "",
                    "notes": activity.notes,
                ]
            }
        default:
            return []
        }
    }

    /// One seizure: times in the seizure's own zone; the marks as whole seconds after Start.
    public static func seizureRow(_ s: SeizureRecord, label: (String) -> String = { $0 })
        -> [String: String]
    {
        let zone = TimeZone(identifier: s.timeZone) ?? .gmt
        let local = CSVFormat.localParts(s.start.atMs, zone: zone)
        let lengths = SeizureLengths(s.phases)
        func offset(_ mark: PhaseMark?) -> String {
            guard let mark else { return "" }
            return String(Int((Double(mark.atMs - s.start.atMs) / 1000).rounded()))
        }
        let ilae = s.ilae2025
        return [
            "id": s.id, "date": local.date, "time": local.time, "timeZone": s.timeZone,
            "profile": s.profile?.name ?? "", "ilae2025Type": ilae.flatMap(Ilae.type) ?? "",
            "ilae2025Start": ilae?.seizureClass ?? "", "ilae2025Remembered": ilae?.recall ?? "",
            "ilae2025Responded": ilae?.responsive ?? "",
            "ilae2025BilateralTonicClonic": ilae?.bilateralTonicClonic ?? "",
            "ilae2025Observable": ilae?.observable ?? "", "ilae2025Kind": ilae?.generalized ?? "",
            "lengthSeconds": lengths.seizureLengthSec.map(String.init) ?? "",
            "recoverySeconds": lengths.recoverySec.map(String.init) ?? "",
            "auraEnd": offset(s.auraEnd), "seizureEnd": offset(s.seizureEnd),
            "recoveryEnd": offset(s.recoveryEnd),
            "symptoms": joined(s.symptoms.map { label($0.code) }),
            "symptomCodes": joined(
                s.symptoms.sorted { $0.order < $1.order }.map {
                    CSVFormat.symptomToken(
                        code: $0.code, places: $0.places, direction: $0.direction,
                        phase: $0.phase)
                }),
            "triggers": joined(s.triggerCodes.map(label)),
            "triggerCodes": joined(s.triggerCodes),
            "afterFindings": joined(s.afterFindings.map { $0.customLabel ?? label($0.code) }),
            "afterFindingCodes": joined(
                s.afterFindings.map { CSVFormat.findingToken(code: $0.code, places: $0.places) }),
            "afterFindingPlaces": joined(
                s.afterFindings.flatMap { BodyPlace.labels($0.places, label) }),
            "spread": joined(s.spread.steps.map { $0.place.label(label) }),
            "spreadCodes": joined(s.spread.steps.map { CSVFormat.placeToken($0.place) }),
            "spreadToWholeBody": yes(s.spread.toWholeBody),
            "warningSecondsBefore": s.prodromeSecondsBefore.map(String.init) ?? "",
            "notes": s.notes, "recordedBy": s.recordedBy, "status": s.status,
            "autoStopped": yes(s.isEmergencyStop), "enteredLater": yes(s.isManualEntry),
            "recordedWhileLocked": yes(s.recordedWhileLocked), "video": s.video?.fileName ?? "",
        ]
    }

    private static func regimenRow(_ regimen: Regimen, label: (String) -> String) -> [String:
        String]
    {
        [
            "name": regimen.name, "activeIngredient": regimen.activeIngredient,
            "form": regimen.form.map(label) ?? "", "formCode": regimen.form ?? "",
            "dose": CSVFormat.number(regimen.dose), "unit": regimen.unit,
            "frequency": regimen.frequency, "scheduledTimes": joined(regimen.scheduledTimes),
            "scheduledDays": joined(regimen.scheduledDays.map(String.init)),
            "slotDoses": joined(
                regimen.slotDoses.keys.sorted().map {
                    "\($0)=\(CSVFormat.number(regimen.slotDoses[$0]))"
                }),
            "slotUnits": joined(
                regimen.slotUnits.keys.sorted().map { "\($0)=\(regimen.slotUnits[$0] ?? "")" }),
        ]
    }
}
