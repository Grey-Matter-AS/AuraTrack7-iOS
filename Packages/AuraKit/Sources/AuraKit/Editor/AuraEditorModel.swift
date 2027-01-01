// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation
    import Observation

    /// The seizure editor's state (F-300): the saved seizure, the draft as it was opened, the draft
    /// as it is now, and what the sheets need. Nothing is written until Save; Save writes only what
    /// changed (docs/spec/editor.md#patch).
    @MainActor @Observable
    final class AuraEditorModel {
        let store: RecordStore
        let catalogue: Catalogue
        let original: SeizureRecord
        let before: SeizureDraft
        var draft: SeizureDraft
        private(set) var profiles: [SeizureProfile] = []
        private(set) var sets: [SymptomSet] = []
        private(set) var ownSymptoms: [CustomCode] = []
        private(set) var ownFindings: [CustomCode] = []
        private(set) var history: [EditHistoryLine] = []
        /// Other seizures' profile and symptoms, for the "Usual" row.
        private var pastSymptoms: [(profileId: String?, symptoms: [SignItem])] = []
        /// The person's other seizures, for "Same as Last Time" (N8c.3).
        private var otherSeizures: [SeizureRecord] = []
        /// The body figure the person chose for the 3D map (N8c.5).
        private(set) var figure = Patient.figures[0]
        var problem: String?
        /// Unsaved changes kept from an earlier time the editor was open (N19b): offered once,
        /// Continue or Discard, before anything else is kept.
        private(set) var keptDraft: EditorDraft?
        private var keepTask: Task<Void, Never>?
        /// Closed by Save, Leave or Discard: nothing more is kept.
        private var closed = false

        init(store: RecordStore, catalogue: Catalogue, seizure: SeizureRecord) {
            self.store = store
            self.catalogue = catalogue
            original = seizure
            before = SeizureEditing.draft(from: seizure)
            draft = before
        }

        var isDirty: Bool { draft != before }

        /// Reads profiles, sets, own codes, the edit history and the other seizures.
        func load() async {
            if !isDirty, let kept = await store.editorDraft(seizureId: original.id),
                !kept.patch.isEmpty
            {
                keptDraft = kept
            }
            profiles = await store.profiles(patientId: original.patientId)
            sets = await store.symptomSets(patientId: original.patientId)
            ownSymptoms = await store.customCodes(kind: "symptom")
            ownFindings = await store.customCodes(kind: "finding")
            history = await store.editHistory(type: SeizureRecord.type, id: original.id)
            otherSeizures = await store.seizures(patientId: original.patientId)
                .filter { $0.id != original.id }
            figure =
                await store.patients().first { $0.id == original.patientId }?.shownFigure
                ?? Patient.figures[0]
            pastSymptoms =
                otherSeizures
                .map { s in
                    (s.profile?.id, s.symptoms.map { SignItem(code: $0.code, phase: $0.phase) })
                }
        }

        func usual(for phase: AuraPhase) -> [String] {
            SeizureEditing.usualSymptoms(
                seizures: pastSymptoms, profileId: draft.profile?.id, phase: phase.rawValue)
        }

        var visiblePhases: [SymptomPhase] {
            SeizureEditing.timelinePhases(ilae: draft.ilae2025, items: draft.items)
        }

        func items(in phase: String) -> [DraftItem] {
            SeizureEditing.inSeizureOrder(draft.items).filter { $0.phase == phase }
        }

        var firstSignId: String? { SeizureEditing.firstSign(draft.items)?.id }

        // MARK: Classification

        func choose(profile: SeizureProfile?) {
            draft = SeizureEditing.choosingProfile(
                draft, to: profile, profiles: profiles, catalogue: catalogue,
                newId: { UUID().uuidString.lowercased() })
        }

        /// "Keep these answers as a profile" (F-301): the answers and the symptoms now in the
        /// timeline become a new profile, chosen for this seizure.
        func keepAsProfile(name: String) async -> Bool {
            let signs = SeizureEditing.inSeizureOrder(draft.items).map {
                SignItem(code: $0.code, phase: $0.phase)
            }
            do {
                let made = try await store.addProfile(
                    patientId: original.patientId, name: name,
                    ilae: Ilae.forSaving(draft.ilae2025) ?? IlaeAnswers(), signs: signs)
                profiles = await store.profiles(patientId: original.patientId)
                draft.profile = ProfileSnapshot(id: made.id, name: made.name)
                return true
            } catch EditorStoreError.tooManyProfiles {
                problem = String(localized: "There are already 12 profiles. Remove one first.")
                return false
            } catch {
                problem = String(
                    localized: "This could not be saved. Nothing was changed. Try again.")
                return false
            }
        }

        // MARK: Timeline

        /// Adds a symptom; returns whether it asks where on the body.
        @discardableResult
        func add(code: String, phase: AuraPhase) -> DraftItem {
            let item = SeizureEditing.newItem(
                id: UUID().uuidString.lowercased(),
                sign: SignItem(code: code, phase: phase.rawValue))
            draft.items.append(item)
            return item
        }

        /// What the symptom asks about where it showed; a person's own symptom asks for places.
        func placeQuestion(_ code: String) -> PlaceQuestion {
            AuraCode.isCustom(code)
                ? .place : SeizureEditing.placeQuestion(code: code, catalogue: catalogue)
        }

        func asksForPlace(_ code: String) -> Bool { placeQuestion(code) != .nothing }

        func setPlaces(_ places: [BodyPlace], direction: String?, for id: String) {
            guard let index = draft.items.firstIndex(where: { $0.id == id }) else { return }
            draft.items[index].places = places
            draft.items[index].direction = direction
        }

        // MARK: Places and the spread path (N8c.3, N8c.4)

        private var chosenProfile: SeizureProfile? {
            draft.profile.flatMap { snapshot in profiles.first { $0.id == snapshot.id } }
        }

        /// Same as Last Time, this type's usual pattern, and saving it, for one symptom.
        func shortcuts(for item: DraftItem) -> AuraPlaceShortcuts {
            let profile = chosenProfile
            return AuraPlaceShortcuts(
                lastTime: BodyMap.lastTime(
                    code: item.code, in: otherSeizures, excluding: original.id),
                usual: BodyMap.usual(code: item.code, phase: item.phase, in: profile),
                typeName: profile?.name,
                saveUsual: profile == nil
                    ? nil
                    : { [weak self] places, direction in
                        await self?.saveUsual(
                            code: item.code, phase: item.phase, places: places,
                            direction: direction) ?? false
                    })
        }

        /// Saves places and direction as the chosen type's usual pattern for the symptom.
        func saveUsual(code: String, phase: String, places: [BodyPlace], direction: String?)
            async -> Bool
        {
            guard let profile = chosenProfile else { return false }
            let next = BodyMap.settingUsual(
                code: code, phase: phase, places: places, direction: direction, in: profile)
            return await saveProfile(next)
        }

        /// Saves the path as the chosen type's usual start and spread.
        func saveUsualSpread() async -> Bool {
            guard var profile = chosenProfile else { return false }
            profile.spread = SeizureEditing.spreadForSaving(draft)
            return await saveProfile(profile)
        }

        var chosenProfileName: String? { chosenProfile?.name }

        private func saveProfile(_ profile: SeizureProfile) async -> Bool {
            do {
                try await store.saveProfile(profile)
                profiles = await store.profiles(patientId: original.patientId)
                return true
            } catch {
                problem = String(
                    localized: "This could not be saved. Nothing was changed. Try again.")
                return false
            }
        }

        func shift(_ id: String, by step: Int) {
            draft.items = SeizureEditing.shifted(draft.items, id: id, by: step)
        }

        func move(_ id: String, to phase: AuraPhase) {
            draft.items = SeizureEditing.moved(draft.items, id: id, to: phase.rawValue)
        }

        func remove(_ id: String) {
            draft.items = SeizureEditing.removing(draft.items, id: id)
        }

        func setGap(_ id: String, gap: SymptomGap, customMs: Int64? = nil) {
            draft.items = SeizureEditing.settingGap(
                draft.items, id: id, gap: gap, customMs: customMs)
        }

        func fill(from set: SymptomSet) {
            draft.items =
                SeizureEditing.adding(
                    set.items, to: draft.items, catalogue: catalogue,
                    newId: { UUID().uuidString.lowercased() }
                ).items
        }

        func saveAsSet(name: String) async -> Bool {
            let items = SeizureEditing.inSeizureOrder(draft.items).map {
                SignItem(code: $0.code, phase: $0.phase)
            }
            do {
                try await store.addSymptomSet(
                    patientId: original.patientId, name: name, items: items)
                sets = await store.symptomSets(patientId: original.patientId)
                return true
            } catch {
                problem = String(
                    localized: "This could not be saved. Nothing was changed. Try again.")
                return false
            }
        }

        func addOwn(kind: String, label: String) async -> String? {
            guard let code = try? await store.addCustomCode(kind: kind, label: label) else {
                return nil
            }
            ownSymptoms = await store.customCodes(kind: "symptom")
            ownFindings = await store.customCodes(kind: "finding")
            return code.code
        }

        // MARK: Lengths (seconds; the marks move, docs/spec/editor.md#recovery)

        var auraSec: Int? {
            draft.auraEndMs.map { Int((Double($0 - draft.startMs) / 1000).rounded()) }
                .flatMap { $0 > 0 ? $0 : nil }
        }

        var seizureSec: Int? {
            draft.seizureEndMs.map { Int((Double($0 - draft.startMs) / 1000).rounded()) }
                .flatMap { $0 > 0 ? $0 : nil }
        }

        var recoverySec: Int? {
            SeizureEditing.recoverySeconds(
                seizureEndMs: draft.seizureEndMs, recoveryEndMs: draft.recoveryEndMs)
        }

        /// Moving Start moves every mark with it: the lengths stay as typed.
        func setStart(_ ms: Int64) {
            let delta = ms - draft.startMs
            guard delta != 0 else { return }
            draft.startMs = ms
            draft.auraEndMs = draft.auraEndMs.map { $0 + delta }
            draft.seizureEndMs = draft.seizureEndMs.map { $0 + delta }
            draft.recoveryEndMs = draft.recoveryEndMs.map { $0 + delta }
        }

        /// The seizure after the aura: from the end of the aura (or from Start with no aura) to
        /// the end of the seizure. The stored length stays the total from Start (ILAE: the aura
        /// is the start of the seizure).
        var afterAuraSec: Int? {
            draft.seizureEndMs.map {
                Int((Double($0 - (draft.auraEndMs ?? draft.startMs)) / 1000).rounded())
            }
            .flatMap { $0 > 0 ? $0 : nil }
        }

        /// The aura's length; the seizure after the aura keeps its length (the end moves). A
        /// seizure that ended with its aura (an aura alone) still ends with it; removing that
        /// aura leaves the end where it is (the whole seizure, now without an aura).
        func setAura(_ sec: Int) {
            let endedWithAura = draft.auraEndMs != nil && draft.seizureEndMs == draft.auraEndMs
            let after = afterAuraSec
            draft.auraEndMs = sec > 0 ? draft.startMs + Int64(sec) * 1000 : nil
            if endedWithAura {
                if let auraEnd = draft.auraEndMs { moveSeizureEnd(to: auraEnd) }
            } else if let after {
                setAfterAura(after)
            }
        }

        /// The length after the aura. 0 with an aura: the seizure ended with the aura (an aura
        /// alone is a seizure, as in Log Past Seizure), but only if the seizure had an end when
        /// the editor opened: an end that was not known (stopped by the timer) stays not known.
        func setAfterAura(_ sec: Int) {
            let from = draft.auraEndMs ?? draft.startMs
            if sec > 0 {
                moveSeizureEnd(to: from + Int64(sec) * 1000)
            } else if before.seizureEndMs != nil, let auraEnd = draft.auraEndMs {
                moveSeizureEnd(to: auraEnd)
            } else {
                draft.seizureEndMs = nil
            }
        }

        /// A new seizure end; the recovery keeps its length.
        private func moveSeizureEnd(to end: Int64) {
            let recovery = recoverySec
            draft.seizureEndMs = end
            if let recovery { draft.recoveryEndMs = end + Int64(recovery) * 1000 }
        }

        func setRecovery(_ sec: Int) {
            draft.recoveryEndMs = SeizureEditing.recoveryEnd(
                seizureEndMs: draft.seizureEndMs, recoveryEndMs: draft.recoveryEndMs,
                settingSec: sec)
        }

        /// A reason the times cannot be saved, or nil.
        var timeProblem: String? {
            if let aura = auraSec, let seizure = seizureSec, aura > seizure {
                return String(
                    localized: "The aura is part of the seizure length, so it cannot be longer.")
            }
            if draft.startMs > Int64(Date().timeIntervalSince1970 * 1000) {
                return String(localized: "A seizure cannot start in the future.")
            }
            return nil
        }

        // MARK: Unsaved changes kept on this device (N19b, your decision 2027-01-01)

        /// Continue: the kept changes over the seizure as it is saved now. Nothing is saved until
        /// Save. If the seizure changed on another device since, the editor says so.
        func continueKept() {
            guard let kept = keptDraft else { return }
            keptDraft = nil
            var fields = original.stored
            for (name, value) in kept.patch { fields[name] = value }
            guard let record = SeizureRecord(id: original.id, fields: fields) else { return }
            draft = SeizureEditing.draft(from: record)
            let changedSince = kept.patch.keys.contains {
                (original.stored[$0] ?? .null) != (kept.base[$0] ?? .null)
            }
            if changedSince {
                problem = String(
                    localized:
                        "This seizure was changed on another device after these changes were made. Check them before saving."
                )
            }
        }

        /// Discard: the kept changes go; the saved seizure is as it was.
        func discardKept() async {
            keptDraft = nil
            await forgetKept()
        }

        /// Keeps the changes a moment after the last one.
        func keepSoon() {
            keepTask?.cancel()
            keepTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                await self?.keepNow()
            }
        }

        /// Keeps the changes now (the app is going to the background). With none, nothing is kept.
        func keepNow() async {
            guard keptDraft == nil, !closed else { return }
            let patch = changes
            guard !patch.isEmpty else {
                await forgetKept()
                return
            }
            let base = patch.keys.reduce(into: [String: AuraJSON]()) {
                $0[$1] = original.stored[$1] ?? .null
            }
            try? await store.keepEditorDraft(
                EditorDraft(
                    seizureId: original.id, savedAtMs: Int64(Date().timeIntervalSince1970 * 1000),
                    patch: patch, base: base))
        }

        /// The editor closes by Save, Leave or Discard: the kept changes go for good.
        func close() async {
            closed = true
            await forgetKept()
        }

        private func forgetKept() async {
            keepTask?.cancel()
            try? await store.removeEditorDraft(seizureId: original.id)
        }

        // MARK: Saving

        /// Save: the changed fields, and the seizure is complete.
        func save() async -> Bool {
            var now = draft
            now.status = "complete"
            let result = edit(now)
            return await write(result.patch, newer: result.newer)
        }

        /// The fields "Save timing only" writes.
        static let timingFields: Set<String> = [
            "phases", "prodromeSecondsBefore", "recoveryOngoing",
        ]

        private var changes: [String: AuraJSON] { edit(draft).patch }

        private func edit(_ now: SeizureDraft) -> (patch: [String: AuraJSON], newer: Set<String>) {
            SeizureEditing.edit(
                before: before, now: now, originalFindings: original.afterFindings,
                stored: original.stored)
        }

        /// Parts of this seizure were recorded by a newer version with details this one does not
        /// read: they are shown but cannot be changed here (docs/spec/editor.md#patch).
        var hasNewerDetails: Bool { SeizureEditing.hasNewerDetails(original.stored) }

        /// Changes "Save timing only" would not save (symptoms, classification, notes…).
        var hasChangesBeyondTiming: Bool {
            !Set(changes.keys).subtracting(Self.timingFields).isEmpty
        }

        /// Save timing only: the times are saved, the details wait (status stays as it was).
        func saveTimingOnly() async -> Bool {
            let result = edit(draft)
            return await write(
                result.patch.filter { Self.timingFields.contains($0.key) }, newer: result.newer)
        }

        /// Discard: the seizure is kept and marked cancelled; Home asks later whether to delete it.
        func discard() async -> Bool {
            await write(["cancelled": .bool(true)])
        }

        private func write(_ patch: [String: AuraJSON], newer: Set<String> = []) async -> Bool {
            if !newer.isDisjoint(with: patch.keys) {
                problem = String(
                    localized:
                        "This was recorded by a newer version of the app. Update the app to edit it. Nothing was saved."
                )
                return false
            }
            if let timeProblem, patch["phases"] != nil {
                problem = timeProblem
                return false
            }
            do {
                try await store.saveSeizure(
                    id: original.id, patch: patch, expecting: original.stored)
                return true
            } catch EditorStoreError.changedMeanwhile {
                problem = String(
                    localized:
                        "This seizure was changed on another device while it was open. Nothing was saved. Close it and open it again."
                )
                return false
            } catch {
                problem = String(
                    localized: "This could not be saved. Nothing was changed. Try again.")
                return false
            }
        }
    }
#endif
