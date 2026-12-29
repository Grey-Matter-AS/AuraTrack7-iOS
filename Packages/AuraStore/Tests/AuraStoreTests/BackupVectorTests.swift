// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraVectors
import Foundation
import Testing

@testable import AuraStore

/// backup.json: the automatic backup's file names, when it is due and which files it removes
/// (docs/spec/backup.md#automatic-backup).
struct BackupVectorTests {
    private static func cases() -> [VectorCase] {
        (try? VectorLibrary.load(area: "backup"))?.cases ?? []
    }

    @Test func theFileHasItsCases() { #expect(Self.cases().count == 18) }

    @Test(arguments: Self.cases())
    func vector(_ item: VectorCase) {
        let i = item.input
        let e = item.expected
        switch i["op"]?.stringValue {
        case "fileName":
            #expect(
                AutoBackup.fileName(day: i["day"]?.stringValue ?? "") == e["fileName"]?.stringValue,
                "\(item.id)")
        case "isOurs":
            #expect(
                AutoBackup.isOurs(i["name"]?.stringValue ?? "") == e["ours"]?.boolValue,
                "\(item.id)")
        case "isDue":
            let due = AutoBackup.isDue(
                nowMs: Int64(i["nowMs"]?.intValue ?? 0), lastMs: Int64(i["lastMs"]?.intValue ?? 0),
                intervalDays: i["intervalDays"]?.intValue ?? 0)
            #expect(due == e["due"]?.boolValue, "\(item.id)")
        case "toRemove":
            let names = (i["names"]?.arrayValue ?? []).compactMap(\.stringValue)
            let expected = (e["remove"]?.arrayValue ?? []).compactMap(\.stringValue)
            #expect(
                AutoBackup.toRemove(names, keep: i["keep"]?.intValue ?? 0) == expected, "\(item.id)"
            )
        default:
            Issue.record("unknown op in \(item.id)")
        }
    }
}
