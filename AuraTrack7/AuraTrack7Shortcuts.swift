// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AppIntents
import AuraKit

/// Siri and Shortcuts: one phrase, start recording only. It donates nothing (X-105).
struct AuraTrack7Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSeizureRecordingIntent(),
            phrases: ["Start a seizure recording in \(.applicationName)"],
            shortTitle: "Start Timer", systemImageName: "timer")
    }
}
