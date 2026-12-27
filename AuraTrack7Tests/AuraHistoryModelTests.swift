// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraStore
import Foundation
import Testing

@testable import AuraKit

/// History on the app model (N10): what it lists, names and counts, and deleting. On the preview
/// store with fake seizures only.
@MainActor
struct AuraHistoryModelTests {
    private func model(seeded: Bool = true) async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: seeded)
        for _ in 0..<300 where app.patientId.isEmpty || (seeded && app.historyEntries.count < 3) {
            try await Task.sleep(for: .milliseconds(10))
        }
        return app
    }

    @Test func historyListsTheSeizuresNewestFirst() async throws {
        let app = try await model()
        #expect(app.historyEntries.count == 3)
        let starts = app.historyEntries.map(\.startMs)
        #expect(starts == starts.sorted(by: >))
        #expect(app.seizuresNotShown == 0)
    }

    @Test func aSeizureWithoutAKindIsCalledTypeNotSet() async throws {
        let app = try await model()
        let first = try #require(app.historyEntries.first)
        #expect(app.name(of: first.id) == "Type Not Set")
        #expect(first.needsDetails)
    }

    @Test func aProfileNamesTheSeizureAndBecomesAKind() async throws {
        let app = try await model(seeded: false)
        let id = try #require(await app.seedEditorPreview())
        let editor = try #require(await app.editor(for: id))
        await editor.load()
        let profile = try #require(await app.profiles().first)
        editor.draft.profile = ProfileSnapshot(id: profile.id, name: profile.name)
        #expect(await editor.save())
        await app.refresh()
        #expect(app.name(of: id) == profile.name)
        #expect(app.kinds.map(\.key) == ["profile:\(profile.id)"])
    }

    @Test func deletingASeizureLeavesATombstoneAndTheListShrinks() async throws {
        let app = try await model()
        let id = try #require(app.historyEntries.first?.id)
        #expect(await app.deleteSeizure(id))
        #expect(app.historyEntries.count == 2)
        #expect(app.seizures[id] == nil)
        // A second delete of the same seizure is refused, never a crash.
        #expect(await app.deleteSeizure(id) == false)
    }

    @Test func theFiltersAndThePageStayOnTheModel() async throws {
        let app = try await model()
        app.historyFilters = History.Filters(needsDetails: true)
        app.historyPage = 2
        app.historyView = .trend
        // Nothing resets them: they are kept while the app runs.
        await app.refresh()
        #expect(app.historyFilters.needsDetails)
        #expect(app.historyPage == 2)
        #expect(app.historyView == .trend)
    }

    @Test func aSeizureThisVersionCannotReadIsCountedNotShown() async throws {
        let app = try await model()
        // A seizure record without a start (a shape from a newer version): kept, counted.
        let store = try #require(app.recordStore)
        _ = try await store.create(
            type: SeizureRecord.type, values: ["patientId": .string(app.patientId)])
        await app.refresh()
        #expect(app.seizuresNotShown == 1)
        #expect(app.historyEntries.count == 3)
    }

    @Test func thePageSizeStaysWithinFiveAndAHundred() {
        #expect(History.pageSizes == 5...100)
        #expect(History.defaultPageSize == 20)
    }

    @Test func theWidgetShowsOnlyWhenAndHowLong() throws {
        let entry = History.Entry(
            id: "x", startMs: 1_800_000_000_000, status: "complete", kindKey: "profile:p1",
            seizureLengthSec: 95)
        let snapshot = AuraWidgetSnapshot(entry: entry)
        let json = try #require(
            String(data: try JSONEncoder().encode(snapshot), encoding: .utf8))
        // No kind, no name, no notes: only the three values.
        #expect(!json.contains("profile"))
        #expect(snapshot.lengthText == "1:35")
        #expect(
            AuraWidgetSnapshot(startMs: 0, seizureLengthSec: nil, isEmergencyStop: true)
                .lengthText == "12:00+")
    }
}
