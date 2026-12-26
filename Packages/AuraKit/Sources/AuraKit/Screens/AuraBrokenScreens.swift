// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if DEBUG && os(iOS)
    import SwiftUI

    /// Deliberately broken screens. The layout audit must flag both; if it ever stops doing so,
    /// the audit itself is broken (the self-test of N3). Debug builds only.
    struct AuraBrokenOverlapView: View {
        var body: some View {
            ZStack {
                Text("First line of text that is long enough")
                    .accessibilityIdentifier("broken.first")
                Text("Second line placed on top of it")
                    .offset(x: 12, y: 8)
                    .accessibilityIdentifier("broken.second")
            }
        }
    }

    struct AuraBrokenSmallTargetView: View {
        var body: some View {
            Button("x") {}
                .frame(width: 18, height: 18)
                .accessibilityIdentifier("broken.small")
        }
    }
#endif
