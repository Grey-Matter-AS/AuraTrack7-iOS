// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraStore
    import AuraSync
    import Foundation
    import Observation
    import UIKit

    /// The household as the screens see it (N16, docs/spec/sync.md): joining, the devices, syncing
    /// on the same Wi-Fi, updates by QR code or file.
    @MainActor @Observable
    public final class AuraHouseholdModel {
        public enum Phase: Equatable, Sendable {
            case loading, none, member, removed
        }

        /// An invite on screen: the QR code's text and the PIN.
        public struct ShownInvite: Equatable, Sendable {
            public var text: String
            public var pin: String
            public var until: Date
        }

        public private(set) var phase: Phase = .loading
        public private(set) var devices: [HouseholdDevice] = []
        public private(set) var peers: [String: PeerState] = [:]
        /// Records changed here since this device last met each other device.
        public private(set) var changesSince: [String: Int] = [:]
        public private(set) var choices = HouseholdChoices()
        public private(set) var epoch = 0
        public private(set) var searching = false
        /// The last sync's result, for a quiet note.
        public private(set) var note: String?
        public private(set) var lastSyncAt: Date?
        public var invite: ShownInvite?
        /// Someone joined with the invite on screen.
        public private(set) var joinedName: String?
        /// The Care Circle as this device sees it (D-33, N16c).
        public internal(set) var sharing: SharingPolicy?
        /// Caregivers' names this device may know (care-circle.md rule 5).
        public internal(set) var caregiverNames: [String: String] = [:]
        /// Caregivers' phone numbers, by person id (D-35: the plan's Care Circle contacts).
        public internal(set) var caregiverPhones: [String: String] = [:]
        /// Changes waiting for a second caregiver (rules 11, 12).
        public internal(set) var careRequests: [CareRequest] = []
        /// Per person: records this device may not hold that wait to reach home (rule 22).
        public internal(set) var waitingToGoHome: [String: Int] = [:]
        /// Devices met with a different data version (D-34): records and relay alerts between
        /// them are paused until the older one is updated.
        public private(set) var versionPauses: [VersionPause] = []
        /// This device is the older one: it needs the update.
        public var needsUpdate: Bool { versionPauses.contains { $0.thisDeviceOutdated } }
        /// Devices of the Care Circle that need the update, by name.
        public var outdatedDevices: [String] {
            versionPauses.filter { !$0.thisDeviceOutdated }.map {
                $0.name.isEmpty ? String(localized: "Another device") : $0.name
            }
        }

        @ObservationIgnored public let household: Household?
        @ObservationIgnored private var network: SyncNetwork?
        @ObservationIgnored private let usesNetwork: Bool
        /// A Care Circle in memory (previews, UI tests) holds no one's data: changes are not
        /// confirmed with the passcode, which a UI test cannot type.
        @ObservationIgnored private(set) var inMemory = false
        @ObservationIgnored private var searchEnds: Date?
        /// Called after records changed, so the app reloads its screens and its alert kit.
        @ObservationIgnored var onChange: (@MainActor () async -> Void)?

        public var deviceId: String { household?.deviceId ?? "" }
        public var me: HouseholdDevice? { devices.first { $0.id == deviceId } }
        public var others: [HouseholdDevice] { devices.filter { $0.id != deviceId && !$0.removed } }
        public var removedDevices: [HouseholdDevice] { devices.filter { $0.removed } }

        init(household: Household?, usesNetwork: Bool) {
            self.household = household
            self.usesNetwork = usesNetwork
            if usesNetwork, let household {
                network = SyncNetwork(household: household) { [weak self] event in
                    Task { @MainActor in await self?.handle(event) }
                }
            }
        }

        /// The household of this device: its vault sealed under the device key next to the store.
        static func live(store: RecordStore, keyProvider: any DeviceKeyProvider) async
            -> AuraHouseholdModel
        {
            do {
                let folder = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
                    create: true
                ).appendingPathComponent("AuraTrack7", isDirectory: true)
                let vault = FileVaultStorage(
                    url: folder.appendingPathComponent("household.sealed"),
                    key: try keyProvider.loadOrCreate())
                let household = try await Household(store: store, vault: vault)
                let model = AuraHouseholdModel(household: household, usesNetwork: true)
                await model.reload()
                await model.ensureCircle()
                return model
            } catch {
                let model = AuraHouseholdModel(household: nil, usesNetwork: false)
                model.phase = .none
                model.note = String(
                    localized: "The Care Circle could not be opened. Nothing was changed.")
                return model
            }
        }

        /// For previews and tests: in memory, no network.
        static func memory(store: RecordStore) async -> AuraHouseholdModel {
            let household = try? await Household(store: store, vault: MemoryVaultStorage())
            let model = AuraHouseholdModel(household: household, usesNetwork: false)
            model.inMemory = true
            await model.reload()
            await model.ensureCircle()
            return model
        }

        public static var platform: String {
            UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        }

        public static var defaultName: String {
            UIDevice.current.userInterfaceIdiom == .pad
                ? String(localized: "iPad") : String(localized: "iPhone")
        }

        public func reload() async {
            guard let household else {
                phase = .none
                return
            }
            _ = try? await household.adoptKeys()
            // Care log lines a full disk held back are saved now (N19b).
            await household.saveCareLog()
            let member = await household.membership != nil
            let removed = await household.removedAtMs != nil
            phase = !member ? .none : removed ? .removed : .member
            devices = await household.devices()
            versionPauses = await household.versionPauses
            epoch = await household.membership?.epoch ?? 0
            choices = await household.choices()
            var known: [String: PeerState] = [:]
            var counts: [String: Int] = [:]
            for peer in await household.peers {
                known[peer.deviceId] = peer
                counts[peer.deviceId] = await household.changesSinceMeeting(peer.deviceId)
            }
            peers = known
            changesSince = counts
            if member, !removed {
                let tidied = try? await household.tidy()
                waitingToGoHome = tidied?.waiting ?? [:]
                sharing = await household.sharingPolicy()
                caregiverNames = await household.caregiverNames()
                caregiverPhones = await household.caregiverPhones()
                careRequests = await household.requests()
            } else {
                sharing = nil
                waitingToGoHome = [:]
                caregiverNames = [:]
                caregiverPhones = [:]
                careRequests = []
            }
        }

        func changed() async {
            await reload()
            await onChange?()
        }

        // MARK: Making, joining, leaving

        /// There is always a Care Circle (D-35): a device in none starts its own, of itself alone,
        /// without asking. A device removed from a circle keeps that notice until Start Again.
        func ensureCircle() async {
            guard phase == .none, household != nil else { return }
            _ = await startOwnCircle()
        }

        /// A circle of this device alone: at first launch, after leaving, or after being removed.
        @discardableResult
        public func startOwnCircle(choices: HouseholdChoices = HouseholdChoices()) async
            -> String?
        {
            guard let household else { return note }
            do {
                try await household.startOwnCircle(
                    name: Self.defaultName, platform: Self.platform, choices: choices)
                await changed()
                return nil
            } catch {
                return String(localized: "The Care Circle could not be made. Nothing was changed.")
            }
        }

        /// Whether this device is alone in its circle, so it may join another (D-35).
        public var isAlone: Bool {
            guard phase == .member else { return true }
            return me?.addedBy == deviceId
                && devices.allSatisfy { $0.removed || $0.id == deviceId }
        }

        /// Shows a new invite (QR code and PIN) and waits for the new device on the network. The
        /// new device will be used by `person` (care-circle.md rule 16).
        public func startInvite(for person: String? = nil, emergency: Bool = false) async {
            guard let household,
                let made = try? await household.makeInvite(for: person, emergency: emergency)
            else { return }
            joinedName = nil
            invite = ShownInvite(
                text: made.invite.text, pin: made.pin,
                until: Date(timeIntervalSince1970: Double(made.invite.until) / 1000))
            network?.listenForJoin(invite: made.invite) { [weak self] request in
                await self?.answer(request)
            }
        }

        public func cancelInvite() async {
            invite = nil
            await household?.cancelInvite()
            network?.stop()
        }

        private func answer(_ request: JoinRequest) async -> JoinAccept? {
            guard let household, let pair = try? await household.acceptJoin(request) else {
                return nil
            }
            let (accept, device) = pair
            joinedName = device.name
            invite = nil
            await changed()
            Task {
                // Give the new device a moment, then sync it in full.
                try? await Task.sleep(for: .seconds(2))
                await self.search(for: 60)
            }
            return accept
        }

        /// Without the network: the new device's QR code, scanned here; the answer is shown back.
        public func answer(scanned text: String) async -> (accept: String?, problem: String?) {
            guard let request = JoinRequest(text: text) else {
                return (nil, String(localized: "This is not a joining code from AuraTrack7."))
            }
            guard let accept = await answer(request) else {
                return (
                    nil,
                    String(
                        localized:
                            "The code could not be opened. Check that the PIN on this screen was typed on the new device. After 3 tries, show a new code."
                    )
                )
            }
            return (accept.text, nil)
        }

        /// The new device's side, over the network.
        public func join(invite text: String, pin: String, name: String) async -> String? {
            guard let household else { return note }
            guard let invite = JoinInvite(text: text) else {
                return String(localized: "This is not a Care Circle code from AuraTrack7.")
            }
            do {
                try await household.prepareToJoin()
                let request = try await household.requestJoin(
                    invite: invite, pin: pin, name: Self.clean(name), platform: Self.platform)
                let accept = try await SyncNetwork.sendJoin(request, tag: invite.tag)
                try await household.completeJoin(
                    accept, name: Self.clean(name), platform: Self.platform)
                await changed()
                await search(for: 60)
                return nil
            } catch SyncError.inviteVoid {
                return String(
                    localized: "The code is no longer valid. Show a new one on the other device.")
            } catch SyncError.channelClosed {
                return String(
                    localized:
                        "The other device was not found or did not accept the PIN. Check that both are on the same Wi-Fi and that the PIN is right, or use QR codes instead."
                )
            } catch {
                return String(localized: "Joining did not work. Check the PIN and try again.")
            }
        }

        /// The new device's side without the network: the request to show as a QR code.
        public func joinRequestCode(invite text: String, pin: String, name: String) async -> String?
        {
            guard let household, let invite = JoinInvite(text: text) else { return nil }
            try? await household.prepareToJoin()
            return try? await household.requestJoin(
                invite: invite, pin: pin, name: Self.clean(name), platform: Self.platform
            ).text
        }

        /// The new device's side without the network: the answer scanned from the member.
        public func completeJoin(scanned text: String, name: String) async -> String? {
            guard let household, let accept = JoinAccept(text: text) else {
                return String(localized: "This is not an answer code from AuraTrack7.")
            }
            do {
                try await household.completeJoin(
                    accept, name: Self.clean(name), platform: Self.platform)
                await changed()
                return nil
            } catch {
                return String(
                    localized: "The answer code could not be opened. Check the PIN and start again."
                )
            }
        }

        /// Leaves the Care Circle; this device then starts a circle of its own (D-35).
        public func leave() async {
            network?.stop()
            try? await household?.leave()
            await reload()
            await startOwnCircle()
        }

        // MARK: Devices

        public func remove(_ id: String) async -> String? {
            do {
                try await household?.remove(id)
                await changed()
                await search(for: 60)
                return nil
            } catch {
                return String(localized: "The device could not be removed. Nothing was changed.")
            }
        }

        public func update(
            _ id: String, _ change: @escaping @Sendable (inout HouseholdDevice) -> Void
        ) async {
            try? await household?.updateDevice(id, change)
            await changed()
        }

        public func setChoices(_ new: HouseholdChoices) async {
            try? await household?.setChoices(new)
            await changed()
        }

        // MARK: Syncing

        /// Looks for the household's devices on this network for a while (rule 23).
        public func search(for seconds: Double = 60) async {
            guard phase == .member || phase == .removed, let network else { return }
            searching = true
            let ends = Date().addingTimeInterval(seconds)
            searchEnds = ends
            await network.start(for: seconds)
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                if self.searchEnds == ends { self.searching = false }
            }
        }

        private func handle(_ event: SyncNetwork.Event) async {
            if let result = event.result {
                lastSyncAt = Date()
                note = Self.describe(result)
                await changed()
            } else if event.problem == "update" {
                // The pause is noted in the Care Circle state; reload so Home shows it and the
                // alert kit stops relay alerts to and from that device (D-34).
                await changed()
                note =
                    needsUpdate
                    ? String(
                        localized:
                            "Update AuraTrack7 to keep sharing with your Care Circle. Records and seizure alerts are paused until then."
                    )
                    : String(
                        localized:
                            "A device in the Care Circle needs a newer version of AuraTrack7. Records and seizure alerts to it are paused until it is updated."
                    )
            }
        }

        static func describe(_ result: SyncResult) -> String {
            var parts: [String] = []
            let name =
                result.peerName.isEmpty ? String(localized: "another device") : result.peerName
            parts.append(
                result.changed == 0
                    ? String(localized: "Synced with \(name): nothing new.")
                    : String(localized: "Synced with \(name): \(result.changed) changes."))
            if !result.conflicts.isEmpty {
                parts.append(
                    String(
                        localized:
                            "\(result.conflicts.count) details were changed on both devices. The later change was kept."
                    ))
            }
            if !result.refused.isEmpty {
                parts.append(
                    String(
                        localized:
                            "\(result.refused.count) records could not be read and were left out."
                    ))
            }
            if result.peerRemoved {
                parts.append(
                    String(
                        localized:
                            "That device was removed from the Care Circle. It was told so and received nothing new."
                    ))
            }
            return parts.joined(separator: " ")
        }

        // MARK: Updates by file and QR codes (rules 21, 22)

        public func makeUpdateFile() async -> URL? {
            guard let household, let data = try? await SyncUpdate.makeFile(household: household)
            else {
                return nil
            }
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(
                "auratrack-update-\(formatter.string(from: Date())).\(SyncUpdate.fileExtension)")
            do {
                try data.write(to: url, options: [.atomic, .completeFileProtection])
                return url
            } catch {
                return nil
            }
        }

        public func makeUpdateCodes() async -> [String] {
            guard let household else { return [] }
            return (try? await SyncUpdate.makeCodes(household: household)) ?? []
        }

        public func openUpdate(file url: URL) async -> String {
            guard let household else {
                return String(localized: "There is no Care Circle on this device.")
            }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                return String(localized: "The file could not be read.")
            }
            return await describe(try? await SyncUpdate.openFile(data, household: household))
        }

        public func openUpdate(codes: SyncUpdate.Collector) async -> String {
            guard let household, let sealed = codes.sealed else {
                return String(localized: "Some codes are still missing.")
            }
            return await describe(try? await SyncUpdate.open(sealed, household: household))
        }

        private func describe(_ opened: SyncUpdate.Opened?) async -> String {
            guard let opened else {
                return String(
                    localized:
                        "The update could not be opened. It may be from another Care Circle, damaged, or made before a device was removed."
                )
            }
            await changed()
            var text = String(localized: "Update opened: \(opened.changed) changes.")
            if !opened.refused.isEmpty {
                text +=
                    " "
                    + String(localized: "\(opened.refused.count) records could not be read.")
            }
            return text
        }

        static func clean(_ name: String) -> String {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return String((trimmed.isEmpty ? defaultName : trimmed).prefix(40))
        }

        /// A phone number as typed, trimmed; empty stays empty (no number given).
        static func cleanPhone(_ phone: String) -> String {
            String(phone.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        }
    }
#endif
