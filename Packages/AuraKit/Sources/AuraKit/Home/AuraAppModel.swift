// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import AuraSync
    import Foundation
    import Observation

    /// What the screens read: the store, the running recording, the recent seizures and what the
    /// alert relies on. If the store cannot be opened, nothing is written and Home says so.
    @MainActor @Observable
    public final class AuraAppModel {
        public private(set) var controller: RecordingController?
        /// Records of a type this version does not know: kept, never shown, counted.
        public private(set) var unknownRecords = 0
        /// Saved items that did not open or were damaged, set apart and kept (C3).
        public private(set) var damagedItems = 0
        /// The Care Circle's alert settings could not be kept for the notification service, so
        /// alerts from the Care Circle may not show; Home says so (2027-01-01).
        public internal(set) var alertKitNotSaved = false
        /// Entries from the Watch this iPhone could not save yet: the Watch has already let go
        /// of them, so they are kept here and tried again (N19b data-loss review). In memory
        /// only: medical data is never put in a plain file.
        public internal(set) var watchItemsNotSaved: [AuraPendingWatchItem] = []
        public private(set) var permissions = AlertPermissions()
        public private(set) var storeProblem: String?
        public internal(set) var patientId = ""
        /// The wizard's care answers waiting for Home's Finish Setting Up Care; kept on the device
        /// and observed, so Home shows the row as soon as the wizard closes (2027-01-02).
        var pendingCare: AuraDevicePreferences.PendingCare? {
            didSet {
                if usesDevicePreferences, oldValue != pendingCare {
                    AuraDevicePreferences.pendingCare = pendingCare
                }
            }
        }
        /// Everyone whose seizures are recorded here, in the order they were added (F-601).
        public internal(set) var patients: [Patient] = []
        /// The settings that count for this person on this device (docs/spec/rules.md#settings).
        public internal(set) var settings = Settings.Resolved()
        /// The plan the recording reads; kept in step with `settings`.
        @ObservationIgnored let planBox = AuraPlanBox()
        /// Previews and tests: the reserved first person's id (on a device it is kept in
        /// `AuraDevicePreferences`).
        /// A preview's setting up (its first person, load, fake records): tests wait for it to end
        /// instead of guessing, so nothing it writes lands after the test's own changes.
        @ObservationIgnored var previewSetUp: Task<Void, Never>?
        /// The first load has finished (a preview: its set-up too). Until then nothing is known
        /// to be missing, so a window keeps its place (the Medications tab after a restart).
        public private(set) var isReady = false
        @ObservationIgnored let memoryReservedPersonId = UUID().uuidString.lowercased()
        /// The person's wellbeing check-ins, newest first (N12).
        public internal(set) var wellbeingEntries: [WellbeingEntry] = []
        /// The person's EEG sessions, newest first, and their diary entries, oldest first (N12).
        public internal(set) var eegSessions: [EegSession] = []
        public internal(set) var eegActivities: [EegActivity] = []
        /// The person's questions for the doctor (D-26, N14): open first.
        public internal(set) var doctorQuestions: [DoctorQuestion] = []
        /// The person's trips (N12.15), and how many of their trip records cannot be read.
        public internal(set) var trips: [Trip] = []
        public internal(set) var unreadableTrips = 0
        /// Seizures of the person, for the wellbeing overview (all, not only the recent ones).
        public internal(set) var seizureStartsMs: [Int64] = []
        /// The Care Circle (N16): nil until the store is open.
        public internal(set) var careCircle: AuraCareCircleModel?

        @ObservationIgnored private var store: RecordStore?
        /// This device's seizure videos (N13); nil only if the folder could not be made.
        @ObservationIgnored var videoFiles: VideoFiles?
        @ObservationIgnored var lockedStart: LockedStartVault?
        @ObservationIgnored private let scheduler: any AlertScheduler
        @ObservationIgnored private let nowMs: @Sendable () -> Int64

        public var isRecording: Bool { controller?.isRecording ?? false }

        /// A backup file opened from Files, Mail or AirDrop, for the restore screen (N15).
        public var openedBackup: AuraOpenedFile?

        /// The app's own model, for Siri and the background backup (never a preview's).
        public internal(set) static weak var current: AuraAppModel?

        /// Locked-start drop box events merged on the last load, for a notice on Home.
        public private(set) var lockedStartMerged = 0
        /// Entries kept apart (they did not open): reported, never dropped.
        public private(set) var lockedStartKeptApart = 0
        /// Whether Start from the Lock Screen is set up, for Set-up.
        public private(set) var lockedStartReady = false

        init(
            store: RecordStore?, scheduler: any AlertScheduler, problem: String? = nil,
            lockedStart: LockedStartVault? = nil,
            now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
        ) {
            self.lockedStart = lockedStart
            self.store = store
            self.scheduler = scheduler
            self.storeProblem = problem
            self.nowMs = now
            if let store {
                let box = planBox
                let made = RecordingController(
                    store: store, scheduler: scheduler, settings: { box.value }, now: now)
                controller = made
                AuraRecordingBridge.controller = made
                made.lockScreenText = { [weak self] in self?.lockScreenText }
                made.onLifecycle = { [weak self] event in self?.recordingLifecycle(event) }
            }
        }

        /// The real store: the device key in the Keychain, one sealed file per record in the app's
        /// own folder.
        public static func live() -> AuraAppModel {
            do {
                let folder = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
                    create: true
                ).appendingPathComponent("AuraTrack7/Store", isDirectory: true)
                let store = try RecordStore.open(
                    storage: try FileRecordStorage(folder: folder), keyProvider: KeychainDeviceKey()
                )
                let vault = AuraLockedStart.sharedFolder().map {
                    LockedStartVault(
                        sharedFolder: $0,
                        privateFolder: folder.deletingLastPathComponent(),
                        keyProvider: KeychainDeviceKey())
                }
                let model = AuraAppModel(
                    store: store, scheduler: AuraAlertScheduler(), lockedStart: vault)
                model.videoFiles = AuraVideoStore.liveFolder().flatMap {
                    try? VideoFiles(folder: $0)
                }
                AuraAppModel.current = model
                return model
            } catch {
                var text =
                    "Your records could not be opened. Nothing was changed. Close the app and open it again."
                #if DEBUG
                    // The cause, for the developer only: an error code holds no record content.
                    text += " (\(error))"
                #endif
                return AuraAppModel(store: nil, scheduler: SystemAlertScheduler(), problem: text)
            }
        }

        /// Opens what is saved: finds or makes the patient, rebuilds a recording that was lost,
        /// lists the recent seizures and reads the permissions.
        public func load() async {
            // Every window asks on appearing and on coming back: one load at a time, and a
            // window that asks meanwhile waits for it (N19 S4).
            if let loading {
                await loading.value
                return
            }
            let task = Task { await loadOnce() }
            loading = task
            await task.value
            loading = nil
        }

        @ObservationIgnored private var loading: Task<Void, Never>?

        private func loadOnce() async {
            guard let store else { return }
            // The Care Circle first: inside one, no first person is reserved.
            await openCareCircle(store)
            await loadPeopleAndSettings(store)
            if usesDevicePreferences { AuraPhoneWatchLink.shared.attach(self) }
            if usesDevicePreferences { pendingCare = AuraDevicePreferences.pendingCare }
            await mergeLockedStart()
            await controller?.recover()
            if controller?.isRecording != true { await AuraLiveActivity.end() }
            if controller?.isRecording != true { AuraLockedStart.clearMarker() }
            await refresh()
            await retryWatchItems()
            if previewSetUp == nil { isReady = true }
            // The Lock Screen's copy: the number to call follows a trip that began meanwhile.
            publishLockedStart()
            // The Care Circle's devices on this network, for a minute (N16, sync.md rule 23).
            if usesDevicePreferences { await careCircle?.search(for: 60) }
            // The wizard once, on first launch; never over a recording.
            if usesDevicePreferences, !AuraDevicePreferences.setUpDone, !isRecording,
                setUpWindows.isEmpty, !windowRequests.contains(.setUp(.first))
            {
                requestWindow(.setUp(.first))
            }
        }

        /// Opens the Care Circle once (N16); a sync or an update reloads everything.
        private func openCareCircle(_ store: RecordStore) async {
            guard careCircle == nil else { return }
            let made =
                usesDevicePreferences
                ? await AuraCareCircleModel.live(store: store, keyProvider: KeychainDeviceKey())
                : await AuraCareCircleModel.memory(store: store)
            made.onChange = { [weak self] in await self?.careCircleChanged() }
            // Videos go home beside the session (D-32, sharing.md rule 21).
            if let files = videoFiles, let videos = try? FileVideoStore(files: files) {
                await made.careCircle?.useVideos(videos)
            }
            careCircle = made
            await careCircleChanged()
        }

        /// Records came from another device (or the Care Circle changed): everything is read again.
        func careCircleChanged() async {
            guard let store else { return }
            await loadPeopleAndSettings(store)
            await refresh()
            await publishAlertKit()
        }

        /// Takes in what was started from outside the app while the phone was locked, and keeps
        /// the shared config (public key, patient id, alert time) current. A failure here never
        /// stops the app: the entries stay where they are and the next load tries again.
        public func mergeLockedStart() async {
            guard let store, let lockedStart else { return }
            let plan = controller?.plan ?? EmergencyPlan()
            do {
                try lockedStart.publish(
                    enabled: true, patientId: patientId, alertMinutes: plan.alertMinutes,
                    recordedBy: recordedBy, lockScreenText: lockScreenText)
                let report = try await lockedStart.merge(into: store)
                lockedStartMerged = report.recordings
                lockedStartKeptApart += report.quarantined
                lockedStartReady = AuraLockedStart.isSetUp
            } catch {
                lockedStartReady = false
            }
        }

        public func refresh() async {
            guard let store else { return }
            // Doses never logged become missed (or assumed) before anything is shown (F-507, F-508).
            _ = try? await store.fillInMissedDoses(
                nowMs: nowMs(), assume: assumeDosesTaken,
                assumeSince: assumeSince, zone: .current)
            let counts = await store.counts()
            unknownRecords = counts.unknownTypes
            damagedItems = counts.unreadable
            permissions = await scheduler.permissions()
            await sweepDeletedVideos()
            await refreshDetails()
        }

        /// Now, on the model's clock (moved in previews).
        var currentMs: Int64 { nowMs() }

        public func start() {
            // A device of a Care Circle that holds no one records for no one (rule 20).
            guard !patientId.isEmpty else { return }
            controller?.start(patientId: patientId, recordedBy: recordedBy)
            if let session = controller?.session {
                let startedAt = Date(timeIntervalSince1970: Double(session.startMs) / 1000)
                let card = lockScreenCard
                Task { await AuraLiveActivity.start(startedAt: startedAt, card: card) }
            }
            publishWatchContext()
        }

        /// Sound alarms (AlarmKit): off until the person turns them on. Turning them on asks for
        /// the system's permission; without it the notifications still fire.
        public var alarmsOn = AuraAlertPreferences.alarmsOn

        public func setAlarms(_ on: Bool) async {
            alarmsOn = on
            AuraAlertPreferences.alarmsOn = on
            #if canImport(AlarmKit)
                if on { await AlarmKitAlertScheduler().requestPermission() }
            #endif
            permissions = await scheduler.permissions()
        }

        public func requestNotifications() async {
            await scheduler.requestPermission()
            permissions = await scheduler.permissions()
        }

        /// Log past seizure: saves a seizure typed in afterwards. Every time is marked as entered later.
        public func saveManual(
            startMs: Int64, prodromeSec: Int, auraSec: Int, seizureSec: Int, recoverySec: Int
        ) async -> String? {
            guard let store else { return nil }
            let phases = SeizurePhases(
                startMs: startMs, auraEndMs: auraSec > 0 ? startMs + Int64(auraSec) * 1000 : nil,
                seizureEndMs: startMs + Int64(seizureSec) * 1000,
                recoveryEndMs: recoverySec > 0
                    ? startMs + Int64(seizureSec + recoverySec) * 1000 : nil)
            let fields = SeizureRecordMapper.manualFields(
                patientId: patientId, timeZone: TimeZone.current.identifier, startMs: startMs,
                phases: phases, prodromeSecondsBefore: prodromeSec)
            do {
                let made = try await store.create(
                    type: SeizureRecordMapper.recordType, values: fields)
                await refresh()
                return made.id
            } catch {
                return nil
            }
        }

        // MARK: Editor (N8)

        /// The code catalogue shipped with the app; `nil` only if the bundle is broken.
        @ObservationIgnored public private(set) lazy var catalogue: Catalogue? =
            try? Catalogue.bundled()

        /// Seizures saved but not yet looked at (status `recorded`), newest first: Home asks for
        /// their details. Cancelled ones are left to their own question.
        public private(set) var needDetails: [SeizureRecord] = []
        /// Between-seizures entries, newest first (shown on Home until the History chart, N10).
        public private(set) var betweenEntries: [InterictalEvent] = []
        public private(set) var ownSymptoms: [CustomCode] = []
        public private(set) var ownFindings: [CustomCode] = []
        /// Goes up after every refresh, so a screen showing one record reloads it after an edit
        /// even when the lists on Home did not change.
        public private(set) var revision = 0

        /// The editor for one seizure, or `nil` if it cannot be opened.
        func editor(for id: String) async -> AuraEditorModel? {
            guard let store, let catalogue, let seizure = await store.seizure(id: id) else {
                return nil
            }
            return AuraEditorModel(store: store, catalogue: catalogue, seizure: seizure)
        }

        func seizure(id: String) async -> SeizureRecord? { await store?.seizure(id: id) }

        /// The store itself, for the unit tests.
        var recordStore: RecordStore? { store }

        func history(id: String) async -> [EditHistoryLine] {
            await store?.editHistory(type: SeizureRecord.type, id: id) ?? []
        }

        func refreshDetails() async {
            guard let store else { return }
            await refreshPeople(store)
            let all = await store.seizures(patientId: patientId)
            needDetails = all.filter { $0.status == "recorded" && !$0.cancelled }
                .sorted { $0.start.atMs > $1.start.atMs }
            seizures = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            historyEntries = History.newestFirst(all.map(History.Entry.init))
            recordedTwice = History.recordedTwice(historyEntries)
            seizuresNotShown = max(
                0,
                await store.records(ofType: SeizureRecord.type).count
                    - (await store.seizures()).count)
            profileList = await store.profiles(patientId: patientId)
            writeWidget()
            betweenEntries = await store.interictalEvents(patientId: patientId)
            ownSymptoms = await store.customCodes(kind: "symptom")
            ownFindings = await store.customCodes(kind: "finding")
            medications = await store.medications(patientId: patientId)
            medicationChanges = await store.medicationChanges(patientId: patientId)
            doseLogs = await store.doseLogs(patientId: patientId)
            supplyEntries = await store.supplyEntries(patientId: patientId)
            editedDoses = await store.editedDoseLogIds()
            medicinesNotShown = await store.medicineRecordsNotShown()
            doctorQuestions = await store.doctorQuestions(patientId: patientId)
            trips = await store.trips(patientId: patientId)
            unreadableTrips = await store.unreadableTrips(patientId: patientId)
            await rescheduleReminders()
            await rescheduleSupplyReminder()
            await rescheduleTripReminders()
            publishWatchContext()
            revision += 1
        }

        /// A between-seizures entry (F-313). Refused in the future.
        func saveBetween(
            occurredAtMs: Int64, symptomCode: String, places: [BodyPlace], direction: String?,
            notes: String
        ) async -> Bool {
            guard let store else { return false }
            let event = InterictalEvent(
                id: UUID().uuidString.lowercased(), patientId: patientId,
                occurredAtMs: occurredAtMs, timeZone: TimeZone.current.identifier,
                symptomCode: symptomCode, places: places, direction: direction, notes: notes,
                recordedBy: recordedBy.rawValue)
            do {
                try await store.addInterictalEvent(event, nowMs: nowMs())
                await refreshDetails()
                return true
            } catch {
                return false
            }
        }

        func addOwnSymptom(_ label: String) async -> String? {
            guard let store,
                let code = try? await store.addCustomCode(kind: "symptom", label: label)
            else { return nil }
            ownSymptoms = await store.customCodes(kind: "symptom")
            return code.code
        }

        /// A seizure with symptoms, findings and two profiles, all fake, for the editor's audit
        /// screens. Returns its id.
        func seedEditorPreview() async -> String? {
            guard let store, catalogue != nil else { return nil }
            let start = nowMs() - 3_600_000
            _ = try? await store.addProfile(
                patientId: patientId, name: "Usual Seizure",
                ilae: IlaeAnswers(seizureClass: "focal", recall: "no"),
                signs: [SignItem(code: "symptom.eyes.staring_blankly", phase: "seizure")])
            _ = try? await store.addProfile(
                patientId: patientId, name: "Big One",
                ilae: IlaeAnswers(seizureClass: "generalized", generalized: "tonic_clonic"),
                signs: [])
            var fields = SeizureRecordMapper.manualFields(
                patientId: patientId, timeZone: "UTC", startMs: start,
                phases: SeizurePhases(
                    startMs: start, auraEndMs: start + 20_000, seizureEndMs: start + 95_000,
                    recoveryEndMs: start + 400_000),
                prodromeSecondsBefore: 600)
            let items = [
                DraftItem(
                    id: "p1", code: "symptom.awareness.confused_dream_like", phase: "prodrome"),
                DraftItem(id: "a1", code: "symptom.hearing_and_smell.strange_smell", phase: "aura"),
                DraftItem(
                    id: "s1", code: "symptom.eyes.staring_blankly", phase: "seizure", gap: .s10),
                DraftItem(
                    id: "s2", code: "symptom.big_shaking_jerking.rhythmic_shaking",
                    phase: "seizure",
                    places: [
                        BodyPlace(part: "body.forearm", side: BodyPlace.left),
                        BodyPlace(part: "body.wrist", side: BodyPlace.left),
                    ], gap: .same),
                DraftItem(
                    id: "r1", code: "symptom.awareness.total_blackout", phase: "recovery", gap: .m1),
            ]
            fields["symptoms"] = .array(SeizureEditing.entries(items).map(\.json))
            fields["afterFindings"] = .array([FindingEntry(code: "after.drowsy").json])
            fields["notes"] = .string("Fake note for the audit.")
            let made = try? await store.create(type: SeizureRecord.type, values: fields)
            await refresh()
            return made?.id
        }

        // MARK: History (N10)

        /// Every readable seizure of the patient, by id.
        public private(set) var seizures: [String: SeizureRecord] = [:]
        /// The same seizures as History sees them, newest first.
        public private(set) var historyEntries: [History.Entry] = []
        /// Recorded Twice (D-35): this person's records whose times overlap, with the others.
        public private(set) var recordedTwice: [String: [String]] = [:]
        /// Seizure records this version cannot read (a newer shape, D-18): kept, counted, not shown.
        public private(set) var seizuresNotShown = 0
        public private(set) var profileList: [SeizureProfile] = []

        /// The tab and History view a preview's window opens on (the audit's screens). A window's
        /// own place is in its `AuraWindowState` (N19 S4).
        @ObservationIgnored var previewTab: AuraMainView.TabId = .home
        @ObservationIgnored var previewHistoryView: AuraHistoryView.Mode = .list

        /// What the shared model asks of one window (the first-launch wizard, a notification's
        /// tab): the first window that sees a request takes it, so it happens once, not in every
        /// window.
        var windowRequests: [AuraWindowRequest] = []
        /// The windows whose set-up wizard is open now.
        var setUpWindows: Set<UUID> = []

        func requestWindow(_ request: AuraWindowRequest) {
            windowRequests.append(request)
        }

        /// Off for previews and tests, so they never touch the person's widget.
        @ObservationIgnored var widgetsEnabled = true

        func writeWidget() {
            guard widgetsEnabled else { return }
            AuraWidgetSnapshot.write(historyEntries.first { !$0.cancelled }, shown: showInWidgets)
        }

        /// The emergency plan from the settings (the recording reads the same values).
        var plan: EmergencyPlan { settings.plan }

        // MARK: Medications (N11)

        public private(set) var medications: [Medication] = []
        public private(set) var medicationChanges: [MedicationChange] = []
        public private(set) var doseLogs: [DoseLog] = []
        /// The supply's entries (N11b): boxes added and counts.
        public private(set) var supplyEntries: [MedicationSupply] = []
        /// A recording timed on the Apple Watch, while it runs (N9 part 1).
        var watchSession: RecordingSession?
        /// An Apple Watch with AuraTrack7 is paired with this iPhone (listed under it on the Care
        /// Circle page; it belongs to this iPhone's person, D-35).
        public internal(set) var hasPairedWatch = false
        /// Dose logs changed after they were written (Dose History's "Edited").
        public private(set) var editedDoses: Set<String> = []
        /// Medicine, change and dose records this version cannot read: kept, counted.
        public private(set) var medicinesNotShown = 0

        /// Off for previews and tests, so they never schedule on the person's phone.
        @ObservationIgnored var remindersEnabled = true
        /// Off for previews and tests: they never copy or change this device's own preferences
        /// (the person recorded for, the one-time copy of the old preferences).
        @ObservationIgnored var usesDevicePreferences = true
        /// Where the running recording happened, only when the Care Circle shares the place in
        /// alerts (N17); never stored here, only sealed in the alert.
        @ObservationIgnored var alertPlace: AlertContent.Place?

        /// The Medications tab shows once there is a medicine, stopped ones included (F-409);
        /// until then More has a way in.
        var medicationsInUse: Bool { !medications.isEmpty }

        /// The kinds that occur (profiles first, then ILAE types), for the filter and the colours.
        var kinds: [History.Kind] {
            History.kinds(
                of: seizures.values.map { (History.kindKey($0), $0.profile?.name) },
                profiles: profileList.map { ($0.id, $0.name) },
                typeName: AuraIlaeText.typeName)
        }

        /// What a seizure is called: its profile as saved, else its ILAE 2025 type, else "Type Not
        /// Set" (D-17).
        func name(of id: String) -> String {
            guard let seizure = seizures[id] else { return String(localized: "Type Not Set") }
            if let profile = seizure.profile { return profile.name }
            if let type = seizure.ilae2025.flatMap(Ilae.type) { return AuraIlaeText.typeName(type) }
            return String(localized: "Type Not Set")
        }

        /// Deletes a seizure: a tombstone, so the deletion also reaches the other devices and the
        /// backup. Its edit history stays in the change log; its video on this device goes (N13).
        func deleteSeizure(_ id: String) async -> Bool {
            guard let store else { return false }
            do {
                try await store.deleteSeizure(id, videos: videoFiles)
            } catch {
                return false
            }
            await refresh()
            return true
        }

        // MARK: Profiles and saved sets screens

        func profiles() async -> [SeizureProfile] {
            await store?.profiles(patientId: patientId) ?? []
        }

        /// Saves a profile; the reason it could not be saved, or `nil` when it was.
        func saveProfile(_ profile: SeizureProfile) async -> String? {
            await saving { try await $0.saveProfile(profile) }
        }

        private func saving(_ work: (RecordStore) async throws -> Void) async -> String? {
            guard let store else {
                return String(localized: "This could not be saved. Nothing was changed. Try again.")
            }
            do {
                try await work(store)
                return nil
            } catch EditorStoreError.newerDetails {
                return String(
                    localized:
                        "This was recorded by a newer version of the app. Update the app to edit it. Nothing was saved."
                )
            } catch {
                return String(localized: "This could not be saved. Nothing was changed. Try again.")
            }
        }

        func deleteProfile(_ id: String) async -> Bool {
            (try? await store?.delete(type: SeizureProfile.type, id: id)) != nil
        }

        func reorderProfiles(_ ids: [String]) async -> Bool {
            (try? await store?.reorderProfiles(ids)) != nil
        }

        func symptomSets() async -> [SymptomSet] {
            await store?.symptomSets(patientId: patientId) ?? []
        }

        func saveSymptomSet(_ set: SymptomSet) async -> String? {
            await saving { try await $0.saveSymptomSet(set) }
        }

        func deleteSymptomSet(_ id: String) async -> Bool {
            (try? await store?.delete(type: SymptomSet.type, id: id)) != nil
        }

        /// A model with an in-memory store, for previews and the audit. `startedSecondsAgo` begins a
        /// recording that long ago on a clock that can be moved.
        public static func preview(
            seeded: Bool = true, recordingStartedSecondsAgo: Int? = nil,
            tab: AuraMainView.TabId = .home, historyView: AuraHistoryView.Mode = .list,
            busy: Bool = false, medicines: Bool = false, firstLaunch: Bool = false,
            at start: Date? = nil
        ) -> AuraAppModel {
            let clock = PreviewClock(startingAt: start)
            let now: @Sendable () -> Int64 = { clock.now() }
            guard
                let store = try? RecordStore.open(
                    storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey(), now: now)
            else { return AuraAppModel(store: nil, scheduler: NoAlertScheduler()) }
            let model = AuraAppModel(store: store, scheduler: NoAlertScheduler(), now: now)
            model.videoFiles = try? VideoFiles(folder: AuraVideoStore.previewFolder())
            model.previewTab = tab
            model.previewHistoryView = historyView
            // Previews never touch the person's widget or reminders.
            model.widgetsEnabled = false
            model.remindersEnabled = false
            model.usesDevicePreferences = false
            model.previewSetUp = Task { @MainActor in
                // A preview shows a device in use, with its first person; `firstLaunch` shows one
                // just installed, with none (the first person is only reserved).
                if !firstLaunch { _ = try? await store.addPatient(Patient(name: "")) }
                await model.load()
                if seeded {
                    for (start, length) in previewSeizures(now: clock.now(), busy: busy) {
                        let phases = SeizurePhases(
                            startMs: start, seizureEndMs: start + Int64(length) * 1000)
                        _ = try? await store.create(
                            type: SeizureRecordMapper.recordType,
                            values: SeizureRecordMapper.manualFields(
                                patientId: model.patientId, timeZone: "UTC", startMs: start,
                                phases: phases))
                    }
                    await model.refresh()
                }
                if medicines { await model.seedMedicinePreview() }
                #if DEBUG && os(iOS)
                    // The UI tests' Recording Mode (AuraDebugHooks): the preview store only.
                    if let mode = AuraDebugHooks.recordingMode() {
                        _ = await model.setSetting("recordingMode", .string(mode))
                    }
                #endif
                if let ago = recordingStartedSecondsAgo {
                    model.start()
                    clock.shift(seconds: ago)
                    model.controller?.refresh()
                }
                #if DEBUG && os(iOS)
                    // The UI tests' clock offset (AuraDebugHooks): the preview's clock only.
                    let offset = AuraDebugHooks.clockOffsetSeconds()
                    if offset > 0 {
                        clock.shift(seconds: offset)
                        model.controller?.refresh()
                    }
                #endif
                model.isReady = true
            }
            return model
        }

        /// Fake seizures for previews: three on separate days, or with `busy` 2, 5 and 20 on three
        /// separate days (to see the charts scale), every fourth of them long.
        private static func previewSeizures(now: Int64, busy: Bool) -> [(Int64, Int)] {
            guard busy else {
                return [(1, 95), (3, 310), (9, 60)].map {
                    (now - Int64($0.0) * 86_400_000, $0.1)
                }
            }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date(timeIntervalSince1970: Double(now) / 1000))
            var seizures: [(Int64, Int)] = []
            for (daysAgo, count) in [(1, 2), (3, 5), (5, 20)] {
                guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) else {
                    continue
                }
                // From 07:00, one every 40 minutes: all on the same local day.
                for index in 0..<count {
                    let start = day.addingTimeInterval(7 * 3600 + Double(index) * 2400)
                    let length = index % 4 == 3 ? 330 : 60 + index * 7
                    seizures.append((Int64(start.timeIntervalSince1970 * 1000), length))
                }
            }
            return seizures
        }
    }

    /// A clock that can be moved forward, for previews and the audit.
    private final class PreviewClock: @unchecked Sendable {
        private let lock = NSLock()
        private var offsetMs: Int64 = 0

        /// `start`: the moment the clock shows now (tests that depend on the time of day).
        init(startingAt start: Date? = nil) {
            if let start {
                offsetMs = Int64(
                    (start.timeIntervalSince1970 - Date().timeIntervalSince1970) * 1000)
            }
        }

        func now() -> Int64 {
            lock.lock()
            defer { lock.unlock() }
            return Int64(Date().timeIntervalSince1970 * 1000) + offsetMs
        }

        func shift(seconds: Int) {
            lock.lock()
            defer { lock.unlock() }
            offsetMs += Int64(seconds) * 1000
        }
    }
#endif
