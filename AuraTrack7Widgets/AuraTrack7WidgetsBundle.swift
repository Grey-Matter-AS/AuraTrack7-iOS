// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AppIntents
import AuraKit
import SwiftUI
import WidgetKit

@main
struct AuraTrack7WidgetsBundle: WidgetBundle {
    var body: some Widget {
        AuraStartRecordingControl()
        AuraStartLockScreenWidget()
        AuraRecordingLiveActivity()
        AuraLastSeizureWidget()
    }
}
