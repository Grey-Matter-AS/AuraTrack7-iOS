// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import CryptoKit
import Foundation

/// This device's own keys: they never leave it (docs/spec/sync.md rule 2).
public struct DeviceIdentity: Sendable, Equatable, Codable {
    public var agreementPrivate: Data
    public var signingPrivate: Data

    public static func make() -> DeviceIdentity {
        DeviceIdentity(
            agreementPrivate: P256.KeyAgreement.PrivateKey().rawRepresentation,
            signingPrivate: P256.Signing.PrivateKey().rawRepresentation)
    }

    public var agreementPublic: Data {
        (try? P256.KeyAgreement.PrivateKey(rawRepresentation: agreementPrivate))?.publicKey
            .x963Representation ?? Data()
    }

    public var signingPublic: Data {
        (try? P256.Signing.PrivateKey(rawRepresentation: signingPrivate))?.publicKey
            .x963Representation ?? Data()
    }
}

/// Membership: the Care Circle id and every epoch's key this device has held.
public struct Membership: Sendable, Equatable, Codable {
    public var careCircleId: String
    public var epoch: Int
    /// Epoch (as text) to key.
    public var keys: [String: Data]

    public var currentKey: Data? { keys[String(epoch)] }

    public func key(epoch: Int) -> Data? { keys[String(epoch)] }
}

/// What this device noted about another device when they last met (sync.md rule 19).
public struct PeerState: Sendable, Equatable, Codable {
    public var deviceId: String
    public var lastMetMs: Int64
    /// This device's latest stamp then (text), so later changes can be counted.
    public var syncedThrough: String?
    public var conflicts: [ConflictNote]
    public var refused: Int

    public init(
        deviceId: String, lastMetMs: Int64, syncedThrough: String?, conflicts: [ConflictNote] = [],
        refused: Int = 0
    ) {
        self.deviceId = deviceId
        self.lastMetMs = lastMetMs
        self.syncedThrough = syncedThrough
        self.conflicts = conflicts
        self.refused = refused
    }
}

/// A field both devices changed since they last met, and which value was kept (IOS-HH-02). It
/// names the record type and field, never a value.
public struct ConflictNote: Sendable, Equatable, Codable, Hashable {
    public var recordType: String
    public var recordId: String
    public var field: String
    /// Whether this device's own value was kept.
    public var keptOurs: Bool
}

/// Everything sealed in the vault.
public struct VaultState: Sendable, Equatable, Codable {
    public var identity: DeviceIdentity
    public var membership: Membership?
    public var peers: [String: PeerState]
    /// Set when this device learnt that it was removed.
    public var removedAtMs: Int64?
    /// The keeper states this device accepted (N16b, on this device only).
    public var pins: CarePins?
    /// `<type>/<id>` of records a home device of their person is known to hold (sharing.md rule
    /// 20; on this device only).
    public var confirmedHome: Set<String>?
    /// Devices of the Care Circle whose data version differs from this one's, by device id
    /// (D-34; on this device only).
    public var versionPauses: [String: VersionPause]?
}

/// A device met with a different data version (D-34): records and relay alerts between the two
/// stop until the older one is updated.
public struct VersionPause: Sendable, Equatable, Codable {
    public var deviceId: String
    public var name: String
    /// True when this device is the older one and needs the update.
    public var thisDeviceOutdated: Bool
    /// This device's data version when the difference was found: an update here clears a pause
    /// in which this device was the older one.
    public var myDataVersion: Int
    /// The other device's data version; nil for a build that did not say (older than D-34).
    public var peerDataVersion: Int?
    public var foundAtMs: Int64
}

/// Where the vault's sealed bytes live.
public protocol VaultStorage: Sendable {
    func load() throws -> Data?
    func save(_ data: Data) throws
}

/// In memory, for tests and previews.
public final class MemoryVaultStorage: VaultStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var data: Data?

    public init() {}

    public func load() throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return data
    }

    public func save(_ data: Data) throws {
        lock.lock()
        defer { lock.unlock() }
        self.data = data
    }
}

/// A file sealed under the device key (AAD `secret:careCircle`), protected until first unlock and
/// left out of device backups.
public final class FileVaultStorage: VaultStorage, @unchecked Sendable {
    private let url: URL
    private let key: SymmetricKey
    private static let aad = Data("secret:careCircle".utf8)

    public init(url: URL, key: SymmetricKey) {
        self.url = url
        self.key = key
    }

    public func load() throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let sealed = try JSONDecoder().decode(SealedValue.self, from: Data(contentsOf: url))
        return try Sealing.open(sealed, key: key, aad: Self.aad)
    }

    public func save(_ data: Data) throws {
        let sealed = try Sealing.seal(data, key: key, aad: Self.aad)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS) || os(watchOS)
            let options: Data.WritingOptions = [
                .atomic, .completeFileProtectionUntilFirstUserAuthentication,
            ]
        #else
            let options: Data.WritingOptions = [.atomic]
        #endif
        try JSONEncoder().encode(sealed).write(to: url, options: options)
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }
}
