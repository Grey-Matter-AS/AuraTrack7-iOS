// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraReports
    import AuraRules
    import SwiftUI

    /// What one report says, as blocks (docs/spec/reports.md). The numbers come from
    /// `AuraReports`; this only words and lays them out, in the chosen language.
    struct AuraReportContent {
        let source: AuraReportSource
        let kind: AuraReportKind
        let text: AuraReportText
        /// The month of the diary (`YYYY-MM`) and the session of the EEG diary.
        var month: String = ""
        var sessionId: String?

        private var zone: TimeZone { source.zone }
        private var period: ReportPeriod { source.input.period }

        /// The line at the top of every page.
        var runningHead: String {
            [text(kind.titleKey), personName, periodText].joined(separator: " · ")
        }

        /// The person's name; a person without one yet shows "Not recorded", never a blank.
        private var personName: String {
            let name = source.patient.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? text("rep.notRecorded") : name
        }

        var periodText: String {
            switch kind {
            case .monthlyDiary: monthName
            case .eegDiary:
                session.map { text.dateTime($0.startMs, zone: zone) } ?? ""
            default: "\(text.day(period.from, zone: zone)) – \(text.day(period.to, zone: zone))"
            }
        }

        func blocks() -> [AuraReportBlock] {
            var blocks = AuraReportBlocks()
            header(&blocks)
            switch kind {
            case .neurologist: neurologist(&blocks)
            case .eventLog: eventLog(&blocks)
            case .monthlyDiary: monthlyDiary(&blocks)
            case .eegDiary: eegDiary(&blocks)
            }
            disclaimer(&blocks)
            return blocks.all
        }

        // MARK: Every report

        private func header(_ blocks: inout AuraReportBlocks) {
            var facts: [(String, String)] = [(text("rep.patient"), personName)]
            if source.includeDateOfBirth, let birth = source.patient.dateOfBirth, !birth.isEmpty {
                facts.append((text("rep.dob"), text.day(birth, zone: zone)))
            }
            if !source.doctor.isEmpty || !source.institution.isEmpty {
                let doctor = [source.doctor, source.institution].filter { !$0.isEmpty }
                facts.append((text("rep.for"), doctor.joined(separator: ", ")))
            }
            switch kind {
            case .monthlyDiary: facts.append((text("rep.n.month"), monthName))
            case .eegDiary: facts.append((text("rep.n.session"), periodText))
            default:
                facts.append(
                    (
                        text("rep.period"),
                        "\(periodText) (\(text("rep.selectedDays", ["count": "\(period.dayCount)"])))"
                    ))
            }
            facts.append((text("rep.generated"), text.dateTime(source.nowMs, zone: zone)))
            blocks.add(
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: text(kind.titleKey)).font(.system(size: 18, weight: .bold))
                    AuraReportFacts(facts: facts)
                    Text(
                        verbatim: [
                            text(
                                "rep.n.language",
                                ["language": AuraReportText.name(of: text.language)]),
                            text(
                                "rep.n.prolongedRule",
                                ["minutes": "\(source.input.plan.alertMinutes)"]),
                        ].joined(separator: " ")
                    )
                    .font(.system(size: 8.5))
                }
                .frame(maxWidth: .infinity, alignment: .leading))
        }

        private func disclaimer(_ blocks: inout AuraReportBlocks) {
            blocks.add(
                VStack(alignment: .leading, spacing: 2) {
                    Rectangle().fill(Color.black.opacity(0.3)).frame(height: 0.5)
                    Text(verbatim: text("rep.disclaimerIntro", ["version": source.version]))
                    Text(verbatim: text("rep.disclaimerMedical"))
                    Text(verbatim: text("rep.disclaimerEdited"))
                }
                .font(.system(size: 8))
                .padding(.top, 10)
                .frame(maxWidth: .infinity, alignment: .leading))
        }

        // MARK: R-1, the neurologist report

        private func neurologist(_ blocks: inout AuraReportBlocks) {
            let numbers = ReportData.neurologist(source.input)
            let counted = ReportData.counted(source.input.seizures, in: period)

            if !numbers.openQuestions.isEmpty {
                blocks.heading(text("rep.n.questions"))
                for (index, question) in numbers.openQuestions.enumerated() {
                    blocks.line("\(index + 1). \(question.text)")
                }
            }

            blocks.heading(text("rep.sumTitle"))
            blocks.add(AuraReportFacts(facts: glance(numbers)))

            blocks.heading(text("rep.flags"))
            flags(&blocks, numbers: numbers, counted: counted)

            clinical(&blocks, numbers: numbers)
            charts(&blocks, numbers: numbers)
            bodyMap(&blocks, counted: counted)
            medicines(&blocks, numbers: numbers)
            context(&blocks, numbers: numbers)

            if numbers.wellbeingEntries > 0 {
                blocks.heading(text("rep.wellbeing"))
                blocks.line(
                    text(
                        "rep.wbDays",
                        [
                            "entries": "\(numbers.wellbeingEntries)",
                            "days": "\(numbers.wellbeingDays)",
                        ]))
                if !numbers.moods.isEmpty {
                    blocks.subheading(text("rep.wbScale"))
                    blocks.line(counts(numbers.moods))
                }
                if !numbers.feelings.isEmpty {
                    blocks.subheading(text("rep.wbFeelings"))
                    blocks.line(counts(numbers.feelings))
                }
            }

            if !source.notes.isEmpty {
                blocks.heading(text("rep.triggersAndNotes"))
                blocks.line(source.notes)
            }

            recent(&blocks, counted: counted)
            details(&blocks, counted: counted)
            quality(&blocks, numbers: numbers)
        }

        private func glance(_ numbers: ReportNumbers) -> [(String, String)] {
            let none = "–"
            let change: String =
                numbers.changePercent.map {
                    "\(numbers.previousPeriodSeizures) (\($0 > 0 ? "+" : "")\($0) %)"
                }
                ?? "\(numbers.previousPeriodSeizures)"
            return [
                (text("rep.sumSeizures"), "\(numbers.seizures)"),
                (text("rep.statDays"), "\(numbers.daysWithSeizures)"),
                (text("rep.statTypes"), "\(numbers.types)"),
                (text("rep.avgDuration"), numbers.averageLengthSec.map(text.length) ?? none),
                (text("rep.sumLongest"), numbers.longestLengthSec.map(text.length) ?? none),
                (
                    text("rep.sumLast"),
                    numbers.lastSeizureDay.map { text.day($0, zone: zone) } ?? none
                ),
                (text("rep.sumBefore"), change),
                (text("rep.sumClusters"), "\(numbers.inCluster)"),
            ]
        }

        private func flags(
            _ blocks: inout AuraReportBlocks, numbers: ReportNumbers, counted: [SeizureRecord]
        ) {
            let plan = source.input.plan
            blocks.line(
                text(
                    "rep.flagLong",
                    ["minutes": "\(numbers.prolongedMinutes)", "count": "\(numbers.prolonged)"]),
                bold: numbers.prolonged > 0)
            if numbers.autoStopped > 0 {
                blocks.line(text("rep.flagAuto", ["count": "\(numbers.autoStopped)"]), bold: true)
                blocks.line(text("rep.flagAutoDetail"))
            }
            blocks.line(
                text("rep.badgeCluster", ["count": "\(plan.clusterMinCount)"])
                    + ": \(numbers.inCluster)")
            blocks.line(
                text(
                    "rep.n.halves",
                    ["first": "\(numbers.firstHalf)", "second": "\(numbers.secondHalf)"]))
            let edited = counted.filter { seizure in
                [seizure.start, seizure.auraEnd, seizure.seizureEnd, seizure.recoveryEnd]
                    .contains { $0?.source == PhaseSource.edited }
            }.count
            if edited > 0 { blocks.line(text("rep.flagEdited", ["count": "\(edited)"])) }
            let triggered = counted.filter { !$0.triggerCodes.isEmpty }.count
            blocks.line(text("rep.flagTriggers", ["count": "\(triggered)"]))
            blocks.line(
                text(
                    "rep.planRule",
                    [
                        "minutes": "\(plan.alertMinutes)", "count": "\(plan.clusterMinCount)",
                        "window": "\(plan.clusterWindowMinutes) min",
                    ]))
        }

        /// For the neurologist and the surgical team: counts only, never an interpretation.
        private func clinical(_ blocks: inout AuraReportBlocks, numbers: ReportNumbers) {
            blocks.heading(text("rep.n.clinicalTitle"))
            blocks.line(text("rep.n.clinicalHelp"))
            var lines = [
                text("rep.n.per28", ["value": text.decimal(numbers.per28Days)]),
                numbers.changePercent.map {
                    text("rep.n.change", ["percent": "\($0 > 0 ? "+" : "")\($0)"])
                }
                    ?? text("rep.n.changeNone"),
                text("rep.n.longestFree", ["days": "\(numbers.longestFreeDays)"]),
                text("rep.n.bilateral", ["count": "\(numbers.bilateralTonicClonic)"]),
                text("rep.n.withAura", ["count": "\(numbers.withAura)"]),
                text(
                    "rep.n.captured",
                    ["video": "\(numbers.withVideo)", "eeg": "\(numbers.inEegSession)"]),
            ]
            if let last = numbers.lastSeizureDay {
                lines.insert(text("rep.n.lastSeizure", ["date": text.day(last, zone: zone)]), at: 3)
            }
            for line in lines { blocks.line(line) }

            blocks.subheading(text("rep.awareness"))
            blocks.line(
                ["preserved", "impaired", "unknown"].map {
                    "\(text("rep.n.\($0)")): \(numbers.awareness[$0] ?? 0)"
                }.joined(separator: " · "))

            blocks.subheading(text("rep.n.firstSigns"))
            if numbers.firstSigns.isEmpty {
                blocks.line(text("rep.n.none"))
            } else {
                blocks.table(
                    [text("rep.symptomPath"), text("rep.n.count")], widths: [0.8, 0.2],
                    rows: numbers.firstSigns.map { [label($0.code), "\($0.count)"] })
            }
            blocks.subheading(text("rep.n.side"))
            blocks.line(
                ["left", "right", "both", "notGiven"].map {
                    "\(text("rep.n.\($0)")): \(numbers.firstSignSide[$0] ?? 0)"
                }.joined(separator: " · "))

            blocks.subheading(text("rep.exRecovery"))
            if let recovery = numbers.recovery {
                blocks.line(
                    text(
                        "rep.exRecoveryStats",
                        [
                            "n": "\(recovery.count)", "median": text.length(recovery.median),
                            "min": text.length(recovery.shortest),
                            "max": text.length(recovery.longest),
                        ]))
            } else {
                blocks.line(text("rep.exRecoveryNone"))
            }

            blocks.subheading(text("rep.exTime"))
            blocks.line(text("rep.exTimeHelp"))
            blocks.add(
                AuraReportBars(
                    bars: [
                        ("night", "rep.tdNight"), ("morning", "rep.tdMorning"),
                        ("afternoon", "rep.tdAfternoon"), ("evening", "rep.tdEvening"),
                    ].map { (text($0.1), numbers.timeOfDay[$0.0] ?? 0) }, height: 80))
        }

        private func charts(_ blocks: inout AuraReportBlocks, numbers: ReportNumbers) {
            blocks.heading(text("rep.trends"))
            let (unit, bars) = frequencyBars(numbers.perDay)
            blocks.subheading(text("rep.chartFrequency", ["unit": text("rep.unit.\(unit)")]))
            blocks.add(AuraReportBars(bars: bars))
            blocks.subheading(text("rep.chartTypes"))
            if numbers.kinds.isEmpty {
                blocks.line(text("rep.ilaeNone"))
            } else {
                blocks.table(
                    [text("rep.type"), text("rep.n.count")], widths: [0.8, 0.2],
                    rows: numbers.kinds.map { [kindName($0.code), "\($0.count)"] })
            }
        }

        /// Where signs were noted (N8c.6): the heat map from the front and the back, the sides,
        /// and the areas as a table. Left out when no seizure in the period noted a place.
        private func bodyMap(_ blocks: inout AuraReportBlocks, counted: [SeizureRecord]) {
            guard let catalogue = try? Catalogue.bundled() else { return }
            let counts = BodyMap.counts(counted, catalogue: catalogue)
            guard counts.withPlaces > 0 else { return }
            blocks.heading(text("rep.n.bodyMap"))
            blocks.line(
                text(
                    "rep.n.bodyMapNote",
                    ["with": "\(counts.withPlaces)", "total": "\(counts.seizures)"]))
            if let outline = source.bodyOutline {
                blocks.add(
                    AuraBodyHeatFigures(
                        outline: outline, counts: counts.noted, frontTitle: text("rep.n.front"),
                        backTitle: text("rep.n.back"), keyTitle: text("rep.n.bodyKey"),
                        textColour: .black)
                )
            }
            blocks.line(
                text(
                    "rep.n.bodySides",
                    [
                        "left": "\(counts.leftOnly)", "right": "\(counts.rightOnly)",
                        "both": "\(counts.bothSides)", "whole": "\(counts.wholeBody)",
                    ]))
            blocks.table(
                [text("rep.n.bodyArea"), text("rep.n.bodyNoted"), text("rep.n.bodyStarted")],
                widths: [0.6, 0.2, 0.2],
                rows: counts.ranked.map { row in
                    [row.place.label({ label($0) }), "\(row.noted)", "\(row.started)"]
                })
        }

        /// Per day up to 2 months, per week up to a year, else per month.
        private func frequencyBars(_ perDay: [CodeCount]) -> (String, [(label: String, count: Int)])
        {
            if perDay.count <= 62 {
                return ("day", perDay.map { (String($0.code.suffix(5)), $0.count) })
            }
            if perDay.count <= 366 {
                let weeks = stride(from: 0, to: perDay.count, by: 7).map { start in
                    let slice = perDay[start..<min(start + 7, perDay.count)]
                    return (
                        String(slice.first?.code.suffix(5) ?? ""), slice.reduce(0) { $0 + $1.count }
                    )
                }
                return ("week", weeks)
            }
            var months: [(label: String, count: Int)] = []
            for day in perDay {
                let month = String(day.code.prefix(7))
                if months.last?.label == month {
                    months[months.count - 1].count += day.count
                } else {
                    months.append((month, day.count))
                }
            }
            return ("month", months)
        }

        private func medicines(_ blocks: inout AuraReportBlocks, numbers: ReportNumbers) {
            let medications = source.input.medications.filter {
                $0.active || ($0.stoppedAtMs.map { period.contains(ms: $0) } ?? false)
            }
            blocks.heading(text("rep.currentMeds"))
            if medications.isEmpty {
                blocks.line(text("rep.n.none"))
            } else {
                blocks.table(
                    [text("rep.drug"), text("rep.dose"), text("rep.frequency")],
                    widths: [0.4, 0.3, 0.3],
                    rows: medications.map { medication in
                        var name = medication.name
                        if !medication.regimen.activeIngredient.isEmpty
                            && medication.regimen.activeIngredient != medication.name
                        {
                            name += " (\(medication.regimen.activeIngredient))"
                        }
                        if let stopped = medication.stoppedAtMs {
                            name +=
                                "\n"
                                + text(
                                    "rep.stoppedOn", ["date": text.dateTime(stopped, zone: zone)])
                        }
                        return [name, dose(medication.regimen), frequency(medication.regimen)]
                    })
            }

            blocks.subheading(text("rep.sumAdherence"))
            if numbers.doses.isEmpty {
                blocks.line(text("rep.n.dosesNone"))
            } else {
                for doses in numbers.doses {
                    let name =
                        source.input.medications.first { $0.id == doses.medicationId }?.name
                        ?? doses.medicationId
                    var line =
                        "\(name): "
                        + text(
                            "rep.n.adherence",
                            [
                                "taken": "\(doses.taken)", "early": "\(doses.early)",
                                "late": "\(doses.late)", "missed": "\(doses.missed)",
                                "assumed": "\(doses.assumed)",
                            ])
                    if let percent = doses.takenPercent {
                        line += " " + text("rep.n.takenPercent", ["percent": "\(percent)"])
                    }
                    blocks.line(line)
                }
                if numbers.doses.contains(where: { $0.assumed > 0 }) {
                    blocks.line(text("rep.assumedNote"))
                }
            }
            blocks.line("\(text("rep.rescueUse")): \(numbers.rescueUses)")

            blocks.heading(text("rep.medChanges"))
            let changes = ReportData.eventLog(source.input).changes.filter { !$0.isBaseline }
            if changes.isEmpty {
                blocks.line(text("rep.exMedFreqNone"))
            }
            for change in changes {
                blocks.line(changeLine(change), bold: true)
                if !change.note.isEmpty { blocks.line(change.note) }
                if let effect = numbers.changeEffects.first(where: { $0.changeId == change.id }) {
                    blocks.line(
                        text(
                            "rep.n.beforeAfter",
                            ["before": "\(effect.before)", "after": "\(effect.after)"]))
                }
            }
        }

        private func context(_ blocks: inout AuraReportBlocks, numbers: ReportNumbers) {
            blocks.heading(text("rep.clinical"))
            blocks.subheading(text("rep.n.triggers"))
            blocks.line(numbers.triggers.isEmpty ? text("rep.n.none") : counts(numbers.triggers))
            blocks.subheading(text("rep.afterSymptoms"))
            blocks.line(numbers.findings.isEmpty ? text("rep.noAfter") : counts(numbers.findings))
            blocks.subheading(text("rep.symptomLog"))
            if numbers.symptoms.isEmpty {
                blocks.line(text("rep.n.none"))
            } else {
                blocks.table(
                    [text("rep.symptomPath"), text("rep.n.count")], widths: [0.8, 0.2],
                    rows: numbers.symptoms.map { [label($0.code), "\($0.count)"] })
            }
        }

        /// The last 20 counted seizures, newest first.
        private func recent(_ blocks: inout AuraReportBlocks, counted: [SeizureRecord]) {
            let newest = Array(counted.sorted { $0.start.atMs > $1.start.atMs }.prefix(20))
            blocks.heading(text("rep.recent", ["count": "\(newest.count)"]))
            if newest.isEmpty {
                blocks.line(text("rep.n.noSeizures"))
                return
            }
            let plan = source.input.plan
            blocks.table(
                [text("rep.date"), text("rep.type"), text("rep.duration"), text("rep.notes")],
                widths: [0.24, 0.32, 0.14, 0.30],
                rows: newest.map { seizure in
                    var marks: [String] = []
                    if ReportData.isProlonged(seizure, plan: plan) {
                        marks.append(text("rep.badgeLong", ["minutes": "\(plan.alertMinutes)"]))
                    }
                    if seizure.video != nil { marks.append(text("rep.video")) }
                    return [
                        text.dateTime(seizure.start.atMs, zone: zone), text.kind(seizure),
                        text.length(of: seizure), marks.joined(separator: ", "),
                    ]
                })
        }

        /// Every symptom of the last 10 seizures in order, with where on the body and the phases.
        private func details(_ blocks: inout AuraReportBlocks, counted: [SeizureRecord]) {
            let newest = counted.sorted { $0.start.atMs > $1.start.atMs }.prefix(10)
            guard !newest.isEmpty else { return }
            blocks.heading(text("rep.details"))
            for seizure in newest {
                blocks.subheading(
                    "\(text.dateTime(seizure.start.atMs, zone: zone)) · \(text.kind(seizure))")
                let lengths = SeizureLengths(seizure.phases)
                let none = "–"
                blocks.line(
                    text(
                        "rep.n.phases",
                        [
                            "aura": lengths.auraSec.map(text.length) ?? none,
                            "seizure": text.length(of: seizure),
                            "recovery": lengths.recoverySec.map(text.length) ?? none,
                        ]))
                let symptoms = seizure.symptoms.sorted { $0.order < $1.order }.map { entry in
                    var words = BodyPlace.labels(entry.places, label)
                    if let way = entry.direction { words.append(label("direction.\(way)")) }
                    let area = words.isEmpty ? "" : " (\(words.joined(separator: ", ")))"
                    let phase = entry.phase == "aura" ? "\(text("rep.aura")): " : ""
                    return "\(phase)\(label(entry.code))\(area)"
                }
                if !symptoms.isEmpty {
                    blocks.line("\(text("rep.symptoms")): \(symptoms.joined(separator: " → "))")
                }
                let findings = seizure.afterFindings.map { $0.customLabel ?? label($0.code) }
                if !findings.isEmpty {
                    blocks.line("\(text("rep.afterSymptoms")): \(findings.joined(separator: ", "))")
                }
                if !seizure.triggerCodes.isEmpty {
                    blocks.line(
                        "\(text("rep.n.triggers")): \(seizure.triggerCodes.map(label).joined(separator: ", "))"
                    )
                }
                if !seizure.notes.isEmpty { blocks.line("\(text("rep.notes")): \(seizure.notes)") }
            }
        }

        private func quality(_ blocks: inout AuraReportBlocks, numbers: ReportNumbers) {
            blocks.heading(text("rep.quality"))
            blocks.line(
                [
                    "\(text("rep.fully")): \(numbers.fully)",
                    "\(text("rep.partial")): \(numbers.partly)",
                    "\(text("rep.untagged")): \(numbers.noDetails)",
                ].joined(separator: " · "))
            if let confidence = numbers.confidence {
                blocks.line(
                    "\(text("rep.confidence")): \(text("rep.confidence.\(confidence.rawValue.uppercased())"))"
                )
            }
            blocks.line(
                text(
                    "rep.n.excluded",
                    [
                        "cancelled": "\(source.cancelled)", "recording": "\(source.stillRecording)",
                        "unreadable": "\(numbers.unreadable)",
                    ]))
        }

        // MARK: R-2, the event log

        private func eventLog(_ blocks: inout AuraReportBlocks) {
            let log = ReportData.eventLog(source.input)
            blocks.heading(text("rep.seizuresInPeriod", ["count": "\(log.seizures.count)"]))
            if log.seizures.isEmpty {
                blocks.line(text("rep.n.noSeizures"))
            } else {
                blocks.table(
                    [text("rep.date"), text("rep.type"), text("rep.duration"), text("rep.notes")],
                    widths: [0.24, 0.3, 0.14, 0.32],
                    rows: log.seizures.map {
                        [
                            text.dateTime($0.start.atMs, zone: zone), text.kind($0),
                            text.length(of: $0), $0.notes,
                        ]
                    })
            }
            blocks.heading(text("rep.medChanges"))
            let changes = log.changes.filter { !$0.isBaseline }
            if changes.isEmpty { blocks.line(text("rep.exMedFreqNone")) }
            for change in changes {
                blocks.line(changeLine(change))
                if !change.note.isEmpty { blocks.line(change.note) }
            }
        }

        // MARK: R-3, the monthly diary

        private var monthName: String {
            guard let ms = LocalDates.parseDate("\(month)-01", zone: zone) else { return month }
            return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                Date.FormatStyle(locale: text.locale, timeZone: zone).month(.wide).year())
        }

        private func monthlyDiary(_ blocks: inout AuraReportBlocks) {
            let days =
                ReportData.monthlyDiary(month: month, seizures: source.input.seizures, zone: zone)
                ?? []
            let total = days.reduce(0) { $0 + $1.seizures.count }
            blocks.heading(text("rep.diaryTotal", ["count": "\(total)"]))
            let plan = source.input.plan
            blocks.table(
                [text("rep.date"), text("rep.seizure"), text("rep.notes")],
                widths: [0.22, 0.5, 0.28],
                rows: days.map { day in
                    let seizures = day.seizures.sorted { $0.start.atMs < $1.start.atMs }
                    let lines = seizures.map {
                        "\(text.time($0.start.atMs, zone: zone)) \(text.kind($0)) \(text.length(of: $0))"
                    }
                    var notes: [String] = []
                    if seizures.contains(where: { ReportData.isProlonged($0, plan: plan) }) {
                        notes.append(text("rep.badgeLong", ["minutes": "\(plan.alertMinutes)"]))
                    }
                    if seizures.contains(where: { !$0.triggerCodes.isEmpty }) {
                        notes.append(text("rep.diaryTrigger"))
                    }
                    return [
                        text.day(day.day, zone: zone), lines.joined(separator: "\n"),
                        notes.joined(separator: ", "),
                    ]
                })
            blocks.heading(text("rep.currentMeds"))
            let active = source.input.medications.filter(\.active)
            if active.isEmpty { blocks.line(text("rep.n.none")) }
            for medication in active {
                blocks.line(
                    "\(medication.name) · \(dose(medication.regimen)) · \(frequency(medication.regimen))"
                )
            }
            blocks.heading(text("rep.medChanges"))
            let changes = source.input.medicationChanges.filter {
                !$0.isBaseline && LocalDates.monthKey(ms: $0.effectiveAtMs, zone: zone) == month
            }.sorted { $0.effectiveAtMs < $1.effectiveAtMs }
            if changes.isEmpty { blocks.line(text("rep.n.none")) }
            for change in changes { blocks.line(changeLine(change)) }
        }

        // MARK: R-4, the EEG diary

        private var session: EegSession? {
            source.eegSessions.first { $0.id == sessionId }
        }

        private func eegDiary(_ blocks: inout AuraReportBlocks) {
            guard let session else {
                blocks.line(text("rep.n.none"))
                return
            }
            blocks.heading(session.title.isEmpty ? text("rep.titleEeg") : session.title)
            var facts = [(text("rep.eegStart"), text.dateTime(session.startMs, zone: zone))]
            if let planned = session.plannedEndMs {
                facts.append((text("rep.eegPlanned"), text.dateTime(planned, zone: zone)))
            }
            facts.append(
                (
                    text("rep.eegEnd"),
                    session.actualEndMs.map { text.dateTime($0, zone: zone) } ?? "–"
                ))
            facts.append((text("rep.eegClock"), clock(session.recorderOffsetSec)))
            blocks.add(AuraReportFacts(facts: facts))
            if !session.notes.isEmpty { blocks.line(session.notes) }
            let entries = source.eegActivities.filter { $0.sessionId == session.id }
            let doses = EegDiary.doses(
                in: session, logs: source.input.doseLogs, nowMs: source.nowMs)
            blocks.subheading(text("rep.eegTimeline"))
            blocks.add(
                AuraEegTimelineChart(
                    input: .init(
                        session: session, entries: entries, doses: doses, nowMs: source.nowMs,
                        catalogue: Self.catalogue)
                )
                .frame(height: 160))
            let lines = ReportData.eegDiary(
                session: session, activities: entries,
                seizures: source.input.seizures, nowMs: source.nowMs)
            // A seizure reference in the diary is printed once, as its seizure.
            var rows: [(Int64, [String])] = lines.compactMap { line in
                switch line {
                case .activity(let entry):
                    entry.kind == EegActivity.seizureReference
                        ? nil : (entry.startMs, entryRow(entry, session: session))
                case .seizure(let seizure):
                    (
                        seizure.start.atMs,
                        [
                            times(seizure.start.atMs, session),
                            "\(text("rep.seizure")): \(text.kind(seizure)) \(text.length(of: seizure))",
                            "", seizure.notes,
                        ]
                    )
                }
            }
            rows += doses.map { dose in
                let name = source.input.medications.first { $0.id == dose.medicationId }?.name ?? ""
                return (
                    dose.takenAtMs,
                    [
                        times(dose.takenAtMs, session), "\(text("rep.eegDose")): \(name)", "",
                        dose.note,
                    ]
                )
            }
            blocks.table(
                [text("rep.time"), text("rep.eegWhat"), text("rep.eegMood"), text("rep.notes")],
                widths: [0.22, 0.38, 0.17, 0.23],
                rows: rows.sorted { $0.0 < $1.0 }.map(\.1))
        }

        /// The catalogue: the diary's groups and moments for the drawn timeline.
        private static let catalogue = try? Catalogue.bundled()

        /// Phone time, and recorder time when the clock was checked (D10).
        private func times(_ ms: Int64, _ session: EegSession) -> String {
            let phone = text.time(ms, zone: zone)
            guard let offset = session.recorderOffsetSec else { return phone }
            let recorder = Date(
                timeIntervalSince1970: Double(EegDiary.recorderMs(ms, offsetSec: offset)) / 1000
            ).formatted(
                Date.FormatStyle(
                    date: .omitted, time: .standard, locale: text.locale, timeZone: zone))
            return "\(phone)\n\(text("rep.eegRecorderTime")): \(recorder)"
        }

        private func clock(_ offset: Int?) -> String {
            guard let offset else { return text("rep.eegClockNone") }
            if offset == 0 { return text("rep.eegClockSame") }
            let length = Duration.seconds(abs(offset)).formatted(
                .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
            return text(offset < 0 ? "rep.eegClockBehind" : "rep.eegClockAhead", ["length": length])
        }

        private func entryRow(_ entry: EegActivity, session: EegSession) -> [String] {
            let time = times(entry.startMs, session)
            if entry.kind == EegActivity.event {
                var what = text("rep.eegFelt")
                if !entry.symptomCodes.isEmpty {
                    what += ": " + entry.symptomCodes.map(label).joined(separator: ", ")
                }
                switch entry.eventButton {
                case true?: what += ". " + text("rep.eegButtonYes")
                case false?: what += ". " + text("rep.eegButtonNo")
                case nil: break
                }
                return [time, what, "", entry.notes]
            }
            var what = entry.activityCode.map(label) ?? entry.customText
            let moment =
                Self.catalogue.map(EegDiary.momentCodes)?.contains(
                    entry.activityCode ?? "") ?? false
            if !moment {
                if let end = entry.endMs {
                    let length = Duration.seconds(
                        entry.durationSec ?? EegDiary.lengthSec(startMs: entry.startMs, endMs: end)
                    ).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
                    what +=
                        " (\(times(end, session).replacingOccurrences(of: "\n", with: ", ")), \(text("rep.eegLength")) \(length))"
                } else {
                    what += " (\(text("rep.eegUntilNext")))"
                }
            }
            let felt = ([entry.moodCode].compactMap { $0 } + entry.feelings).map(label)
            return [time, what, felt.joined(separator: ", "), entry.notes]
        }

        // MARK: Words

        private func label(_ code: String) -> String {
            code.hasPrefix("rep.") ? text(code) : text.label(code, custom: source.customCodes)
        }

        private func counts(_ counts: [CodeCount]) -> String {
            counts.map { "\(label($0.code)): \($0.count)" }.joined(separator: " · ")
        }

        private func kindName(_ key: String) -> String {
            if key.hasPrefix("profile:") {
                let id = String(key.dropFirst("profile:".count))
                return source.input.seizures.first { $0.profile?.id == id }?.profile?.name ?? id
            }
            if key.hasPrefix("ilae2025:") {
                return text.typeName(String(key.dropFirst("ilae2025:".count)))
            }
            return key
        }

        private func dose(_ regimen: Regimen) -> String {
            guard let dose = regimen.dose else { return "" }
            let number = dose.formatted(
                .number.precision(.fractionLength(0...2)).locale(text.locale))
            return "\(number) \(regimen.unit)".trimmingCharacters(in: .whitespaces)
        }

        /// The schedule as clinicians write it (OD, BD, TDS, QDS) with the times; when needed in words.
        private func frequency(_ regimen: Regimen) -> String {
            if regimen.frequency == "PRN" { return text("rep.asNeeded") }
            return ([regimen.frequency] + regimen.scheduledTimes.sorted()).joined(separator: " ")
        }

        private func changeLine(_ change: MedicationChange) -> String {
            let type =
                ["started", "changed", "stopped", "correction"].contains(change.type)
                ? text("rep.n.\(change.type)") : change.type
            var line =
                "\(text.dateTime(change.effectiveAtMs, zone: zone)) · \(change.medicationName) · \(type)"
            if let from = change.from, let to = change.to, change.type == "changed" {
                line += ": \(dose(from)) \(frequency(from)) → \(dose(to)) \(frequency(to))"
            } else if let to = change.to, change.type == "started" {
                line += ": \(dose(to)) \(frequency(to))"
            }
            return line
        }
    }
#endif
