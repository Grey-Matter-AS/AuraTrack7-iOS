// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CryptoKit
import Foundation
import Security

/// Where the device key lives. On Apple devices it is the Keychain, this device only, available
/// after the first unlock; it is not wrapped by a PIN. The app lock decides when data is shown
/// (docs/spec/crypto.md#device-key-and-recovery-kit, decision K1).
public protocol DeviceKeyProvider: Sendable {
    /// The device key; made on first use.
    func loadOrCreate() throws -> SymmetricKey
}

public enum DeviceKeyError: Error, Sendable, Equatable {
    case keychain(Int32)
    case unreadable
}

/// The device key in the Keychain.
public struct KeychainDeviceKey: DeviceKeyProvider {
    private let service: String
    private let account: String

    public init(
        service: String = "eu.greymatter.auratrack7.devicekey", account: String = "device-key"
    ) {
        self.service = service
        self.account = account
    }

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    public func loadOrCreate() throws -> SymmetricKey {
        var read = query
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(read as CFDictionary, &item)
        if status == errSecSuccess {
            guard let data = item as? Data, data.count == 32 else {
                throw DeviceKeyError.unreadable
            }
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound else { throw DeviceKeyError.keychain(status) }
        let key = SymmetricKey(size: .bits256)
        var add = query
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(add as CFDictionary, nil)
        guard added == errSecSuccess else { throw DeviceKeyError.keychain(added) }
        return key
    }
}

/// A key held in memory, for tests and previews.
public struct MemoryDeviceKey: DeviceKeyProvider {
    private let key: SymmetricKey

    public init(key: SymmetricKey = SymmetricKey(size: .bits256)) { self.key = key }

    public func loadOrCreate() throws -> SymmetricKey { key }
}
