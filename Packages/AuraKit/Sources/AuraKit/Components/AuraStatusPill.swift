// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// A status beside its words: "Missed", "Taken", "Due Later", "On", "Not Asked Yet". The words
/// carry the meaning and stay in the normal text colour (4.5:1 in both themes); a symbol in the
/// system's meaning colour only helps, the way Apple's own apps show a state. System colours follow
/// dark mode and Increase Contrast by themselves. (Once a capsule, hence the name.)
public struct AuraStatusPill: View {
    /// What the status means.
    public enum Tone: Sendable, CaseIterable {
        /// Something went wrong or was not done: red.
        case error
        /// Done, allowed, fine: green.
        case ok
        /// Nothing to act on: blue.
        case neutral
        /// Not known yet, or needs a look: orange.
        case indeterminate

        var color: Color {
            switch self {
            case .error: .red
            case .ok: .green
            case .neutral: .blue
            case .indeterminate: .orange
            }
        }

        var systemImage: String {
            switch self {
            case .error: "xmark.circle.fill"
            case .ok: "checkmark.circle.fill"
            case .neutral: "clock"
            case .indeterminate: "exclamationmark.circle.fill"
            }
        }
    }

    private let text: Text
    private let tone: Tone

    public init(_ title: LocalizedStringKey, tone: Tone) {
        self.text = Text(title)
        self.tone = tone
    }

    public init(verbatim title: String, tone: Tone) {
        self.text = Text(verbatim: title)
        self.tone = tone
    }

    public var body: some View {
        // A stack, not a Label, as AuraRowLabel: the audit reads a Label's text in a row as text
        // that may be clipped.
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: tone.systemImage)
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            text.foregroundStyle(Color.primary)
        }
        .font(.callout.weight(.medium))
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension Color {
    /// The fill behind white text on a call or start button: tokens.css --text-danger in light,
    /// --danger in dark. White on it reads at 4.5:1 or more; on the system red it does not.
    static let auraDanger = Color.aura(light: 0xB91C1C, dark: 0xDC2626)

    /// A colour with a shade per theme, from hex values (the shared tokens are written in hex).
    static func aura(light: UInt32, dark: UInt32) -> Color {
        #if os(iOS)
            Color(
                uiColor: UIColor { traits in
                    traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
                })
        #else
            // The Watch is always dark.
            Color(UIColor(hex: dark))
        #endif
    }
}

extension UIColor {
    fileprivate convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

#Preview("Status pills") {
    VStack(alignment: .leading, spacing: 12) {
        AuraStatusPill("Missed", tone: .error)
        AuraStatusPill("Taken", tone: .ok)
        AuraStatusPill("Due Later", tone: .neutral)
        AuraStatusPill("Not Asked Yet", tone: .indeterminate)
    }
    .padding()
}
