// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CryptoKit
import Foundation
import Security
import Testing

@testable import AuraStore

struct DeviceKeyTests {
    @Test func theKeychainKeyIsMadeOnceAndReadBack() throws {
        let service = "eu.greymatter.auratrack7.test-\(UUID().uuidString)"
        defer {
            SecItemDelete(
                [kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary)
        }
        let provider = KeychainDeviceKey(service: service)
        let first = try provider.loadOrCreate().withUnsafeBytes { Data($0) }
        let second = try provider.loadOrCreate().withUnsafeBytes { Data($0) }
        #expect(first.count == 32)
        #expect(first == second)
    }
}
