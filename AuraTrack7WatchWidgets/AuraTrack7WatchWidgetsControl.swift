// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

// The control needs only the small AuraWatchControl library (its intent), not AuraKit.
#if AURA_WATCH_CONTROL_LINKED
    import AppIntents
    import AuraWatchControl
    import SwiftUI
    import WidgetKit

    /// A control for Control Centre, the Smart Stack and the Action Button (N9): starts the seizure
    /// timer on the Watch.
    struct AuraTrack7WatchWidgetsControl: ControlWidget {
        var body: some ControlWidgetConfiguration {
            StaticControlConfiguration(kind: "eu.greymatter.auratrack7.watch.start") {
                ControlWidgetButton(action: WatchOpenAndStartIntent()) {
                    Label("Start Seizure Timer", systemImage: "timer")
                        .controlWidgetActionHint("Start the Seizure Timer")
                }
            }
            .displayName("Seizure Timer")
            .description("Starts a seizure recording on this Apple Watch.")
        }
    }

    /// Tells the system where the control's intent is.
    struct AuraWatchWidgetsIntents: AppIntentsPackage {
        static var includedPackages: [any AppIntentsPackage.Type] { [AuraWatchControlPackage.self] }
    }
#endif
