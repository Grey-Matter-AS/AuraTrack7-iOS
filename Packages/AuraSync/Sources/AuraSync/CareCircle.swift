// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraStore
import CryptoKit
import Foundation

/// This device's part in the Care Circle: its keys, joining, removing, the keys of later epochs
/// (docs/spec/sync.md).
public actor CareCircle {
    public let store: RecordStore
    public nonisolated let deviceId: String
    private let vault: any VaultStorage
    private let nowMs: @Sendable () -> Int64
    private var state: VaultState

    private struct Invite {
        var invite: JoinInvite
        var privateKey: Data
        var pin: String
        var failures: Int
        /// Who will use the new device, and whether it is their emergency phone (care-circle.md
        /// rule 16); nil keeps it without a person until someone adds it.
        var person: String?
        var emergency: Bool
    }

    private struct PendingJoin {
        var joinId: String
        var key: SymmetricKey
    }

    /// The device's videos, for sending them home (N16b S6); nil where there are none (a test).
    public private(set) var videoStore: (any SyncVideoStore)?

    public func useVideos(_ store: (any SyncVideoStore)?) { videoStore = store }

    private var invite: Invite?
    private var pendingJoin: PendingJoin?
    /// Care log lines that could not be saved yet (a full disk): kept, with their own time, and
    /// saved again on the next change or reload, so the log is complete (N19b, 2027-01-01).
    var unsavedCareLog: [[String: AuraJSON]] = []
    var savingCareLog = false

    public static let maxJoinFailures = 3

    /// The data version this device writes and syncs (D-34); a parameter only for tests.
    public nonisolated let dataVersion: Int

    public init(
        store: RecordStore, vault: any VaultStorage,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
        dataVersion: Int = AuraData.version
    ) async throws {
        self.store = store
        self.deviceId = await store.deviceId
        self.vault = vault
        self.nowMs = now
        self.dataVersion = dataVersion
        if let data = try vault.load() {
            guard var saved = try? JSONDecoder().decode(VaultState.self, from: data) else {
                throw SyncError.damaged
            }
            // This device was updated since it was the older one: that pause is over. Other
            // pauses end when the devices meet again with the same version.
            if let pauses = saved.versionPauses {
                let kept = pauses.filter {
                    !($0.value.thisDeviceOutdated && $0.value.myDataVersion != dataVersion)
                }
                if kept.count != pauses.count {
                    saved.versionPauses = kept
                    state = saved
                    try vault.save(try JSONEncoder().encode(saved))
                }
            }
            state = saved
        } else {
            state = VaultState(identity: .make(), membership: nil, peers: [:], removedAtMs: nil)
            try vault.save(try JSONEncoder().encode(state))
        }
    }

    private func save() throws { try vault.save(try JSONEncoder().encode(state)) }

    // MARK: Reading

    public var identity: DeviceIdentity { state.identity }
    public var membership: Membership? { state.membership }
    public var isMember: Bool { state.membership != nil && state.removedAtMs == nil }
    public var removedAtMs: Int64? { state.removedAtMs }
    public var peers: [PeerState] { state.peers.values.sorted { $0.lastMetMs > $1.lastMetMs } }

    /// Every device the Care Circle knows, this one included; removed ones too.
    public func devices() async -> [CareCircleDevice] {
        await store.records(ofType: CareCircleTypes.device).compactMap(
            CareCircleDevice.init(record:)
        )
        .sorted { ($0.removed ? 1 : 0, $0.name, $0.id) < ($1.removed ? 1 : 0, $1.name, $1.id) }
    }

    public func device(_ id: String) async -> CareCircleDevice? {
        await store.record(type: CareCircleTypes.device, id: id).flatMap(
            CareCircleDevice.init(record:))
    }

    public func choices() async -> CareCircleChoices {
        guard let id = state.membership?.careCircleId else { return CareCircleChoices() }
        return CareCircleChoices(
            record: await store.record(type: CareCircleTypes.careCircle, id: id))
    }

    // MARK: Making and leaving

    /// Makes a Care Circle with this device in it (epoch 0).
    public func create(name: String, platform: String, choices: CareCircleChoices = .init())
        async throws
    {
        guard state.membership == nil || state.removedAtMs != nil else {
            throw SyncError.alreadyInCareCircle
        }
        let careCircleId = UUID().uuidString.lowercased()
        state.membership = Membership(
            careCircleId: careCircleId, epoch: 0, keys: ["0": SyncCrypto.random(32)])
        state.removedAtMs = nil
        state.peers = [:]
        try save()
        try await store.create(
            type: CareCircleTypes.careCircle, id: careCircleId, values: choices.fields)
        try await writeSelf(name: name, platform: platform, addedBy: deviceId)
    }

    /// The records that run a Care Circle, not anyone's data: the circle, its devices and keys,
    /// who cares for whom, who uses which device, requests and the Care Log.
    static let circleTypes: Set<String> = [
        CareCircleTypes.careCircle, CareCircleTypes.device, CareCircleTypes.key,
        CareTypes.careState,
        CareTypes.personDevices, CareTypes.careRequest, CareTypes.careLog,
    ]

    /// Whether this device is alone in its circle (or in none): it may start a new one or join
    /// another without leaving anyone behind. A device that joined a circle is never alone in
    /// it, even before it has met anyone (it was added by another device).
    public func isAlone() async -> Bool {
        guard isMember else { return true }
        let all = await devices()
        guard let me = all.first(where: { $0.id == deviceId }), me.addedBy == deviceId else {
            return false
        }
        return all.allSatisfy { $0.removed || $0.id == deviceId }
    }

    /// Clears the previous circle's running records from this device only (they stay on that
    /// circle's devices), so a new circle is never read with another circle's devices, signatures
    /// or links (D-35, always a circle). Records of people, seizures and the rest stay.
    func forgetCircle() async throws {
        for record in await store.allRecords() where Self.circleTypes.contains(record.type) {
            try await store.removeHere(type: record.type, id: record.id)
        }
        state.membership = nil
        state.peers = [:]
        state.removedAtMs = nil
        state.pins = nil
        state.confirmedHome = nil
        state.versionPauses = nil
        invite = nil
        try save()
    }

    /// A circle of this device alone (D-35: there is always one). Allowed when this device is in
    /// no circle, was removed from one, or is alone in its own.
    public func startOwnCircle(name: String, platform: String, choices: CareCircleChoices = .init())
        async throws
    {
        guard await isAlone() || state.removedAtMs != nil else {
            throw SyncError.alreadyInCareCircle
        }
        try await forgetCircle()
        try await create(name: name, platform: platform, choices: choices)
    }

    /// Before joining another circle from a circle of one: that circle is put aside here.
    public func prepareToJoin() async throws {
        guard isMember || state.membership != nil else { return }
        guard await isAlone() || state.removedAtMs != nil else {
            throw SyncError.alreadyInCareCircle
        }
        try await forgetCircle()
    }

    public func setChoices(_ choices: CareCircleChoices) async throws {
        guard let id = state.membership?.careCircleId else { throw SyncError.notInCareCircle }
        if await store.record(type: CareCircleTypes.careCircle, id: id) == nil {
            try await store.create(type: CareCircleTypes.careCircle, id: id, values: choices.fields)
        } else {
            try await store.update(
                type: CareCircleTypes.careCircle, id: id, changes: choices.fields)
        }
    }

    private func writeSelf(name: String, platform: String, addedBy: String) async throws {
        let me = CareCircleDevice(
            id: deviceId, name: name, platform: platform,
            agreementKey: state.identity.agreementPublic, signingKey: state.identity.signingPublic,
            addedBy: addedBy)
        if await store.record(type: CareCircleTypes.device, id: deviceId) == nil {
            try await store.create(type: CareCircleTypes.device, id: deviceId, values: me.fields)
        } else {
            try await store.update(
                type: CareCircleTypes.device, id: deviceId,
                changes: me.fields.filter {
                    ["name", "platform", "agreementKey", "signingKey"].contains($0.key)
                })
        }
    }

    /// Changes this device's or another active device's own settings (name, follows, alerts,
    /// push address). Never the keys or the state.
    public func updateDevice(_ id: String, _ change: (inout CareCircleDevice) -> Void) async throws
    {
        guard var device = await device(id), !device.removed else { throw SyncError.unknownDevice }
        let before = device
        change(&device)
        device.agreementKey = before.agreementKey
        device.signingKey = before.signingKey
        device.removed = before.removed
        let changes = device.fields.filter { before.fields[$0.key] != $0.value }
        guard !changes.isEmpty else { return }
        try await store.update(type: CareCircleTypes.device, id: id, changes: changes)
    }

    /// Writes the record of a device that is not a Bonjour peer (the Apple Watch), from its own
    /// public keys, added by this device.
    public func addCompanion(
        id: String, name: String, platform: String, agreementKey: Data, signingKey: Data
    )
        async throws
    {
        guard isMember else { throw SyncError.notInCareCircle }
        let device = CareCircleDevice(
            id: id, name: name, platform: platform, agreementKey: agreementKey,
            signingKey: signingKey,
            addedBy: deviceId)
        if let existing = await self.device(id) {
            guard !existing.removed else { throw SyncError.removed }
            try await store.update(
                type: CareCircleTypes.device, id: id,
                changes: device.fields.filter {
                    ["name", "platform", "agreementKey", "signingKey"].contains($0.key)
                })
        } else {
            try await store.create(type: CareCircleTypes.device, id: id, values: device.fields)
        }
    }

    /// Leaves the Care Circle on this device: its keys go; every record stays (D-24).
    public func leave() throws {
        state.membership = nil
        state.peers = [:]
        state.removedAtMs = nil
        invite = nil
        try save()
    }

    // MARK: Joining (sync.md rules 5 to 8)

    /// A new invite and its PIN; an earlier invite is void. `person` is who will use the new
    /// device (care-circle.md rule 16): this device signs that link once the device has joined.
    public func makeInvite(for person: String? = nil, emergency: Bool = false) throws
        -> (invite: JoinInvite, pin: String)
    {
        guard isMember else { throw SyncError.notInCareCircle }
        let key = P256.KeyAgreement.PrivateKey()
        let made = JoinInvite(
            v: 1, joinId: Base64URL.encode(SyncCrypto.random(16)),
            key: Base64URL.encode(key.publicKey.x963Representation),
            tag: SyncCrypto.random(8).hex, until: nowMs() + JoinInvite.lifetimeMs)
        var generator = SystemRandomNumberGenerator()
        let pin = String(format: "%06d", Int.random(in: 0...999_999, using: &generator))
        invite = Invite(
            invite: made, privateKey: key.rawRepresentation, pin: pin, failures: 0,
            person: person, emergency: emergency)
        return (made, pin)
    }

    public var openInvite: JoinInvite? { invite?.invite }

    public func cancelInvite() { invite = nil }

    /// The member's side: opens the request with the PIN, writes the new device's record and
    /// answers with the Care Circle key. A wrong PIN counts; after 3 the invite is void.
    public func acceptJoin(_ request: JoinRequest) async throws -> (JoinAccept, CareCircleDevice) {
        guard var open = invite, open.invite.joinId == request.joinId, nowMs() <= open.invite.until,
            let membership = state.membership, let key = membership.currentKey
        else { throw SyncError.inviteVoid }
        let k = try JoinCodec.key(
            privateKey: open.privateKey, peerPublic: request.key, joinId: request.joinId,
            pin: open.pin)
        guard
            let plain = try? Sealing.open(
                SealedValue(iv: request.iv, ct: request.ct), key: k,
                aad: Data("join:request:\(request.joinId)".utf8)),
            let details = try? JSONDecoder().decode(JoinDeviceDetails.self, from: plain),
            let agreement = Base64URL.decode(details.agreementKey),
            let signing = Base64URL.decode(details.signingKey), !details.deviceId.isEmpty
        else {
            open.failures += 1
            invite = open.failures >= Self.maxJoinFailures ? nil : open
            throw SyncError.wrongPIN
        }
        invite = nil
        let person = open.person
        let emergency = open.emergency
        if let existing = await device(details.deviceId), existing.removed {
            throw SyncError.removed
        }
        let device = CareCircleDevice(
            id: details.deviceId, name: String(details.name.prefix(60)), platform: details.platform,
            agreementKey: agreement, signingKey: signing, addedBy: deviceId)
        if await store.record(type: CareCircleTypes.device, id: device.id) == nil {
            try await store.create(
                type: CareCircleTypes.device, id: device.id, values: device.fields)
        }
        if let person {
            try await addDevice(device.id, to: person, emergency: emergency)
        }
        let grant = JoinGrant(
            careCircleId: membership.careCircleId, epoch: membership.epoch,
            key: Base64URL.encode(key), member: deviceId)
        let sealed = try Sealing.seal(
            JoinCodec.encode(grant), key: k, aad: Data("join:accept:\(request.joinId)".utf8))
        return (JoinAccept(v: 1, joinId: request.joinId, iv: sealed.iv, ct: sealed.ct), device)
    }

    /// The new device's side: the request for an invite and the PIN typed from the member's screen.
    public func requestJoin(invite: JoinInvite, pin: String, name: String, platform: String) throws
        -> JoinRequest
    {
        guard !isMember else { throw SyncError.alreadyInCareCircle }
        guard nowMs() <= invite.until else { throw SyncError.inviteVoid }
        let mine = P256.KeyAgreement.PrivateKey()
        let k = try JoinCodec.key(
            privateKey: mine.rawRepresentation, peerPublic: invite.key, joinId: invite.joinId,
            pin: pin.trimmingCharacters(in: .whitespaces))
        let details = JoinDeviceDetails(
            deviceId: deviceId, name: name, platform: platform,
            agreementKey: Base64URL.encode(state.identity.agreementPublic),
            signingKey: Base64URL.encode(state.identity.signingPublic))
        let sealed = try Sealing.seal(
            JoinCodec.encode(details), key: k, aad: Data("join:request:\(invite.joinId)".utf8))
        pendingJoin = PendingJoin(joinId: invite.joinId, key: k)
        return JoinRequest(
            v: 1, joinId: invite.joinId, key: Base64URL.encode(mine.publicKey.x963Representation),
            iv: sealed.iv, ct: sealed.ct)
    }

    /// The new device's side: takes the Care Circle key from the answer.
    public func completeJoin(_ accept: JoinAccept, name: String, platform: String) async throws {
        guard let pending = pendingJoin, pending.joinId == accept.joinId else {
            throw SyncError.inviteVoid
        }
        guard
            let plain = try? Sealing.open(
                SealedValue(iv: accept.iv, ct: accept.ct), key: pending.key,
                aad: Data("join:accept:\(accept.joinId)".utf8)),
            let grant = try? JSONDecoder().decode(JoinGrant.self, from: plain),
            let key = Base64URL.decode(grant.key), key.count == 32
        else { throw SyncError.wrongPIN }
        pendingJoin = nil
        state.membership = Membership(
            careCircleId: grant.careCircleId, epoch: grant.epoch, keys: [String(grant.epoch): key])
        state.removedAtMs = nil
        state.peers = [:]
        try save()
        try await writeSelf(name: name, platform: platform, addedBy: grant.member)
    }

    // MARK: Removing (sync.md rules 9 to 11)

    /// Removes another device: final; a new Care Circle key for every remaining active device.
    public func remove(_ id: String) async throws {
        guard isMember, var membership = state.membership else { throw SyncError.notInCareCircle }
        guard id != deviceId else { throw SyncError.protocolError("cannot remove itself") }
        guard let target = await device(id) else { throw SyncError.unknownDevice }
        if !target.removed {
            try await store.update(
                type: CareCircleTypes.device, id: id, changes: ["state": .string("removed")])
        }
        let epoch = membership.epoch + 1
        let key = SyncCrypto.random(32)
        for device in await devices() where !device.removed {
            let envelope = try CareCircleKeyEnvelope.make(key: key, epoch: epoch, for: device)
            let existing = await store.record(type: CareCircleTypes.key, id: envelope.recordId)
            if existing == nil {
                try await store.create(
                    type: CareCircleTypes.key, id: envelope.recordId, values: envelope.fields)
            } else {
                try await store.update(
                    type: CareCircleTypes.key, id: envelope.recordId, changes: envelope.fields)
            }
        }
        membership.epoch = epoch
        membership.keys[String(epoch)] = key
        state.membership = membership
        try save()
    }

    /// Takes in the keys of later epochs sealed to this device, and notices a removal of this
    /// device. Returns whether the epoch or the state changed.
    @discardableResult
    public func adoptKeys() async throws -> Bool {
        guard var membership = state.membership else { return false }
        var changed = false
        if let me = await device(deviceId), me.removed, state.removedAtMs == nil {
            state.removedAtMs = nowMs()
            try save()
            return true
        }
        let envelopes = await store.records(ofType: CareCircleTypes.key)
            .compactMap(CareCircleKeyEnvelope.init(record:))
            .filter { $0.deviceId == deviceId && $0.epoch >= membership.epoch }
        for envelope in envelopes {
            guard let key = try? envelope.open(privateKey: state.identity.agreementPrivate) else {
                continue
            }
            if membership.key(epoch: envelope.epoch) != key {
                membership.keys[String(envelope.epoch)] = key
                changed = true
            }
            if envelope.epoch > membership.epoch {
                membership.epoch = envelope.epoch
                changed = true
            }
        }
        if changed {
            state.membership = membership
            try save()
        }
        return changed
    }

    // MARK: Peers (sync.md rules 19, 20)

    func notePeer(_ peer: PeerState) throws {
        state.peers[peer.deviceId] = peer
        try save()
    }

    func peer(_ id: String) -> PeerState? { state.peers[id] }

    // MARK: Sharing state on this device only (N16b)

    var pins: CarePins { state.pins ?? CarePins() }

    func savePins(_ pins: CarePins) throws {
        state.pins = pins
        try save()
    }

    /// `<type>/<id>` of records a home device of their person is known to hold (rule 20).
    public var confirmedHome: Set<String> { state.confirmedHome ?? [] }

    func pruneConfirmed(keeping keys: Set<String>) throws {
        guard keys != confirmedHome else { return }
        state.confirmedHome = keys
        try save()
    }

    func noteConfirmedHome(_ keys: Set<String>) throws {
        guard !keys.isSubset(of: confirmedHome) else { return }
        state.confirmedHome = confirmedHome.union(keys)
        try save()
    }

    /// How many records changed here since this device last met that one.
    public func changesSinceMeeting(_ id: String) async -> Int? {
        guard let peer = state.peers[id] else { return nil }
        let through = peer.syncedThrough.flatMap(Stamp.init(text:))
        return await store.allRecords().filter { record in
            guard let latest = record.latestStamp else { return false }
            return through.map { latest > $0 } ?? true
        }.count
    }

    var nowMilliseconds: Int64 { nowMs() }

    // MARK: Data versions (D-34)

    /// Devices met with a different data version, newest first.
    public var versionPauses: [VersionPause] {
        (state.versionPauses ?? [:]).values.sorted { $0.foundAtMs > $1.foundAtMs }
    }

    /// True when this device is older than a device of its Care Circle: it needs the update.
    public var needsUpdate: Bool { versionPauses.contains { $0.thisDeviceOutdated } }

    /// Notes what version a device of the Care Circle said it holds (its hello was sealed with
    /// the Care Circle's key). The same version ends a pause; a different one starts one.
    func noteDataVersion(peer id: String, name: String, version: Int?) throws {
        var pauses = state.versionPauses ?? [:]
        if version == dataVersion {
            guard pauses.removeValue(forKey: id) != nil else { return }
        } else {
            let outdated = (version ?? 0) > dataVersion
            if let known = pauses[id], known.thisDeviceOutdated == outdated,
                known.peerDataVersion == version, known.name == name
            {
                return
            }
            pauses[id] = VersionPause(
                deviceId: id, name: name, thisDeviceOutdated: outdated,
                myDataVersion: dataVersion, peerDataVersion: version, foundAtMs: nowMs())
        }
        state.versionPauses = pauses
        try save()
    }
}
