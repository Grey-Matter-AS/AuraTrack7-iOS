// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

@testable import AuraKit

@MainActor
extension AuraAppModel {
    /// A preview model whose setting up has ended: its first person, the first load and any fake
    /// records are in place, so nothing lands after the test's own changes. Waiting on the task
    /// itself (not polling for a sign of it) keeps tests steady on a busy machine. `at` fixes the
    /// clock for tests that depend on the time of day.
    static func ready(
        seeded: Bool = false, firstLaunch: Bool = false, at start: Date? = nil
    ) async -> AuraAppModel {
        let app = preview(seeded: seeded, firstLaunch: firstLaunch, at: start)
        await app.previewSetUp?.value
        return app
    }
}

extension Date {
    /// Today at the given hour on this Mac's calendar: a time of day a test can rely on.
    static func today(at hour: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
    }
}
