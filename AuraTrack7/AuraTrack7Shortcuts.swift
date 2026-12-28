// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AppIntents
import AuraKit

/// Siri and Shortcuts: start recording, and the three phases hands-free (D-26, X-116). The
/// phases go to the running recording (the app's own, or the one started from the Lock Screen).
/// Nothing is donated (X-105).
struct AuraTrack7Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSeizureRecordingIntent(),
            phrases: ["Start a seizure recording in \(.applicationName)"],
            shortTitle: "Start Timer", systemImageName: "timer")
        AppShortcut(
            intent: EndAuraIntent(), phrases: ["End the aura in \(.applicationName)"],
            shortTitle: "End Aura", systemImageName: "circle.lefthalf.filled")
        AppShortcut(
            intent: EndSeizureIntent(), phrases: ["End the seizure in \(.applicationName)"],
            shortTitle: "End Seizure", systemImageName: "stop.circle")
        AppShortcut(
            intent: BackToNormalIntent(), phrases: ["Back to usual self in \(.applicationName)"],
            shortTitle: "Back to Usual Self", systemImageName: "checkmark.circle")
    }
}
