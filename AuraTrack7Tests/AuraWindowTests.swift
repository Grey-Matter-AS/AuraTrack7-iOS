// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation
import Testing

@testable import AuraKit

/// Several windows on iPad (N19 S4, X-202): each has its own place, all share one model and so
/// one recording. On the preview store with fake seizures only.
@MainActor
struct AuraWindowTests {
    @Test func twoWindowsCannotStartTwoRecordings() async throws {
        let app = await AuraAppModel.ready(seeded: true)
        let first = AuraWindowState()
        let second = AuraWindowState(tab: .history)
        // Start Timer in one window, then in the other (or from the menu bar in each).
        app.start()
        let session = try #require(app.controller?.session)
        app.start()
        #expect(app.controller?.session?.seizureId == session.seizureId)
        #expect(app.controller?.events.count == 1)
        #expect(app.isRecording)
        // Both windows read the same recording: there is one model.
        #expect(first.tab == .home)
        #expect(second.tab == .history)
        app.controller?.send(.cancel)
        #expect(app.isRecording == false)
    }

    @Test func eachWindowKeepsItsOwnPlace() {
        let first = AuraWindowState()
        let second = AuraWindowState()
        first.tab = .history
        first.historyFilters = History.Filters(needsDetails: true)
        first.historyPage = 3
        #expect(second.tab == .home)
        #expect(second.historyFilters.needsDetails == false)
        #expect(second.historyPage == 1)
    }

    @Test func aRequestIsTakenByOneWindowOnly() async {
        let app = await AuraAppModel.ready(seeded: false)
        app.requestWindow(.tab(.medications))
        let first = AuraWindowState()
        let second = AuraWindowState()
        // What the main view does: the first window to see the requests takes them all.
        for window in [first, second] {
            let requests = app.windowRequests
            app.windowRequests = []
            for request in requests { window.take(request, model: app) }
        }
        #expect(first.tab == .medications)
        #expect(second.tab == .home)
    }

    @Test func theWizardIsNotOpenedOverARecording() async {
        let app = await AuraAppModel.ready(seeded: false)
        app.start()
        let window = AuraWindowState()
        window.take(.setUp(.first), model: app)
        #expect(window.setUp == nil)
        app.controller?.send(.cancel)
    }

    @Test func previousAndNextMoveThroughTheListedSeizures() async throws {
        let app = await AuraAppModel.ready(seeded: true)
        let window = AuraWindowState()
        let ids = app.historyEntries.map(\.id)
        #expect(ids.count == 3)
        // With none chosen, Next chooses the first (the newest).
        window.step(1, in: app)
        #expect(window.historySelected == ids[0])
        #expect(window.tab == .history)
        window.step(1, in: app)
        #expect(window.historySelected == ids[1])
        window.step(1, in: app)
        window.step(1, in: app)
        // It stops at the end, never wraps.
        #expect(window.historySelected == ids[2])
        #expect(window.canStep(1, in: app) == false)
        window.step(-1, in: app)
        #expect(window.historySelected == ids[1])
        #expect(window.canStep(-1, in: app))
    }

    @Test func theMenuDoesNotOpenSheetsOverARecording() async {
        let app = await AuraAppModel.ready(seeded: false)
        let window = AuraWindowState(tab: .history)
        window.logPastSeizure(model: app)
        #expect(window.showLogPast)
        #expect(window.tab == .home)
        window.showLogPast = false
        app.start()
        window.logPastSeizure(model: app)
        window.addBetweenNote(model: app)
        #expect(window.showLogPast == false)
        #expect(window.showBetweenNote == false)
        app.controller?.send(.cancel)
    }
}
