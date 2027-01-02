// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraRules
import Foundation

/// What a locked entry point (Control Center, Lock Screen, Siri, the Action Button) may know:
/// the public key to seal to, the last patient's random id (no name), the person's alert time and
/// whether locked Start is on (docs/decisions/locked-start.md, part D). It holds no record. The
/// person's first-aid text is here only when this device turned on "First Aid on the Lock Screen"
/// (D-26): text the Care Circle chose to show to anyone holding the phone.
public struct LockedStartConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    /// The drop box public key, base64url (65 bytes uncompressed).
    public var publicKey: String
    public var patientId: String
    public var alertMinutes: Int
    public var recordedBy: String
    /// The Lock Screen card's text, or nil when the switch is off.
    public var lockScreenText: String?

    public init(
        enabled: Bool, publicKey: String, patientId: String, alertMinutes: Int = 5,
        recordedBy: String = RecordedBy.carer.rawValue, lockScreenText: String? = nil
    ) {
        self.enabled = enabled
        self.publicKey = publicKey
        self.patientId = patientId
        self.alertMinutes = alertMinutes
        self.recordedBy = recordedBy
        self.lockScreenText = lockScreenText
    }
}

public enum LockedStartError: Error, Sendable, Equatable {
    /// Locked Start is off, or the app has not been opened yet to make the key.
    case unavailable
    case tooManyEntries
    /// A tap (End aura, End seizure, Back to normal) with no locked recording running.
    case noRecording
}

/// The shared folder (the app group) the locked side writes to and the unlocked app reads.
/// `config.json` in the clear, `entries/` sealed rows, `quarantine/` rows that did not open.
struct LockedStartFolder: Sendable {
    let root: URL
    var config: URL { root.appendingPathComponent("config.json") }
    var entries: URL { root.appendingPathComponent("entries", isDirectory: true) }
    var quarantine: URL { root.appendingPathComponent("quarantine", isDirectory: true) }

