// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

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
}

@main
struct AuraTrack7App: App {
    @UIApplicationDelegateAdaptor(AuraAppDelegate.self) private var delegate
    @State private var model = AuraAppModel.live()

    var body: some Scene {
        WindowGroup {
            AuraProtectedView(recordingActive: model.isRecording) {
                AuraRootView(model: model)
            }
        }
    }
}
