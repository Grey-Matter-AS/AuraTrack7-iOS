// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI
import WidgetKit

@main
struct AuraTrack7WatchWidgetsBundle: WidgetBundle {
    var body: some Widget {
        AuraTrack7WatchWidgets()
        #if AURA_WATCH_CONTROL_LINKED
            AuraTrack7WatchWidgetsControl()
        #endif
    }
}