    func prepare() throws {
        for url in [root, entries, quarantine] {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    /// Written so the locked phone can read it after the first unlock after a restart.
    func write(_ data: Data, to url: URL) throws {
        #if os(iOS) || os(watchOS)
            try data.write(
                to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
            try data.write(to: url, options: [.atomic])
        #endif
    }
}

/// The locked side. It can only add: it holds the public key and nothing else, so it cannot read,
/// change or delete a record.
public struct LockedStartPoster: Sendable {
    private let folder: LockedStartFolder
    private let nowMs: @Sendable () -> Int64
    private let makeId: @Sendable () -> String

    public init(
        folder: URL,
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
        makeId: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() }
    ) {
        self.folder = LockedStartFolder(root: folder)
        self.nowMs = now
        self.makeId = makeId
    }

    public func config() -> LockedStartConfig? {
        guard let data = try? Data(contentsOf: folder.config) else { return nil }
        return try? JSONDecoder().decode(LockedStartConfig.self, from: data)
    }

    /// Whether a locked Start can be made now.
    public var isAvailable: Bool { config()?.enabled == true }

    /// Seals one event of a recording into the drop box.
    public func post(recordingId: String, event: RecordingEvent) throws {
        guard let config = config(), config.enabled, let key = Base64URL.decode(config.publicKey)
        else { throw LockedStartError.unavailable }
        try folder.prepare()
        let existing =
            (try? FileManager.default.contentsOfDirectory(atPath: folder.entries.path).count) ?? 0
        guard existing < DropBox.maxEntries else { throw LockedStartError.tooManyEntries }
        let body: AuraJSON = .object([
            "recordingId": .string(recordingId), "event": SeizureRecordMapper.json(event),
        ])
        let eid = makeId()
        let row = try DropBox.seal(
            text: body.stableText, eid: eid, recipientPublicKey: key)
        try folder.write(
            try JSONEncoder().encode(row),
            to: folder.entries.appendingPathComponent("\(eid).json"))
    }

    /// Starts a recording from outside the app. Returns what the alerts need: the Start time and
    /// the person's alert time. A recording started in the last 12 minutes and not yet merged is
    /// not started twice: one recording at a time.
    @discardableResult
    public func start() throws -> LockedStartResult {
        guard let config = config(), config.enabled else { throw LockedStartError.unavailable }
        let now = nowMs()
        if let running = try runningMarker(),
            now - running.startMs < Int64(EmergencyPlan.autoStopSec) * 1000
        {
            return LockedStartResult(
                recordingId: running.recordingId, startMs: running.startMs,
                alertMinutes: config.alertMinutes, alreadyRunning: true,
                lockScreenText: config.lockScreenText)
        }
        let recordingId = makeId()
        let event = RecordingEvent(
            id: makeId(), atMs: now,
            kind: .start(
                seizureId: recordingId, patientId: config.patientId,
                recordedBy: RecordedBy(rawValue: config.recordedBy) ?? .carer,
                timeZone: TimeZone.current.identifier))
        try post(recordingId: recordingId, event: event)
        let marker = Marker(recordingId: recordingId, startMs: now)
        try folder.write(
            try JSONEncoder().encode(marker), to: folder.root.appendingPathComponent("marker.json"))
        return LockedStartResult(
            recordingId: recordingId, startMs: now, alertMinutes: config.alertMinutes,
            alreadyRunning: false, lockScreenText: config.lockScreenText)
    }

    /// One tap of a locked recording (End aura, End seizure, Back to normal), sealed into the
    /// drop box under the running recording's id. Only the app, after unlock, can read it.
    public func tap(_ kind: RecordingEvent.Kind) throws {
        guard let config = config(), config.enabled else { throw LockedStartError.unavailable }
        guard let running = try runningMarker() else { throw LockedStartError.noRecording }
        let event = RecordingEvent(id: makeId(), atMs: nowMs(), kind: kind)
        try post(recordingId: running.recordingId, event: event)
    }

    /// The recovery marker: the recording id and its Start time, so a locked recording resumes
    /// with the right clock (locked-start.md, "stored in plain text while locked", item 1).
    struct Marker: Codable, Sendable {
        var recordingId: String
        var startMs: Int64
    }

    /// The Start time of a locked recording still waiting to be merged, if any.
    func runningMarker() throws -> Marker? {
        let url = folder.root.appendingPathComponent("marker.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Marker.self, from: data)
    }

    public var runningStartMs: Int64? { (try? runningMarker())?.startMs }
}

public struct LockedStartResult: Sendable, Equatable {
    public let recordingId: String
    public let startMs: Int64
    public let alertMinutes: Int
    /// A recording was already running, so nothing new was started.
    public let alreadyRunning: Bool
    /// The Lock Screen card's text when this device shows it.
    public var lockScreenText: String? = nil
}

/// What a merge did, for a notice to the person.
public struct LockedStartMergeReport: Sendable, Equatable {
    public var recordings: Int = 0
    public var events: Int = 0
    /// Entries kept apart because they did not open or did not hold a valid event.
    public var quarantined: Int = 0
}

/// The unlocked side: makes the key pair, keeps the shared config current, and merges the drop box
/// into the store. The private key is sealed under the device key and never leaves the app's own
/// folder.
public struct LockedStartVault: Sendable {
    private let folder: LockedStartFolder
    private let privateKeyFile: URL
    private let keyProvider: any DeviceKeyProvider

    public init(sharedFolder: URL, privateFolder: URL, keyProvider: any DeviceKeyProvider) {
        self.folder = LockedStartFolder(root: sharedFolder)
        self.privateKeyFile = privateFolder.appendingPathComponent("dropbox-private.json")
        self.keyProvider = keyProvider
    }

    private static let aad = Data("dropBoxPrivateKey".utf8)

    /// The key pair, made once. A private key that does not open is never replaced silently:
    /// entries sealed to the old public key would be lost, so this throws.
    func keyPair() throws -> (privateKey: Data, publicKey: Data) {
        let key = try keyProvider.loadOrCreate()
        if let data = try? Data(contentsOf: privateKeyFile) {
            let sealed = try JSONDecoder().decode(SealedValue.self, from: data)
            let privateKey = try Sealing.open(sealed, key: key, aad: Self.aad)
            let publicKey = try DropBox.publicKey(of: privateKey)
            return (privateKey, publicKey)
        }
        let pair = DropBox.makeKeyPair()
        let sealed = try Sealing.seal(pair.privateKey, key: key, aad: Self.aad)
        try FileManager.default.createDirectory(
            at: privateKeyFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(sealed).write(to: privateKeyFile, options: [.atomic])
        return pair
    }

    /// Keeps the shared config current. Called when the app is unlocked and settings change.
    public func publish(
        enabled: Bool, patientId: String, alertMinutes: Int, recordedBy: RecordedBy,
        lockScreenText: String? = nil
    ) throws {
        let pair = try keyPair()
        try folder.prepare()
        let config = LockedStartConfig(
            enabled: enabled, publicKey: Base64URL.encode(pair.publicKey), patientId: patientId,
            alertMinutes: alertMinutes, recordedBy: recordedBy.rawValue,
            lockScreenText: lockScreenText)
        try folder.write(try JSONEncoder().encode(config), to: folder.config)
    }

    /// Reads every entry, replays each recording with the same engine and saves it as a normal
    /// seizure flagged "recorded while locked". Entries are removed only after the store confirms
    /// the write; one that does not open is moved to `quarantine/`, never dropped.
    public func merge(into store: RecordStore) async throws -> LockedStartMergeReport {
        try folder.prepare()
        let privateKey = try keyPair().privateKey
        var report = LockedStartMergeReport()
        var stillRunning = Set<String>()
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.entries.path)
            .filter { $0.hasSuffix(".json") }.sorted()

        struct Opened {
            let name: String
            let event: RecordingEvent
        }
        var byRecording: [String: [Opened]] = [:]
        for name in names {
            let url = folder.entries.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url),
                let row = try? JSONDecoder().decode(DropBoxRow.self, from: data),
                row.eid + ".json" == name,
                let text = try? DropBox.open(row, privateKey: privateKey),
                let json = try? JSONDecoder().decode(AuraJSON.self, from: Data(text.utf8)),
                let object = json.objectValue, let recordingId = object["recordingId"]?.stringValue,
                let event = object["event"].flatMap(SeizureRecordMapper.event)
            else {
                try keepApart(name)
                report.quarantined += 1
                continue
            }
            byRecording[recordingId, default: []].append(Opened(name: name, event: event))
        }

        for (recordingId, opened) in byRecording.sorted(by: { $0.key < $1.key }) {
            let saved = await store.record(type: SeizureRecordMapper.recordType, id: recordingId)
            let known = saved.map(SeizureRecordMapper.events(of:)) ?? []
            let knownIds = Set(known.map(\.id))
            let fresh = opened.map(\.event).filter { !knownIds.contains($0.id) }
            let all = (known + fresh).sorted { $0.atMs < $1.atMs }
            guard let session = RecordingEngine.replay(all), session.seizureId == recordingId
            else {
                for item in opened { try keepApart(item.name) }
                report.quarantined += opened.count
                continue
            }
            let fields = SeizureRecordMapper.fields(
                for: session, events: all, recordedWhileLocked: true)
            if let saved {
                try await store.update(
                    type: SeizureRecordMapper.recordType, id: recordingId,
                    changes: SeizureRecordMapper.updating(fields, saved: saved))
            } else {
                try await store.create(
                    type: SeizureRecordMapper.recordType, id: recordingId,
                    values: SeizureRecordMapper.creating(fields))
            }
            for item in opened {
                try? FileManager.default.removeItem(
                    at: folder.entries.appendingPathComponent(item.name))
            }
            if session.status == .running { stillRunning.insert(recordingId) }
            report.recordings += 1
            report.events += opened.count
        }
        // The marker stays while the recording runs, so taps from the Lock Screen after this merge
        // still find it. It goes when the recording has ended (or `clearMarker` is called).
        if let marker = try? LockedStartPoster(folder: folder.root).runningMarker(),
            !stillRunning.contains(marker.recordingId),
            let record = await store.record(
                type: SeizureRecordMapper.recordType, id: marker.recordingId),
            record.fields["status"]?.value.stringValue != "in_progress"
        {
            clearMarker()
        }
        return report
    }

    /// The recording is over (the app finished it): a new locked Start may begin.
    public func clearMarker() {
        try? FileManager.default.removeItem(at: folder.root.appendingPathComponent("marker.json"))
    }

    private func keepApart(_ name: String) throws {
        let from = folder.entries.appendingPathComponent(name)
        let to = folder.quarantine.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: to)
        try FileManager.default.moveItem(at: from, to: to)
    }
}
