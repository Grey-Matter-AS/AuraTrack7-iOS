// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// The AuraTrack7 brand, centred: the hornbill mark and the name in heavy, widely spaced capitals,
/// with a thick amber line under "ATR" (docs/brand, as the PWA's top bar). One line, never
/// hyphenated. VoiceOver reads it once, as "AuraTrack7".
public struct AuraWordmark: View {
    /// The size of the name; the mark is drawn a little taller than the letters.
    let font: Font
    let markSize: CGFloat
    @ScaledMetric private var scale: CGFloat = 1

    public init(font: Font = .title3, markSize: CGFloat = 36) {
        self.font = font
        self.markSize = markSize
    }

    /// Deep amber, 3:1 or more against the page in both themes (tokens.css --amber-solid in
    /// light, --warning-border in dark).
    static let amber = Color.aura(light: 0xD97706, dark: 0xF59E0B)

    public var body: some View {
        HStack(spacing: 10) {
            mark
            name
        }
        // A logo: it grows with the text size up to xxxLarge and no further, so the name stays
        // on one line on the narrowest iPhone. Larger sizes read it in VoiceOver or the Large
        // Content Viewer.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .fixedSize()
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: AuraBrand.displayName))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(AuraBrand.titleIdentifier)
    }

    private var mark: some View {
        Image("LogoMark", bundle: .module)
            .resizable()
            .scaledToFit()
            .frame(width: markSize * scale, height: markSize * scale)
            .accessibilityHidden(true)
    }

    /// "AUR", "ATR" over the amber line, "ACK7". Three texts side by side, so the line can be
    /// thicker than an underline; the spacing after each letter is the same as in one text.
    private var name: some View {
        HStack(spacing: 0) {
            part("AUR")
            part("ATR")
                .overlay(alignment: .bottom) {
                    Capsule()
                        .fill(Self.amber)
                        .frame(height: 4 * scale)
                        // The letter spacing after "R" is not under the line.
                        .padding(.trailing, 4)
                        .offset(y: 3 * scale)
                }
            part("ACK7")
        }
        .accessibilityHidden(true)
    }

    private func part(_ letters: String) -> some View {
        Text(verbatim: letters)
            .font(font.weight(.black))
            .tracking(4)
            .foregroundStyle(.primary)
        // One line by `fixedSize()` above: never cut short, so no line limit (the audit reads a
        // limit as text that may be clipped).
    }
}

#Preview("Wordmark") {
    VStack(spacing: 32) {
        AuraWordmark()
        AuraWordmark(font: .headline, markSize: 28)
    }
    .padding()
}
