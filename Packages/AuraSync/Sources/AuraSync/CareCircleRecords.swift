// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraStore
import CryptoKit
import Foundation

/// The Care Circle's own record types (docs/spec/sync.md rule 3, data-model.md).
public enum CareCircleTypes {
    public static let careCircle = "careCircle"
    public static let device = "careCircleDevice"
    public static let key = "careCircleKey"
}

extension AuraJSON {
    var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    var arrayValue: [AuraJSON]? {
        if case .array(let value) = self { return value }
        return nil
    }
}

extension VersionedRecord {
    func value(_ name: String) -> AuraJSON? { fields[name]?.value }

    /// The record as one stable text (merge.md#stable-text), for hashing.
    public var stableText: String {
        var fieldsJSON: [String: AuraJSON] = [:]
        for (name, field) in fields {
            fieldsJSON[name] = .object(["value": field.value, "stamp": .string(field.stamp.text)])
        }
        return AuraJSON.object([
            "id": .string(id), "type": .string(type), "fields": .object(fieldsJSON),
            "deletedAt": deletedAt.map { .string($0.text) } ?? .null,
        ]).stableText
    }

    /// The latest stamp in the record.
    public var latestStamp: Stamp? {
        (fields.values.map(\.stamp) + [deletedAt].compactMap { $0 }).max()
    }
}

/// The Care Circle's choices (sync.md rule 3).
public struct CareCircleChoices: Sendable, Equatable {
    public var relayOn: Bool
    public var alertLocation: Bool
    public var namesInAlerts: Bool

    public init(relayOn: Bool = false, alertLocation: Bool = false, namesInAlerts: Bool = false) {
        self.relayOn = relayOn
        self.alertLocation = alertLocation
        self.namesInAlerts = namesInAlerts
    }

    public init(record: VersionedRecord?) {
        self.init(
            relayOn: record?.value("relayOn")?.boolValue ?? false,
            alertLocation: record?.value("alertLocation")?.boolValue ?? false,
            namesInAlerts: record?.value("namesInAlerts")?.boolValue ?? false)
    }

    public var fields: [String: AuraJSON] {
        [
            "relayOn": .bool(relayOn), "alertLocation": .bool(alertLocation),
            "namesInAlerts": .bool(namesInAlerts),
        ]
    }
}

/// A device of the Care Circle as its record says.
public struct CareCircleDevice: Sendable, Equatable, Identifiable {
    public enum Platform: String, Sendable, CaseIterable {
        case iphone, ipad, watch
    }

    public var id: String
    public var name: String
    public var platform: String
    public var agreementKey: Data
    public var signingKey: Data
    public var removed: Bool
    /// Person ids whose alerts it receives; `*` for everyone.
    public var follows: [String]
    public var alerts: Bool
    public var pushAddress: String?
    public var pushSecret: String?
    public var criticalAlerts: Bool
    public var addedBy: String

    public init(
        id: String, name: String, platform: String, agreementKey: Data, signingKey: Data,
        removed: Bool = false, follows: [String] = ["*"], alerts: Bool = true,
        pushAddress: String? = nil, pushSecret: String? = nil, criticalAlerts: Bool = false,
        addedBy: String
    ) {
        self.id = id
        self.name = name
        self.platform = platform
        self.agreementKey = agreementKey
        self.signingKey = signingKey
        self.removed = removed
        self.follows = follows
        self.alerts = alerts
        self.pushAddress = pushAddress
        self.pushSecret = pushSecret
        self.criticalAlerts = criticalAlerts
        self.addedBy = addedBy
    }

