// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraBodyModel
import AuraKit
import SwiftUI
import UIKit

/// Refuses third-party keyboards: what a person types about their health never goes to a keyboard
/// extension (ROADMAP A3).
final class AuraAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        shouldAllowExtensionPointIdentifier extensionPointIdentifier: UIApplication
            .ExtensionPointIdentifier
    ) -> Bool {
        extensionPointIdentifier != .keyboard
    }

    /// A push token for alerts through the relay (N17); nothing is asked for until the Care Circle
    /// turns the relay on and a relay exists.
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in await AuraAppModel.current?.pushTokenArrived(deviceToken) }
    }
}

@main
struct AuraTrack7App: App {
    @UIApplicationDelegateAdaptor(AuraAppDelegate.self) private var delegate
    @State private var model: AuraAppModel

    init() {
        let model = AuraAppModel.live()
        _model = State(initialValue: model)
        // Before launch ends, so a dose reminder's Taken reaches the app even when it was closed.
        AuraNotificationDelegate.shared.install(model: model)
        // Before launch ends too: the night-time automatic backup (N15).
        AuraAutoBackupTask.register()
        // And the Care Circle's background sync (N16).
        AuraSyncTask.register()
    }

    var body: some Scene {
        // Several windows on iPad (N19 S4): they share this one model, so one recording.
        WindowGroup(id: AuraCommands.windowId) {
            AuraProtectedView(recordingActive: model.isRecording) {
                AuraRootView(model: model)
            }
            // The 3D body figures live only in the iPhone and iPad app, never the Watch or widgets.
            .environment(\.auraBodyFigures, AuraBodyModel.figures)
        }
        // The menu bar and keyboard shortcuts (X-203).
        .commands { AuraCommands(model: model) }
    }
}
