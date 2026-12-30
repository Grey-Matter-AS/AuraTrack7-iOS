// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// A choice in a Form: a full-width row with the name and the chosen value, both in the text
    /// colour, that opens a list of the choices. A menu picker's button is under 44 points and a
    /// navigation-link picker shows its value in grey, below 4.5:1; this row is neither.
    struct AuraChoiceRow<Value: Hashable>: View {
        let title: LocalizedStringKey
        @Binding var selection: Value
        let options: [(value: Value, name: String)]

        var body: some View {
            NavigationLink {
                AuraChoiceList(title: title, selection: $selection, options: options)
            } label: {
                AuraTimeRowLabel(
                    title: title,
                    value: options.first { $0.value == selection }?.name ?? "")
            }
        }
    }

    /// The choices, one tap to choose and go back.
    struct AuraChoiceList<Value: Hashable>: View {
        let title: LocalizedStringKey
        @Binding var selection: Value
        let options: [(value: Value, name: String)]
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            List {
                ForEach(options, id: \.value) { option in
                    Button {
                        selection = option.value
                        dismiss()
                    } label: {
                        HStack {
                            Text(verbatim: option.name)
                            Spacer(minLength: 8)
                            if option.value == selection {
                                Image(systemName: "checkmark").accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: AuraMetrics.minimumTarget)
                        .contentShape(Rectangle())
                    }
                    .tint(.primary)
                    .accessibilityAddTraits(option.value == selection ? .isSelected : [])
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// An action row's label in a List: the words may take as many lines as they need (a plain
    /// `Label` in a row is reported as text that may be clipped at larger sizes).
    struct AuraRowLabel: View {
        let title: LocalizedStringKey
        let systemImage: String
        var iconTint: Color?
        /// One width for every icon, as in the Settings app, so the titles and the lines between
        /// rows start at the same place whatever the symbol's own width.
        @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28

        var body: some View {
            // A stack, not a Label: the audit reports a Label's text in a row as text that may be
            // clipped. Full width and at least 44 points high, as AuraTimeRowLabel.
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(iconTint ?? Color.accentColor)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                Text(title)
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
            .frame(maxWidth: .infinity, minHeight: AuraMetrics.minimumTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
    }
#endif