    /// Nil when the record lacks the keys a device needs.
    public init?(record: VersionedRecord) {
        guard record.type == CareCircleTypes.device, !record.isDeleted else { return nil }
        self.init(id: record.id, fields: record.fields.mapValues(\.value))
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let agreement = fields["agreementKey"]?.stringValue.flatMap(Base64URL.decode),
            let signing = fields["signingKey"]?.stringValue.flatMap(Base64URL.decode)
        else { return nil }
        self.init(
            id: id, name: fields["name"]?.stringValue ?? "",
            platform: fields["platform"]?.stringValue ?? "",
            agreementKey: agreement, signingKey: signing,
            removed: fields["state"]?.stringValue == "removed",
            follows: fields["follows"]?.arrayValue?.compactMap(\.stringValue) ?? ["*"],
            alerts: fields["alerts"]?.boolValue ?? true,
            pushAddress: fields["pushAddress"]?.stringValue,
            pushSecret: fields["pushSecret"]?.stringValue,
            criticalAlerts: fields["criticalAlerts"]?.boolValue ?? false,
            addedBy: fields["addedBy"]?.stringValue ?? "")
    }

    public var fields: [String: AuraJSON] {
        [
            "name": .string(name), "platform": .string(platform),
            "agreementKey": .string(Base64URL.encode(agreementKey)),
            "signingKey": .string(Base64URL.encode(signingKey)),
            "state": .string(removed ? "removed" : "active"),
            "follows": .array(follows.map { .string($0) }), "alerts": .bool(alerts),
            "pushAddress": pushAddress.map { .string($0) } ?? .null,
            "pushSecret": pushSecret.map { .string($0) } ?? .null,
            "criticalAlerts": .bool(criticalAlerts), "addedBy": .string(addedBy),
        ]
    }

    /// Whether this device receives alerts about a person.
    public func follows(person: String) -> Bool {
        alerts && !removed && (follows.contains("*") || follows.contains(person))
    }
}

/// An epoch's Care Circle key sealed to one device (sync.md rule 9).
public struct CareCircleKeyEnvelope: Sendable, Equatable {
    public static let info = "auratrack care circle key v1"

    public var epoch: Int
    public var deviceId: String
    public var sealed: SealedToDevice

    public var recordId: String { "\(epoch):\(deviceId)" }

    public static func aad(epoch: Int, deviceId: String) -> String {
        "careCircleKey:\(epoch):\(deviceId)"
    }

    public init(epoch: Int, deviceId: String, sealed: SealedToDevice) {
        self.epoch = epoch
        self.deviceId = deviceId
        self.sealed = sealed
    }

    public init?(record: VersionedRecord) {
        guard record.type == CareCircleTypes.key, !record.isDeleted,
            let epoch = record.value("epoch")?.intValue,
            let deviceId = record.value("deviceId")?.stringValue,
            let box = record.value("sealed")?.objectValue,
            let epk = box["epk"]?.stringValue, let iv = box["iv"]?.stringValue,
            let ct = box["ct"]?.stringValue
        else { return nil }
        self.init(
            epoch: epoch, deviceId: deviceId, sealed: SealedToDevice(epk: epk, iv: iv, ct: ct))
    }

    public var fields: [String: AuraJSON] {
        [
            "epoch": .int(epoch), "deviceId": .string(deviceId),
            "sealed": .object([
                "epk": .string(sealed.epk), "iv": .string(sealed.iv), "ct": .string(sealed.ct),
            ]),
        ]
    }

    public static func make(key: Data, epoch: Int, for device: CareCircleDevice) throws
        -> CareCircleKeyEnvelope
    {
        let sealed = try SyncCrypto.seal(
            key, to: device.agreementKey, info: info, aad: aad(epoch: epoch, deviceId: device.id))
        return CareCircleKeyEnvelope(epoch: epoch, deviceId: device.id, sealed: sealed)
    }

    public func open(privateKey: Data) throws -> Data {
        let key = try SyncCrypto.open(
            sealed, privateKey: privateKey, info: Self.info,
            aad: Self.aad(epoch: epoch, deviceId: deviceId))
        guard key.count == 32 else { throw SyncError.damaged }
        return key
    }
}
