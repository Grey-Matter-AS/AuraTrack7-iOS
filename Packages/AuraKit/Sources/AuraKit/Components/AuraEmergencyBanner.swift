// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// The red tone of the emergency screen: a heading and a line on a red panel in the system red.
/// The wording is the caller's; this only sets the look.
public struct AuraEmergencyBanner: View {
    private let title: LocalizedStringKey
    private let message: LocalizedStringKey

    public init(title: LocalizedStringKey, message: LocalizedStringKey) {
        self.title = title
        self.message = message
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        // The system red darkened: white text on the plain system red is under 4.5:1
        .background(Color.red.mix(with: .black, by: 0.3), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
