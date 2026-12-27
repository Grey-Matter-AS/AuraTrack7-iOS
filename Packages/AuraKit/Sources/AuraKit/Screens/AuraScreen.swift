// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// Which screen the app opens. Normally the title screen. In a debug build the audit can ask for
    /// another with the launch argument `-aura-screen <name>`; a release build ignores it.
    public enum AuraScreen: String, Sendable {
        case title
        case live
        case home
        case recording
        case recordingAlert = "recording-alert"
        case kitchenSink = "kitchen-sink"
        case editorTimeline = "editor-timeline"
        case editorClassification = "editor-classification"
        case editorNotes = "editor-notes"
        case seizureDetail = "seizure-detail"
        case logPast = "log-past"
        #if DEBUG
            case brokenOverlap = "broken-overlap"
            case brokenSmallTarget = "broken-small-target"
        #endif

        public static let launchArgument = "-aura-screen"

        /// The screen named in the launch arguments, or the title screen.
        public static func requested(in arguments: [String] = ProcessInfo.processInfo.arguments)
            -> AuraScreen
        {
            #if DEBUG
                if let index = arguments.firstIndex(of: launchArgument),
                    index + 1 < arguments.count,
                    let screen = AuraScreen(rawValue: arguments[index + 1])
                {
                    return screen
                }
            #endif
            return .live
        }
    }

    /// The editor or the detail screen on a fake seizure, for the audit.
    struct AuraEditorAuditScreen: View {
        let tab: AuraSeizureEditorView.Tab?
        @State private var model = AuraAppModel.preview(seeded: false)
        @State private var editor: AuraEditorModel?
        @State private var seizureId: String?

        var body: some View {
            Group {
                if let tab, let editor {
                    AuraSeizureEditorView(model: editor, onFinished: {}, tab: tab)
                } else if tab == nil, let seizureId {
                    NavigationStack {
                        AuraSeizureDetailView(model: model, seizureId: seizureId, onEdit: { _ in })
                    }
                } else {
                    ProgressView()
                }
            }
            .task {
                // The preview model loads itself; wait for its patient, then seed.
                while model.patientId.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
                guard let id = await model.seedEditorPreview() else { return }
                seizureId = id
                editor = await model.editor(for: id)
            }
        }
    }

    /// The root view of the iPhone and iPad app.
    public struct AuraRootView: View {
        private let screen: AuraScreen

        private let model: AuraAppModel?

        /// `model` is the app's own; the audit's screens make their own with fake data.
        public init(screen: AuraScreen = .requested(), model: AuraAppModel? = nil) {
            self.screen = screen
            self.model = model
        }

        public var body: some View {
            switch screen {
            case .title: AuraTitleView()
            case .live: AuraHomeView(model: model ?? .live())
            case .home: AuraHomeView(model: .preview())
            case .recording: AuraHomeView(model: .preview(recordingStartedSecondsAgo: 20))
            case .recordingAlert: AuraHomeView(model: .preview(recordingStartedSecondsAgo: 310))
            case .kitchenSink: AuraKitchenSinkView()
            case .editorTimeline: AuraEditorAuditScreen(tab: .timeline)
            case .editorClassification: AuraEditorAuditScreen(tab: .classification)
            case .editorNotes: AuraEditorAuditScreen(tab: .notes)
            case .seizureDetail: AuraEditorAuditScreen(tab: nil)
            case .logPast: AuraLogPastSeizureView(model: .preview())
            #if DEBUG
                case .brokenOverlap: AuraBrokenOverlapView()
                case .brokenSmallTarget: AuraBrokenSmallTargetView()
            #endif
            }
        }
    }
#endif
