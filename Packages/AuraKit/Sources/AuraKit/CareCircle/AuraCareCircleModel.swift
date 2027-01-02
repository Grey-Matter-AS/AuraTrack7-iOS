// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraStore
    import AuraSync
    import Foundation
    import Observation
    import UIKit

    /// The Care Circle as the screens see it (N16, docs/spec/sync.md): joining, the devices, syncing
    /// on the same Wi-Fi, updates by QR code or file.
    @MainActor @Observable
    public final class AuraCareCircleModel {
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
        public private(set) var devices: [CareCircleDevice] = []
        public private(set) var peers: [String: PeerState] = [:]
        /// Records changed here since this device last met each other device.
        public private(set) var changesSince: [String: Int] = [:]
        public private(set) var choices = CareCircleChoices()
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

        @ObservationIgnored public let careCircle: CareCircle?
        @ObservationIgnored private var network: SyncNetwork?
        @ObservationIgnored private let usesNetwork: Bool
        /// A Care Circle in memory (previews, UI tests) holds no one's data: changes are not
        /// confirmed with the passcode, which a UI test cannot type.
        @ObservationIgnored private(set) var inMemory = false
        @ObservationIgnored private var searchEnds: Date?
        /// Called after records changed, so the app reloads its screens and its alert kit.
        @ObservationIgnored var onChange: (@MainActor () async -> Void)?

        public var deviceId: String { careCircle?.deviceId ?? "" }
        public var me: CareCircleDevice? { devices.first { $0.id == deviceId } }
        public var others: [CareCircleDevice] {
            devices.filter { $0.id != deviceId && !$0.removed }
        }
        public var removedDevices: [CareCircleDevice] { devices.filter { $0.removed } }

        init(careCircle: CareCircle?, usesNetwork: Bool) {
            self.careCircle = careCircle
            self.usesNetwork = usesNetwork
            if usesNetwork, let careCircle {
                network = SyncNetwork(careCircle: careCircle) { [weak self] event in
                    Task { @MainActor in await self?.handle(event) }
                }
            }
        }

        /// The Care Circle of this device: its vault sealed under the device key next to the store.
        static func live(store: RecordStore, keyProvider: any DeviceKeyProvider) async
            -> AuraCareCircleModel
        {
            do {
                let folder = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
                    create: true
                ).appendingPathComponent("AuraTrack7", isDirectory: true)
                let vault = FileVaultStorage(
                    url: folder.appendingPathComponent("careCircle.sealed"),
                    key: try keyProvider.loadOrCreate())
                let careCircle = try await CareCircle(store: store, vault: vault)
                let model = AuraCareCircleModel(careCircle: careCircle, usesNetwork: true)
                await model.reload()
                await model.ensureCircle()
                return model
            } catch {
                let model = AuraCareCircleModel(careCircle: nil, usesNetwork: false)
                model.phase = .none
                model.note = String(
                    localized: "The Care Circle could not be opened. Nothing was changed.")
                return model
            }
        }

        /// For previews and tests: in memory, no network.
        static func memory(store: RecordStore) async -> AuraCareCircleModel {
            let careCircle = try? await CareCircle(store: store, vault: MemoryVaultStorage())
            let model = AuraCareCircleModel(careCircle: careCircle, usesNetwork: false)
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
            guard let careCircle else {
                phase = .none
                return
            }
            _ = try? await careCircle.adoptKeys()
            // Care log lines a full disk held back are saved now (N19b).
            await careCircle.saveCareLog()
            let member = await careCircle.membership != nil
            let removed = await careCircle.removedAtMs != nil
            phase = !member ? .none : removed ? .removed : .member
            devices = await careCircle.devices()
            versionPauses = await careCircle.versionPauses
            epoch = await careCircle.membership?.epoch ?? 0
            choices = await careCircle.choices()
            var known: [String: PeerState] = [:]
            var counts: [String: Int] = [:]
            for peer in await careCircle.peers {
                known[peer.deviceId] = peer
                counts[peer.deviceId] = await careCircle.changesSinceMeeting(peer.deviceId)
            }
            peers = known
            changesSince = counts
            if member, !removed {
                let tidied = try? await careCircle.tidy()
                waitingToGoHome = tidied?.waiting ?? [:]
                sharing = await careCircle.sharingPolicy()
                caregiverNames = await careCircle.caregiverNames()
                caregiverPhones = await careCircle.caregiverPhones()
                careRequests = await careCircle.requests()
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
            guard phase == .none, careCircle != nil else { return }
            _ = await startOwnCircle()
        }

        /// A circle of this device alone: at first launch, after leaving, or after being removed.
        @discardableResult
        public func startOwnCircle(choices: CareCircleChoices = CareCircleChoices()) async
            -> String?
        {
            guard let careCircle else { return note }
            do {
                try await careCircle.startOwnCircle(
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
            guard let careCircle,
                let made = try? await careCircle.makeInvite(for: person, emergency: emergency)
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
            await careCircle?.cancelInvite()
            network?.stop()
        }

        private func answer(_ request: JoinRequest) async -> JoinAccept? {
            guard let careCircle, let pair = try? await careCircle.acceptJoin(request) else {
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
            guard let careCircle else { return note }
            guard let invite = JoinInvite(text: text) else {
                return String(localized: "This is not a Care Circle code from AuraTrack7.")
            }
            do {
                try await careCircle.prepareToJoin()
                let request = try await careCircle.requestJoin(
                    invite: invite, pin: pin, name: Self.clean(name), platform: Self.platform)
                let accept = try await SyncNetwork.sendJoin(request, tag: invite.tag)
                try await careCircle.completeJoin(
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
            guard let careCircle, let invite = JoinInvite(text: text) else { return nil }
            try? await careCircle.prepareToJoin()
            return try? await careCircle.requestJoin(
                invite: invite, pin: pin, name: Self.clean(name), platform: Self.platform
            ).text
        }

        /// The new device's side without the network: the answer scanned from the member.
        public func completeJoin(scanned text: String, name: String) async -> String? {
            guard let careCircle, let accept = JoinAccept(text: text) else {
                return String(localized: "This is not an answer code from AuraTrack7.")
            }
            do {
                try await careCircle.completeJoin(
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
            try? await careCircle?.leave()
            await reload()
            await startOwnCircle()
        }

        // MARK: Devices

        public func remove(_ id: String) async -> String? {
            do {
                try await careCircle?.remove(id)
                await changed()
                await search(for: 60)
                return nil
            } catch {
                return String(localized: "The device could not be removed. Nothing was changed.")
            }
        }

        public func update(
            _ id: String, _ change: @escaping @Sendable (inout CareCircleDevice) -> Void
        ) async {
            try? await careCircle?.updateDevice(id, change)
            await changed()
        }

        public func setChoices(_ new: CareCircleChoices) async {
            try? await careCircle?.setChoices(new)
            await changed()
        }

        // MARK: Syncing

        /// Looks for the Care Circle's devices on this network for a while (rule 23).
        public func search(for seconds: Double = 60) async {
            guard phase == .member || phase == .removed, let network else { return }
            // Alone in the circle: nothing to look for, so no spinner that never ends; say why
            // (2027-01-02, Sync Now spun on with one device).
            guard hasOtherDevices else {
                searching = false
                note = String(
                    localized: "No other device is in the Care Circle yet. Add a Device to sync.")
                return
            }
            searching = true
            let ends = Date().addingTimeInterval(seconds)
            searchEnds = ends
            let syncedBefore = lastSyncAt
            await network.start(for: seconds)
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                guard self.searchEnds == ends else { return }
                self.searching = false
                // The search ended without reaching anyone: say so, with the last sync.
                if self.lastSyncAt == syncedBefore {
                    if let last = self.lastSyncAt {
                        let when = last.formatted(date: .abbreviated, time: .shortened)
                        self.note = String(
                            localized:
                                "No other Care Circle device was found on this network. Last synced \(when)."
                        )
                    } else {
                        self.note = String(
                            localized:
                                "No other Care Circle device was found on this network. Sync needs both devices on the same Wi-Fi with AuraTrack7 open."
                        )
                    }
                }
            }
        }

        /// Another device, not removed, is in the Care Circle.
        public var hasOtherDevices: Bool {
            devices.contains { $0.id != deviceId && !$0.removed }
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
            guard let careCircle, let data = try? await SyncUpdate.makeFile(careCircle: careCircle)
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
            guard let careCircle else { return [] }
            return (try? await SyncUpdate.makeCodes(careCircle: careCircle)) ?? []
        }

        public func openUpdate(file url: URL) async -> String {
            guard let careCircle else {
                return String(localized: "There is no Care Circle on this device.")
            }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                return String(localized: "The file could not be read.")
            }
            return await describe(try? await SyncUpdate.openFile(data, careCircle: careCircle))
        }

        public func openUpdate(codes: SyncUpdate.Collector) async -> String {
            guard let careCircle, let sealed = codes.sealed else {
                return String(localized: "Some codes are still missing.")
            }
            return await describe(try? await SyncUpdate.open(sealed, careCircle: careCircle))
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
