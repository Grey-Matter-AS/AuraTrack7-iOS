// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// The first screen's content, shared by the iPhone/iPad app and the Watch app.
/// A placeholder until Home is built in N6: it records nothing and offers no actions.
public struct AuraTitleView: View {
    public init() {}

    public var body: some View {
        VStack(spacing: 8) {
            AuraWordmark(font: .headline, markSize: 44)
            Text("Seizure tracking for the Care Circle")
                .font(.subheadline)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

#Preview {
    AuraTitleView()
}
