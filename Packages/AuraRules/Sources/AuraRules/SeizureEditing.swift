// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The time from one symptom to the next as a person would say it (docs/spec/editor.md#gaps).
public enum SymptomGap: String, Sendable, Equatable, CaseIterable {
    case unknown, same, few, s10, s30, m1, custom

    /// The preset's time in ms; `nil` for `unknown` and `custom`.
    public var presetMs: Int64? {
        switch self {
        case .same: 0
        case .few: 3000
        case .s10: 10_000
        case .s30: 30_000
        case .m1: 60_000
        case .unknown, .custom: nil
        }
    }
}

/// One symptom of the draft: what the editor's timeline shows and changes.
public struct DraftItem: Sendable, Equatable, Identifiable {
    public var id: String
    public var code: String
    /// The phase code (`prodrome`, `aura`, `seizure`, `recovery`, or one this version does not know).
    public var phase: String
    public var area: BodyArea?
    public var gap: SymptomGap
    /// The typed time since the previous symptom when `gap` is `custom`.
    public var customMs: Int64?
    /// The gap exactly as saved (for example tapped live); kept until the gap, phase or order changes.
    public var saved: SymptomOffset?

    public init(
        id: String, code: String, phase: String, area: BodyArea? = nil,
        gap: SymptomGap = .unknown, customMs: Int64? = nil, saved: SymptomOffset? = nil
    ) {
        self.id = id
        self.code = code
        self.phase = phase
        self.area = area
        self.gap = gap
        self.customMs = customMs
        self.saved = saved
    }
}

/// The four phase marks by name.
public enum PhaseKey: String, Sendable, CaseIterable {
    case start, auraEnd, seizureEnd, recoveryEnd
}

/// The editor's working copy of a seizure (docs/spec/editor.md#draft).
public struct SeizureDraft: Sendable, Equatable {
    public var seizureId: String
    public var isPast: Bool
    public var status: String
    public var startMs: Int64
    public var auraEndMs: Int64?
    public var seizureEndMs: Int64?
    public var recoveryEndMs: Int64?
    public var sources: [PhaseKey: String]
    public var items: [DraftItem]
    public var ilae2025: IlaeAnswers
    public var profile: ProfileSnapshot?
    /// The items the chosen profile added, so choosing another can take them away. Not saved.
    public var profileItems: [String]
    public var triggers: [String]
    public var findings: [String]
    /// The person's own findings, in their own words.
    public var customFindings: [String]
    public var notes: String
    /// How long before Start the first warning signs came, in seconds; `nil` when none.
    public var prodromeSec: Double?
    public var notBackYet: Bool
    /// The 12-minute rule ended the recording and the seizure end is not known.
    public var stoppedByTimer: Bool

    public init(
        seizureId: String = "", isPast: Bool = false, status: String = "recorded",
        startMs: Int64 = 0, auraEndMs: Int64? = nil, seizureEndMs: Int64? = nil,
        recoveryEndMs: Int64? = nil, sources: [PhaseKey: String] = [:], items: [DraftItem] = [],
        ilae2025: IlaeAnswers = IlaeAnswers(), profile: ProfileSnapshot? = nil,
        profileItems: [String] = [], triggers: [String] = [], findings: [String] = [],
        customFindings: [String] = [], notes: String = "", prodromeSec: Double? = nil,
        notBackYet: Bool = false, stoppedByTimer: Bool = false
    ) {
        self.seizureId = seizureId
        self.isPast = isPast
        self.status = status
        self.startMs = startMs
        self.auraEndMs = auraEndMs
        self.seizureEndMs = seizureEndMs
        self.recoveryEndMs = recoveryEndMs
        self.sources = sources
        self.items = items
        self.ilae2025 = ilae2025
        self.profile = profile
        self.profileItems = profileItems
        self.triggers = triggers
        self.findings = findings
        self.customFindings = customFindings
        self.notes = notes
        self.prodromeSec = prodromeSec
        self.notBackYet = notBackYet
        self.stoppedByTimer = stoppedByTimer
    }

    public func mark(_ key: PhaseKey) -> Int64? {
        switch key {
        case .start: startMs
        case .auraEnd: auraEndMs
        case .seizureEnd: seizureEndMs
        case .recoveryEnd: recoveryEndMs
        }
    }

    public func source(_ key: PhaseKey) -> String { sources[key] ?? PhaseSource.timed }

    public var phases: SeizurePhases {
        SeizurePhases(
            startMs: startMs, auraEndMs: auraEndMs, seizureEndMs: seizureEndMs,
            recoveryEndMs: recoveryEndMs)
    }
}

/// How a symptom's place on the body is chosen (docs/spec/editor.md#area).
public enum AreaRule: Sendable, Equatable {
    case none
    case ask
    case fixed(BodyArea)
}

