// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// The four phases of a seizure (data-model.md). The codes are what is stored.
public enum AuraPhase: String, CaseIterable, Sendable, Identifiable {
    case prodrome, aura, seizure, recovery

    public var id: String { rawValue }

    /// The dot beside the name. System colours, which adapt to light and dark. The meaning is in
    /// the words; the colour only helps, so the name is drawn in the normal text colour.
    public var color: Color {
        switch self {
        case .prodrome: .purple
        case .aura: .orange
        case .seizure: .red
        case .recovery: .blue
        }
    }

    /// A placeholder English name until the screen strings are brought in (N4 onwards).
    var title: LocalizedStringKey {
        switch self {
        case .prodrome: "Warning Signs"
        case .aura: "Aura"
        case .seizure: "Seizure"
        case .recovery: "Recovery"
        }
    }
}

/// A phase name with a coloured dot: the system's own `Label` with a custom icon.
public struct AuraPhaseBadge: View {
    private let phase: AuraPhase

    public init(_ phase: AuraPhase) { self.phase = phase }

    public var body: some View {
        HStack(spacing: 6) {
            // The dot is decoration; the audit element is the name alone, in the text colour.
            Image(systemName: "circle.fill").foregroundStyle(phase.color).accessibilityHidden(true)
            Text(phase.title)
        }
        .font(.body.weight(.semibold))
    }
}
