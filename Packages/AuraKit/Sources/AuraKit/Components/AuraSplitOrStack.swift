// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// The device kind (N19): the iPad layouts (sidebar pages, splits, two columns, readable
    /// widths, the editor beside History, the plan beside the timer) are for iPad only, also when a
    /// large iPhone held sideways reports a regular width. The iPhone keeps its own layout (your
    /// decision, 2027-01-01).
    enum AuraDevice {
        @MainActor static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    }

    /// What the right-hand column of a split shows: a page, known by an id so the row that
    /// opened it is marked as chosen.
    struct AuraSplitDetail: Identifiable {
        let id: String
        let view: AnyView

        /// Opens `destination` in the split's right-hand column when there is one (an Add button
        /// in the list, say); otherwise runs `elsewhere`, which pushes it as on iPhone.
        @MainActor static func open<Destination: View>(
            in split: Binding<AuraSplitDetail?>?, id: String, elsewhere: () -> Void,
            @ViewBuilder _ destination: () -> Destination
        ) {
            if let split {
                split.wrappedValue = AuraSplitDetail(id: id, view: AnyView(destination()))
            } else {
                elsewhere()
            }
        }
    }

    extension EnvironmentValues {
        /// Inside a split's list: where its links put what they open. Absent anywhere else.
        @Entry var auraSplitDetail: Binding<AuraSplitDetail?>? = nil
    }

    /// A list and what is chosen in it (N19): side by side at regular width (iPad, a wide window),
    /// one after the other at compact width (iPhone, a narrow window). Rows made with
    /// `AuraSplitLink` open in the right-hand column when there is room; until one is chosen it
    /// shows `placeholder`. The chosen page is kept as state (as History does), not left to how
    /// links behave across columns.
    struct AuraSplitOrStack<Primary: View, Placeholder: View>: View {
        @Environment(\.horizontalSizeClass) private var sizeClass
        @State private var detail: AuraSplitDetail?
        @ViewBuilder let list: () -> Primary
        @ViewBuilder let placeholder: () -> Placeholder

        /// The detail column's path: the chosen page, or nothing. A page that closes empties it.
        private var chosenPath: Binding<[String]> {
            Binding(
                get: { detail.map { [$0.id] } ?? [] },
                set: { if $0.isEmpty { detail = nil } }
            )
        }

        var body: some View {
            if AuraDevice.isPad && sizeClass == .regular {
                // The tab view's sidebar button is the only one, so the split's own is removed.
                NavigationSplitView {
                    list()
                        .environment(\.auraSplitDetail, $detail)
                        .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 440)
                        .toolbar(removing: .sidebarToggle)
                } detail: {
                    // The chosen page sits one step above the hint, so a page that closes itself
                    // (Save, Delete, Cancel) goes back to the hint, as it would on iPhone. Links
                    // inside it go on within this column; choosing another row starts afresh.
                    NavigationStack(path: chosenPath) {
                        placeholder()
                            .navigationDestination(for: String.self) { id in
                                if let detail, detail.id == id {
                                    detail.view.navigationBarBackButtonHidden()
                                }
                            }
                    }
                    // Every page opened here, and those it leads to, at a readable width.
                    .auraReadableWidth()
                    .id(detail?.id)
                }
                // Side by side, as History: in an iPad mini's portrait the automatic style lays
                // the list over the page, covering the form being filled in (found in N19b).
                .navigationSplitViewStyle(.balanced)
            } else {
                NavigationStack { list() }
            }
        }
    }

    /// A row of a list that may sit in a split (N19): in a split it opens its page in the
    /// right-hand column and shows as chosen; anywhere else it is an ordinary navigation link.
    struct AuraSplitLink<Destination: View, Label: View>: View {
        @Environment(\.auraSplitDetail) private var splitDetail
        let id: String
        @ViewBuilder let destination: () -> Destination
        @ViewBuilder let label: () -> Label

        var body: some View {
            if let splitDetail {
                let chosen = splitDetail.wrappedValue?.id == id
                Button {
                    splitDetail.wrappedValue = AuraSplitDetail(id: id, view: AnyView(destination()))
                } label: {
                    HStack {
                        label()
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.secondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(chosen ? Color.accentColor.opacity(0.18) : nil)
                .accessibilityAddTraits(chosen ? [.isSelected] : [])
            } else {
                NavigationLink(destination: destination, label: label)
            }
        }
    }

    /// What the right-hand column shows before anything is chosen.
    struct AuraChooseHint: View {
        let title: LocalizedStringKey
        let systemImage: String

        var body: some View {
            ContentUnavailableView(title, systemImage: systemImage)
        }
    }

    /// A readable width for forms, lists and text on a large screen (N19): the content is centred
    /// and at most `maxWidth` wide, while the page's background still fills the screen. It adds
    /// to the safe area on both sides, so the system's own margins stay and a narrow column is
    /// left as it is. It suits `Form`, `List` and `ScrollView` alike.
    struct AuraReadableWidth: ViewModifier {
        var maxWidth: CGFloat = 720
        @State private var width: CGFloat = 0

        func body(content: Content) -> some View {
            content
                .safeAreaPadding(.horizontal, AuraDevice.isPad ? max(0, (width - maxWidth) / 2) : 0)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.width
                } action: {
                    width = $0
                }
        }
    }

    extension View {
        /// Keeps a form or text at a readable width on iPad; no change on iPhone.
        func auraReadableWidth(_ maxWidth: CGFloat = 720) -> some View {
            modifier(AuraReadableWidth(maxWidth: maxWidth))
        }
    }
#endif