/// The rules of the seizure editor (docs/spec/editor.md). Pure functions; the screens call them.
public enum SeizureEditing {
    public static let phaseOrder: [String] = SymptomPhase.allCases.map(\.rawValue)
    private static let prodrome = SymptomPhase.prodrome.rawValue
    public static let maxProdromeSec = 7 * 24 * 3600

    // MARK: Order and entries

    /// Phase by phase, keeping the order inside each phase. Items in a phase this version does not
    /// know come last, never dropped (D-18).
    public static func inSeizureOrder(_ items: [DraftItem]) -> [DraftItem] {
        phaseOrder.flatMap { phase in items.filter { $0.phase == phase } }
            + items.filter { !phaseOrder.contains($0.phase) }
    }

    /// The first sign: the first symptom that is not a warning sign.
    public static func firstSign(_ items: [DraftItem]) -> DraftItem? {
        inSeizureOrder(items).first { $0.phase != prodrome }
    }

    /// The symptoms as saved (docs/spec/editor.md#entries).
    public static func entries(_ items: [DraftItem]) -> [SymptomEntry] {
        let ordered = inSeizureOrder(items)
        let first = ordered.firstIndex { $0.phase != prodrome }
        var moment = -1
        return ordered.enumerated().map { index, item in
            let isProdrome = item.phase == prodrome
            let offset: SymptomOffset
            if isProdrome {
                offset = .unknown
            } else if let saved = item.saved {
                offset = saved
            } else if index == first || item.gap == .unknown {
                offset = .unknown
            } else if item.gap == .custom {
                offset = item.customMs.map(SymptomOffset.approximate) ?? .unknown
            } else if let preset = item.gap.presetMs {
                offset = item.gap == .same ? .exact(preset) : .approximate(preset)
            } else {
                offset = .unknown
            }
            if isProdrome || index == first || item.gap != .same { moment += 1 }
            return SymptomEntry(
                id: item.id, code: item.code, area: item.area, moment: moment, order: index,
                sincePrevious: offset, isFirst: index == first, phase: item.phase)
        }
    }

    // MARK: Draft

    /// How a saved gap shows on its delay card (docs/spec/editor.md#draft).
    public static func gap(of offset: SymptomOffset, first: Bool) -> (SymptomGap, Int64?) {
        guard !first, offset.kind != SymptomOffset.unknownKind, let ms = offset.ms else {
            return (.unknown, nil)
        }
        if offset.kind == SymptomOffset.exactKind && ms <= 500 { return (.same, nil) }
        if offset.kind == SymptomOffset.approximateKind,
            let preset = SymptomGap.allCases.first(where: { $0 != .same && $0.presetMs == ms })
        {
            return (preset, nil)
        }
        return (.custom, ms)
    }

    public static func draft(from record: SeizureRecord) -> SeizureDraft {
        let entries = record.symptoms.sorted { $0.order < $1.order }
        let items = entries.enumerated().map { index, entry in
            let (gap, customMs) = gap(
                of: entry.sincePrevious,
                first: index == 0 || entry.isFirst || entry.phase == prodrome)
            return DraftItem(
                id: entry.id, code: entry.code, phase: entry.phase, area: entry.area, gap: gap,
                customMs: customMs, saved: entry.sincePrevious)
        }
        var sources: [PhaseKey: String] = [.start: record.start.source]
        sources[.auraEnd] = record.auraEnd?.source ?? PhaseSource.timed
        sources[.seizureEnd] = record.seizureEnd?.source ?? PhaseSource.timed
        sources[.recoveryEnd] = record.recoveryEnd?.source ?? PhaseSource.timed
        return SeizureDraft(
            seizureId: record.id, isPast: record.isManualEntry, status: record.status,
            startMs: record.start.atMs, auraEndMs: record.auraEnd?.atMs,
            seizureEndMs: record.seizureEnd?.atMs, recoveryEndMs: record.recoveryEnd?.atMs,
            sources: sources, items: items, ilae2025: record.ilae2025 ?? IlaeAnswers(),
            profile: record.profile, triggers: record.triggerCodes,
            findings: record.afterFindings.filter { $0.code != FindingEntry.customCode }.map(
                \.code),
            customFindings: record.afterFindings.filter { $0.code == FindingEntry.customCode }
                .map { $0.customLabel ?? "" },
            notes: record.notes, prodromeSec: record.prodromeSecondsBefore.map(Double.init),
            notBackYet: record.recoveryOngoing,
            stoppedByTimer: record.isEmergencyStop && record.seizureEnd == nil)
    }

    // MARK: Patch

    /// Whole seconds of warning, 0 when none.
    public static func prodromeSeconds(_ draft: SeizureDraft) -> Int {
        min(maxProdromeSec, max(0, Int((draft.prodromeSec ?? 0).rounded())))
    }

