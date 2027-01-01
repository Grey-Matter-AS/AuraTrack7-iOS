// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// A label whose words take as many lines as they need, the icon beside the first line. The
/// system's own label style in a list row is reported by the accessibility audit as text that may
/// be clipped at larger sizes; this one never cuts the words short.
struct AuraWrappingLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            configuration.icon
            configuration.title
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension LabelStyle where Self == AuraWrappingLabelStyle {
    /// Words on as many lines as they need (AuraWrappingLabelStyle).
    static var auraWrapping: AuraWrappingLabelStyle { AuraWrappingLabelStyle() }
}
