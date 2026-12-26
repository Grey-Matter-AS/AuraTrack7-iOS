// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// The big round button of the Home and recording screens. It is the system's own button in the
/// Liquid Glass prominent style with the circle border shape, in the app's accent colour; only the
/// caption underneath is ours (iOS has no round button with a caption). Pass a system colour as
/// `tint` only where colour carries meaning. The caption is text beside the button, so VoiceOver
/// reads the title from the button and then the caption.
public struct AuraRoundButton: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let tint: Color?
    private let action: () -> Void

    public init(
        _ title: LocalizedStringKey, systemImage: String, tint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                Image(systemName: systemImage)
                    .font(.title.weight(.semibold))
                    .padding(8)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .controlSize(.extraLarge)
            .tint(tint)
            .accessibilityLabel(Text(title))

            Text(title)
                .font(.callout.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}
