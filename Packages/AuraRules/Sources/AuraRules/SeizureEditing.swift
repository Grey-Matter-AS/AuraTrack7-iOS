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
    /// Where it showed (N8c); empty when not given.
    public var places: [BodyPlace]
    /// Which way, for a symptom that asks a direction (`left`, `right`), or `nil`.
    public var direction: String?
    public var gap: SymptomGap
    /// The typed time since the previous symptom when `gap` is `custom`.
    public var customMs: Int64?
    /// The gap exactly as saved (for example tapped live); kept until the gap, phase or order changes.
    public var saved: SymptomOffset?

    public init(
        id: String, code: String, phase: String, places: [BodyPlace] = [],
        direction: String? = nil, gap: SymptomGap = .unknown, customMs: Int64? = nil,
        saved: SymptomOffset? = nil
    ) {
        self.id = id
        self.code = code
        self.phase = phase
        self.places = places
        self.direction = direction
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
    /// Where it started and how it spread (N8c).
    public var spread: SeizureSpread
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
        spread: SeizureSpread = .none, ilae2025: IlaeAnswers = IlaeAnswers(),
        profile: ProfileSnapshot? = nil,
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
        self.spread = spread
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
                id: item.id, code: item.code, places: item.places, direction: item.direction,
                moment: moment, order: index,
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
                id: entry.id, code: entry.code, phase: entry.phase, places: entry.places,
                direction: entry.direction, gap: gap,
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
            sources: sources, items: items, spread: record.spread,
            ilae2025: record.ilae2025 ?? IlaeAnswers(),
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
    /// (docs/spec/editor.md#patch). `original` gives the saved finding areas; `stored` is the
    /// record as stored, so what this version does not read is kept (Patch 8, D-18): the keys of
    /// objects it does not know, and entries it cannot read, which stay at the end of their list.
    public static func patch(
        before: SeizureDraft, now: SeizureDraft, originalFindings: [FindingEntry],
        stored: [String: AuraJSON] = [:]
    ) -> [String: AuraJSON] {
        edit(before: before, now: now, originalFindings: originalFindings, stored: stored).patch
    }

    /// The patch, and whether it would change or remove a value a newer version recorded details
    /// about that this version does not read (Patch 10). Such an edit is not saved: the person is
    /// asked to update the app.
    public static func edit(
        before: SeizureDraft, now: SeizureDraft, originalFindings: [FindingEntry],
        stored: [String: AuraJSON] = [:]
    ) -> (patch: [String: AuraJSON], newer: Set<String>) {
        var patch: [String: AuraJSON] = [:]
        var newer: Set<String> = []
        let answers = Ilae.forSaving(now.ilae2025)
        if answers != Ilae.forSaving(before.ilae2025) {
            if let old = stored["ilae2025"], old.hasKeys(beyond: IlaeAnswers(json: old)?.json) {
                newer.insert("ilae2025")
            }
            patch["ilae2025"] = answers?.json.keepingUnknown(over: stored["ilae2025"]) ?? .null
        }
        if now.profile != before.profile {
            if let old = stored["profile"], old.hasKeys(beyond: ProfileSnapshot(json: old)?.json) {
                newer.insert("profile")
            }
            let same = stored["profile"]?.objectValue?["id"]?.stringValue == now.profile?.id
            patch["profile"] =
                now.profile.map { $0.json.keepingUnknown(over: same ? stored["profile"] : nil) }
                ?? .null
        }
        if now.items != before.items {
            let saved = stored["symptoms"]?.arrayValue ?? []
            let byId = Dictionary(
                saved.compactMap { json in json.objectValue?["id"]?.stringValue.map { ($0, json) }
                },
                uniquingKeysWith: { first, _ in first })
            let unreadable = saved.filter { SymptomEntry(json: $0) == nil }
            // A symptom with a newer version's details may move in the list, but not change
            // (code, phase, places, direction, gap) or go.
            let written = Dictionary(
                entries(now.items).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for old in saved {
                guard let read = SymptomEntry(json: old), old.hasKeys(beyond: read.json) else {
                    continue
                }
                guard let new = written[read.id], new.code == read.code, new.phase == read.phase,
                    new.places == read.places, new.direction == read.direction,
                    new.sincePrevious == read.sincePrevious
                else {
                    newer.insert("symptoms")
                    continue
                }
            }
            patch["symptoms"] = .array(
                entries(now.items).map { $0.json.keepingUnknown(over: byId[$0.id]) } + unreadable)
        }
        // A step linked to a symptom that is no longer there loses only the link.
        let spread = spreadForSaving(now)
        if spread != spreadForSaving(before) { patch["spread"] = spread.json }
        if now.triggers != before.triggers {
            let unreadable = (stored["triggerCodes"]?.arrayValue ?? []).filter {
                $0.stringValue == nil
            }
            patch["triggerCodes"] = .array(now.triggers.map(AuraJSON.string) + unreadable)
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
            let saved = stored["afterFindings"]?.arrayValue ?? []
            let byCode = Dictionary(
                saved.compactMap { json -> (String, AuraJSON)? in
                    guard let code = json.objectValue?["code"]?.stringValue,
                        code != FindingEntry.customCode
                    else { return nil }
                    return (code, json)
                }, uniquingKeysWith: { first, _ in first })
            let unreadable = saved.filter { FindingEntry(json: $0) == nil }
            // An own finding that stays (same words) is kept as stored, with its places and
            // anything a newer version added: its words are all this version edits.
            var savedOwn = saved.filter {
                FindingEntry(json: $0)?.code == FindingEntry.customCode
            }
            let own = custom.map { entry -> AuraJSON in
                guard
                    let at = savedOwn.firstIndex(where: {
                        FindingEntry(json: $0)?.customLabel == entry.customLabel
                    })
                else { return entry.json }
                return savedOwn.remove(at: at)
            }
            // A finding with a newer version's details may not go (kept ones stay as stored).
            let keptCodes = Set(kept.map(\.code))
            let keptOwn = Set(own.compactMap { FindingEntry(json: $0)?.customLabel })
            for old in saved {
                guard let read = FindingEntry(json: old), old.hasKeys(beyond: read.json) else {
                    continue
                }
                let stays =
                    read.code == FindingEntry.customCode
                    ? read.customLabel.map(keptOwn.contains) ?? false
                    : keptCodes.contains(read.code)
                if !stays { newer.insert("afterFindings") }
            }
            patch["afterFindings"] = .array(
                (kept + added).map { $0.json.keepingUnknown(over: byCode[$0.code]) } + own
                    + unreadable)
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
                let old = stored["phases"]?.objectValue?[key.rawValue]
                if now.mark(key) != before.mark(key), let old,
                    old.hasKeys(beyond: PhaseMark(json: old)?.json ?? .null)
                {
                    newer.insert("phases")
                }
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
            patch["phases"] = AuraJSON.object(phases).keepingUnknown(over: stored["phases"])
        }
        if now.status != before.status { patch["status"] = .string(now.status) }
        return (patch, newer)
    }

    /// Whether a seizure holds values a newer version recorded details about that this version
    /// does not read: the editor says so, and those values cannot be changed here (Patch 10).
    public static func hasNewerDetails(_ stored: [String: AuraJSON]) -> Bool {
        if let ilae = stored["ilae2025"], ilae.hasKeys(beyond: IlaeAnswers(json: ilae)?.json) {
            return true
        }
        if let profile = stored["profile"],
            profile.hasKeys(beyond: ProfileSnapshot(json: profile)?.json)
        {
            return true
        }
        for key in PhaseKey.allCases {
            if let mark = stored["phases"]?.objectValue?[key.rawValue],
                mark.hasKeys(beyond: PhaseMark(json: mark)?.json ?? .null)
            {
                return true
            }
        }
        let symptoms = stored["symptoms"]?.arrayValue ?? []
        if symptoms.contains(where: { old in
            SymptomEntry(json: old).map { old.hasKeys(beyond: $0.json) } ?? false
        }) {
            return true
        }
        let findings = stored["afterFindings"]?.arrayValue ?? []
        return findings.contains { old in
            FindingEntry(json: old).map { old.hasKeys(beyond: $0.json) } ?? false
        }
    }

    /// The path as saved: links only to symptoms still in the draft.
    public static func spreadForSaving(_ draft: SeizureDraft) -> SeizureSpread {
        let ids = Set(draft.items.map(\.id))
        var spread = draft.spread
        spread.steps = spread.steps.map { step in
            var step = step
            if let id = step.signId, !ids.contains(id) { step.signId = nil }
            return step
        }
        return spread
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
        return keepingGapsTrue(before: items, after: items.filter { $0.id != id } + [moved])
    }

    /// Moves a symptom one place up or down inside its phase.
    public static func shifted(_ items: [DraftItem], id: String, by step: Int) -> [DraftItem] {
        guard let item = items.first(where: { $0.id == id }) else { return items }
        let same = items.filter { $0.phase == item.phase }
        guard let at = same.firstIndex(where: { $0.id == id }), same.indices.contains(at + step)
        else { return items }
        let other = same[at + step]
        return keepingGapsTrue(
            before: items,
            after: items.map { $0.id == item.id ? other : $0.id == other.id ? item : $0 })
    }

    /// Removes a symptom; the one after it keeps its true time (docs/spec/editor.md#gaps).
    public static func removing(_ items: [DraftItem], id: String) -> [DraftItem] {
        keepingGapsTrue(before: items, after: items.filter { $0.id != id })
    }

    /// Every gap is the time from the symptom before it in seizure order (the first sign's from
    /// Start; warning signs have none). After a change of order, a symptom that now follows a
    /// different one gets the time that is still true (docs/spec/editor.md#gaps):
    /// - its new predecessor came before it: the gaps in between added up (exact only if all were
    ///   exact, unknown if any was unknown);
    /// - otherwise (two swapped): unknown. No gap is ever assumed.
    public static func keepingGapsTrue(before: [DraftItem], after: [DraftItem]) -> [DraftItem] {
        /// What a symptom's gap is measured from.
        enum From: Equatable {
            case start
            case symptom(String)
        }
        func chain(_ items: [DraftItem]) -> [String] {
            inSeizureOrder(items).filter { $0.phase != prodrome }.map(\.id)
        }
        func from(_ id: String, in chain: [String]) -> From? {
            guard let at = chain.firstIndex(of: id) else { return nil }
            return at > 0 ? .symptom(chain[at - 1]) : .start
        }
        let old = chain(before)
        let new = chain(after)
        let offsets = Dictionary(
            entries(before).map { ($0.id, $0.sincePrevious) },
            uniquingKeysWith: { first, _ in first })
        let existed = Set(before.map(\.id))
        return after.map { item in
            // Into or out of the warning signs: no gap carries over (warning signs have none).
            if existed.contains(item.id), old.contains(item.id) != new.contains(item.id) {
                var forgotten = item
                forgotten.saved = nil
                forgotten.gap = .unknown
                forgotten.customMs = nil
                return forgotten
            }
            guard let to = old.firstIndex(of: item.id), let was = from(item.id, in: old),
                let now = from(item.id, in: new), was != now
            else { return item }
            // Where the run of old gaps that now make up this one begins, if it does.
            let begin: Int?
            switch now {
            case .start: begin = 0
            case .symptom(let id): begin = old.firstIndex(of: id).flatMap { $0 < to ? $0 + 1 : nil }
            }
            let offset = begin.map { sum(old[$0...to].map { offsets[$0] ?? .unknown }) } ?? .unknown
            var changed = item
            changed.saved = offset.kind == SymptomOffset.unknownKind ? nil : offset
            (changed.gap, changed.customMs) = gap(of: offset, first: false)
            return changed
        }
    }

    /// Gaps one after another, added up: exact only if every one is, unknown if any is.
    static func sum(_ offsets: [SymptomOffset]) -> SymptomOffset {
        var ms: Int64 = 0
        var exact = true
        for offset in offsets {
            guard offset.kind != SymptomOffset.unknownKind, let part = offset.ms else {
                return .unknown
            }
            ms += part
            exact = exact && offset.kind == SymptomOffset.exactKind
        }
        return exact ? .exact(ms) : .approximate(ms)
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

    /// What a symptom asks about where it showed (docs/spec/editor.md#places). A code this
    /// version does not know asks for places, so nothing is lost.
    public static func placeQuestion(code: String, catalogue: Catalogue) -> PlaceQuestion {
        catalogue.symptoms.first { $0.code == code }?.asks ?? .place
    }

    public static func newItem(id: String, sign: SignItem) -> DraftItem {
        DraftItem(
            id: id, code: sign.code, phase: sign.phase, places: sign.places,
            direction: sign.direction)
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
            .map { newItem(id: newId(), sign: $0) }
        return (items + added, added.map(\.id))
    }

    /// The draft after the chosen profile changes (`to` nil: "Something different")
    /// (docs/spec/editor.md#profiles).
    public static func choosingProfile(
        _ draft: SeizureDraft, to profile: SeizureProfile?, profiles: [SeizureProfile],
        catalogue: Catalogue, newId: () -> String
    ) -> SeizureDraft {
        let from = draft.profile.flatMap { snapshot in profiles.first { $0.id == snapshot.id } }
        // An item the old profile added and nobody changed goes with it.
        let kept = draft.items.filter { item in
            let sign = from?.signs.first { $0.code == item.code && $0.phase == item.phase }
            return
                !(draft.profileItems.contains(item.id) && item.saved == nil
                && item.places == (sign?.places ?? []) && item.direction == sign?.direction)
        }
        let (items, added) = adding(
            profile?.signs ?? [], to: kept, catalogue: catalogue, newId: newId)
        var next = draft
        next.ilae2025 = Ilae.switchProfile(
            current: draft.ilae2025, from: from?.ilae, to: profile?.ilae)
        next.profile = profile.map { ProfileSnapshot(id: $0.id, name: $0.name) }
        next.items = items
        next.profileItems = added
        // The profile's usual path replaces the old profile's, or fills an empty one.
        if draft.spread.isEmpty || draft.spread == (from?.spread ?? .none) {
            next.spread = profile?.spread ?? .none
        }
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
