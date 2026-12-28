// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

@testable import AuraKit

/// Every permission is asked in the set-up wizard and can be allowed later in Settings, both drawn
/// from `AuraPermission`. This test reads the app's Info.plist from the sources and fails when a
/// usage reason has no entry in the list, or an entry has no reason, so the wizard cannot fall
/// behind the app.
@Suite("Permissions")
struct AuraPermissionTests {
    private static let infoPlist = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("AuraTrack7/Info.plist")

    private static func plist() throws -> [String: Any] {
        let data = try Data(contentsOf: infoPlist)
        let object = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(object as? [String: Any])
    }

    @Test("every permission's reason is in Info.plist and not empty")
    func everyEntryHasItsReason() throws {
        let plist = try Self.plist()
        for permission in AuraPermission.allCases {
            guard let key = permission.usageKey else { continue }
            let reason = plist[key] as? String ?? ""
            #expect(!reason.isEmpty, "\(permission.rawValue): \(key) is missing in Info.plist")
        }
    }

    @Test("every usage reason in Info.plist is a permission on the Permissions page")
    func everyReasonIsListed() throws {
        let listed = Set(AuraPermission.allCases.compactMap(\.usageKey))
        let inPlist = try Self.plist().keys.filter { $0.hasSuffix("UsageDescription") }
        #expect(!inPlist.isEmpty)
        for key in inPlist {
            #expect(listed.contains(key), "\(key) has no entry in AuraPermission")
        }
    }
}
