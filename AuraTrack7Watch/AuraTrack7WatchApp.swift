// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AppIntents
import AuraKit
import SwiftUI

/// The Watch app (N9 part 1): a standalone seizure timer by the same rules as the iPhone; each
/// recording goes to the iPhone and is saved there.
@main
struct AuraTrack7WatchApp: App {
    init() {
        // The Watch control starts the timer here, in the app (N9).
        AuraWatchControlLink.connect()
    }

    var body: some Scene {
        WindowGroup {
            AuraWatchRecordingView()
        }
    }
}

/// Siri on the Watch: four phrases, nothing donated (X-116).
struct AuraTrack7WatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: WatchStartRecordingIntent(),
            phrases: ["Start a seizure recording in \(.applicationName)"],
            shortTitle: "Start Timer", systemImageName: "timer")
        AppShortcut(
            intent: WatchEndAuraIntent(), phrases: ["End the aura in \(.applicationName)"],
            shortTitle: "End Aura", systemImageName: "circle.lefthalf.filled")
        AppShortcut(
            intent: WatchEndSeizureIntent(), phrases: ["End the seizure in \(.applicationName)"],
            shortTitle: "End Seizure", systemImageName: "stop.circle")
        AppShortcut(
            intent: WatchBackToUsualSelfIntent(),
            phrases: ["Back to usual self in \(.applicationName)"],
            shortTitle: "Back to Usual Self", systemImageName: "checkmark.circle")
    }
}