    /// What to save: only the fields changed since the draft was opened
    /// (docs/spec/editor.md#patch). `original` gives the saved finding areas.
    public static func patch(
        before: SeizureDraft, now: SeizureDraft, originalFindings: [FindingEntry]
    ) -> [String: AuraJSON] {
        var patch: [String: AuraJSON] = [:]
        let answers = Ilae.forSaving(now.ilae2025)
        if answers != Ilae.forSaving(before.ilae2025) { patch["ilae2025"] = answers?.json ?? .null }
        if now.profile != before.profile { patch["profile"] = now.profile?.json ?? .null }
        if now.items != before.items { patch["symptoms"] = .array(entries(now.items).map(\.json)) }
        if now.triggers != before.triggers {
            patch["triggerCodes"] = .array(now.triggers.map(AuraJSON.string))
        }
        if now.findings != before.findings || now.customFindings != before.customFindings {
            let kept = originalFindings.filter {
                $0.code != FindingEntry.customCode && now.findings.contains($0.code)
            }
            let added = now.findings.filter { code in !kept.contains { $0.code == code } }
                .map { FindingEntry(code: $0) }
            let custom = now.customFindings
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .map {
                    FindingEntry(
                        code: FindingEntry.customCode,
                        customLabel: String($0.prefix(FindingEntry.maxLabel)))
                }
            patch["afterFindings"] = .array((kept + added + custom).map(\.json))
        }
        if now.notes != before.notes { patch["notes"] = .string(String(now.notes.prefix(5000))) }
        if prodromeSeconds(now) != prodromeSeconds(before) {
            let seconds = prodromeSeconds(now)
            patch["prodromeSecondsBefore"] = seconds > 0 ? .int(seconds) : .null
        }
        if now.notBackYet != before.notBackYet { patch["recoveryOngoing"] = .bool(now.notBackYet) }
        if PhaseKey.allCases.contains(where: { now.mark($0) != before.mark($0) }) {
            var phases: [String: AuraJSON] = [:]
            for key in PhaseKey.allCases {
                guard let at = now.mark(key) else {
                    phases[key.rawValue] = .null
                    continue
                }
                let source =
                    at == before.mark(key)
                    ? now.source(key)
                    : (before.mark(key) == nil ? PhaseSource.enteredLater : PhaseSource.edited)
                phases[key.rawValue] = PhaseMark(atMs: at, source: source).json
            }
            patch["phases"] = .object(phases)
        }
        if now.status != before.status { patch["status"] = .string(now.status) }
        return patch
    }

    // MARK: Recovery

    /// From the end of the seizure to back to usual self, in whole seconds; `nil` when a mark is
    /// missing or the length is 0 or less (docs/spec/editor.md#recovery).
    public static func recoverySeconds(seizureEndMs: Int64?, recoveryEndMs: Int64?) -> Int? {
        guard let end = seizureEndMs, let back = recoveryEndMs else { return nil }
        let seconds = Int((Double(back - end) / 1000).rounded())
        return seconds > 0 ? seconds : nil
    }

    /// The recovery mark after typing a recovery length; 0 removes it. Without a seizure end the
    /// mark is not changed.
    public static func recoveryEnd(seizureEndMs: Int64?, recoveryEndMs: Int64?, settingSec: Int?)
        -> Int64?
    {
        guard let end = seizureEndMs else { return recoveryEndMs }
        let seconds = max(0, settingSec ?? 0)
        return seconds > 0 ? end + Int64(seconds) * 1000 : nil
    }

    // MARK: Phases shown

    /// The bands of the timeline: an aura-like seizure has no Seizure band unless symptoms are in it.
    public static func timelinePhases(ilae: IlaeAnswers, items: [DraftItem]) -> [SymptomPhase] {
        if Ilae.isAuraLike(ilae) && !items.contains(where: { $0.phase == "seizure" }) {
            return [.prodrome, .aura, .recovery]
        }
        return SymptomPhase.allCases
    }

    // MARK: Moving and adding

    /// A symptom moved to another phase goes last in it, with an unknown gap.
    public static func moved(_ items: [DraftItem], id: String, to phase: String) -> [DraftItem] {
        guard let item = items.first(where: { $0.id == id }), item.phase != phase else {
            return items
        }
        var moved = item
        moved.phase = phase
        moved.gap = .unknown
        moved.customMs = nil
        moved.saved = nil
        return items.filter { $0.id != id } + [moved]
    }

    /// Moves a symptom one place up or down inside its phase. The two symptoms swapped forget their
    /// saved gaps: those were measured for the old order.
    public static func shifted(_ items: [DraftItem], id: String, by step: Int) -> [DraftItem] {
        guard let item = items.first(where: { $0.id == id }) else { return items }
        let same = items.filter { $0.phase == item.phase }
        guard let at = same.firstIndex(where: { $0.id == id }), same.indices.contains(at + step)
        else { return items }
        var other = same[at + step]
        var mine = item
        other.saved = nil
        mine.saved = nil
        return items.map { $0.id == mine.id ? other : $0.id == other.id ? mine : $0 }
    }

    /// A new gap chosen on a delay card; a typed time (`custom`) carries its ms.
    public static func settingGap(
        _ items: [DraftItem], id: String, gap: SymptomGap, customMs: Int64? = nil
    ) -> [DraftItem] {
        items.map {
            guard $0.id == id else { return $0 }
            var item = $0
            item.gap = gap
            item.customMs = gap == .custom ? customMs : nil
            item.saved = nil
            return item
        }
    }

    public static func areaRule(code: String, catalogue: Catalogue) -> AreaRule {
        guard let symptom = catalogue.symptoms.first(where: { $0.code == code }) else {
            return .ask
        }
        if catalogue.symptomGroups.first(where: { $0.code == symptom.group })?.skipRegion == true {
            return .none
        }
        if let region = symptom.forceRegion {
            return .fixed(BodyArea(region: region, subRegion: symptom.forceSubRegion))
        }
        return .ask
    }

    public static func startingArea(code: String, catalogue: Catalogue) -> BodyArea? {
        if case .fixed(let area) = areaRule(code: code, catalogue: catalogue) { return area }
        return nil
    }

    public static func newItem(id: String, code: String, phase: String, catalogue: Catalogue)
        -> DraftItem
    {
        DraftItem(
            id: id, code: code, phase: phase, area: startingArea(code: code, catalogue: catalogue))
    }

    /// Adds signs after what is there, without a second copy of a sign already there (same code
    /// and phase) and without doubling one listed twice. Returns the new list and the added ids.
    public static func adding(
        _ signs: [SignItem], to items: [DraftItem], catalogue: Catalogue,
        newId: () -> String
    ) -> (items: [DraftItem], added: [String]) {
        var seen: Set<SignItem> = []
        let added = signs.filter { seen.insert($0).inserted }
            .filter { sign in !items.contains { $0.code == sign.code && $0.phase == sign.phase } }
            .map { newItem(id: newId(), code: $0.code, phase: $0.phase, catalogue: catalogue) }
        return (items + added, added.map(\.id))
    }

    /// The draft after the chosen profile changes (`to` nil: "Something different")
    /// (docs/spec/editor.md#profiles).
    public static func choosingProfile(
        _ draft: SeizureDraft, to profile: SeizureProfile?, profiles: [SeizureProfile],
        catalogue: Catalogue, newId: () -> String
    ) -> SeizureDraft {
        let from = draft.profile.flatMap { snapshot in profiles.first { $0.id == snapshot.id } }
        let kept = draft.items.filter { item in
            !(draft.profileItems.contains(item.id) && item.saved == nil
                && item.area == startingArea(code: item.code, catalogue: catalogue))
        }
        let (items, added) = adding(
            profile?.signs ?? [], to: kept, catalogue: catalogue, newId: newId)
        var next = draft
        next.ilae2025 = Ilae.switchProfile(
            current: draft.ilae2025, from: from?.ilae, to: profile?.ilae)
        next.profile = profile.map { ProfileSnapshot(id: $0.id, name: $0.name) }
        next.items = items
        next.profileItems = added
        return next
    }

    // MARK: Profiles and usual symptoms

    /// The profiles in the row (first 3 by position) and whether more than 12 are kept.
    public static func profileRow(_ profiles: [SeizureProfile]) -> (
        row: [SeizureProfile], more: [SeizureProfile], overLimit: Bool
    ) {
        let ordered = SeizureProfile.ordered(profiles)
        return (
            Array(ordered.prefix(SeizureProfile.inRow)),
            Array(ordered.dropFirst(SeizureProfile.inRow)),
            ordered.count > SeizureProfile.maxCount
        )
    }

    /// The symptoms had most often in a phase (docs/spec/editor.md#usual).
    public static func usualSymptoms(
        seizures: [(profileId: String?, symptoms: [SignItem])], profileId: String?, phase: String,
        count: Int = 6
    ) -> [String] {
        func tally(_ list: [(profileId: String?, symptoms: [SignItem])]) -> [String] {
            var counts: [String: Int] = [:]
            for seizure in list {
                for symptom in seizure.symptoms where symptom.phase == phase {
                    counts[symptom.code, default: 0] += 1
                }
            }
            return counts.sorted {
                $0.value != $1.value ? $0.value > $1.value : $0.key.bytewiseLess(than: $1.key)
            }.map(\.key)
        }
        let ofType = profileId.map { id in tally(seizures.filter { $0.profileId == id }) } ?? []
        let all =
            ofType.count >= 3 ? ofType : ofType + tally(seizures).filter { !ofType.contains($0) }
        return Array(all.prefix(count))
    }
}
