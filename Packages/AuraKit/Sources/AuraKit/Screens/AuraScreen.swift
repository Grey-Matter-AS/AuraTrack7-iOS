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
        case editorTimeline = "editor-timeline"
        case editorClassification = "editor-classification"
        case editorNotes = "editor-notes"
        case seizureDetail = "seizure-detail"
        case logPast = "log-past"
        case history
        case historyTrend = "history-trend"
        case historyTimeline = "history-timeline"
        /// History with 2, 5 and 20 fake seizures on three days, to see the charts scale.
        case historyBusy = "history-busy"
        case historyBusyTrend = "history-busy-trend"
        case historyBusyTimeline = "history-busy-timeline"
        case medications
        case medicationForm = "medication-form"
        case medicationDetail = "medication-detail"
        case doseHistory = "dose-history"
        case people
        case personForm = "person-form"
        case settings
        case wellbeing
        case checkIn = "check-in"
        case wellbeingOverview = "wellbeing-overview"
        case eegDiary = "eeg-diary"
        case eegSession = "eeg-session"
        case help
        case about
        /// Home with two people, What's New, wellbeing and a running EEG session.
        case homeCards = "home-cards"
        /// The set-up wizard as on first launch, on the same fake people.
        case setUp = "set-up"
        /// Settings → Permissions, on the same fake people.
        case permissions
        /// Settings → Emergency Plan with every part written, three contacts and the review date.
        case emergencyPlan = "emergency-plan"
        /// The travel card on the same full plan.
        case travelCard = "travel-card"
        /// Keppra's supply: the Add a Box form, and the history of 3 boxes, an opened one and a count.
        case supplyForm = "supply-form"
        case supplyHistory = "supply-history"
        /// More → Reports, and the questions for the doctor with one open and one answered (N14).
        case reports
        case doctorQuestions = "doctor-questions"
        /// Settings → Backup's N15 pages; the restore screen opens a fake backup made on the spot
        /// (passphrase "fake passphrase 123").
        case restore
        case importCSV = "import-csv"
        case autoBackup = "auto-backup"
        case clearAll = "clear-all"
        case trips
        case tripForm = "trip-form"
        case homeTrip = "home-trip"
        /// Settings → Care Circle (N16): not set, and a member with one device.
        case careCircle
        case careCircleMember = "care-circle-member"
        /// A person's form in a Care Circle: Care (Set Up Care, Who Uses This Device), N16c.
        case carePerson = "care-person"
        /// The main view opened on a page of More (N19): on iPad its own place in the sidebar,
        /// with the list beside the chosen page; on iPhone, More.
        case mainPeople = "main-people"
        case mainSettings = "main-settings"
        case mainReports = "main-reports"
        case mainMedications = "main-medications"
        /// A recording with a written plan: on iPad the plan shows beside the timer (N19).
        case recordingPlan = "recording-plan"
        /// History with the editor open beside the list (iPad, N19); a sheet at compact width.
        case historyEditing = "history-editing"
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
            #if DEBUG
                // The audit's Split View and Stage Manager sizes (N19 S6).
                if let fraction = AuraWindowEmulation.requested() {
                    screenView.modifier(AuraWindowEmulation(fraction: fraction))
                } else {
                    screenView
                }
            #else
                screenView
            #endif
        }

        /// One preview model per screen, made once: every window of the app (⌥⌘N) and every
        /// redraw of this root see the same fake data, as the live app shares its one model.
        /// Made inside `body`, each window (and each redraw) had a model of its own (N19b).
        @MainActor private static var previewModels: [AuraScreen: AuraAppModel] = [:]

        @MainActor private static func previewModel(
            _ screen: AuraScreen, make: () -> AuraAppModel
        ) -> AuraAppModel {
            if let made = previewModels[screen] { return made }
            let made = make()
            previewModels[screen] = made
            return made
        }

        @ViewBuilder private var screenView: some View {
            switch screen {
            case .title: AuraTitleView()
            case .live: AuraMainView(model: model ?? .live())
            case .home: AuraMainView(model: Self.previewModel(screen) { .preview() })
            case .recording:
                AuraMainView(
                    model: Self.previewModel(screen) { .preview(recordingStartedSecondsAgo: 20) })
            case .recordingAlert:
                AuraMainView(
                    model: Self.previewModel(screen) { .preview(recordingStartedSecondsAgo: 310) })
            case .editorTimeline: AuraEditorAuditScreen(tab: .timeline)
            case .editorClassification: AuraEditorAuditScreen(tab: .classification)
            case .editorNotes: AuraEditorAuditScreen(tab: .notes)
            case .seizureDetail: AuraEditorAuditScreen(tab: nil)
            case .logPast: AuraLogPastSeizureView(model: Self.previewModel(screen) { .preview() })
            case .history:
                AuraMainView(
                    model: Self.previewModel(screen) { .preview(tab: .history, historyView: .list) }
                )
            case .historyTrend:
                AuraMainView(
                    model: Self.previewModel(screen) {
                        .preview(tab: .history, historyView: .trend)
                    })
            case .historyTimeline:
                AuraMainView(
                    model: Self.previewModel(screen) {
                        .preview(tab: .history, historyView: .timeline)
                    })
            case .medications:
                AuraMainView(
                    model: Self.previewModel(screen) {
                        .preview(tab: .medications, medicines: true)
                    })
            case .medicationForm, .medicationDetail, .doseHistory, .supplyForm, .supplyHistory:
                AuraMedicationAuditScreen(screen: screen)
            case .people, .personForm, .settings, .wellbeing, .checkIn, .wellbeingOverview,
                .eegDiary, .eegSession, .help, .about, .homeCards, .setUp, .permissions,
                .emergencyPlan, .travelCard, .reports, .doctorQuestions, .restore, .importCSV,
                .autoBackup, .clearAll, .trips, .tripForm, .homeTrip, .careCircle,
                .careCircleMember,
                .carePerson:
                AuraPeopleAuditScreen(screen: screen)
            case .mainPeople:
                AuraMainView(model: Self.previewModel(screen) { .preview(tab: .people) })
            case .mainSettings:
                AuraMainView(model: Self.previewModel(screen) { .preview(tab: .settings) })
            case .mainReports:
                AuraMainView(model: Self.previewModel(screen) { .preview(tab: .reports) })
            case .mainMedications:
                AuraMainView(
                    model: Self.previewModel(screen) {
                        .preview(tab: .medications, medicines: true)
                    })
            case .recordingPlan: AuraRecordingPlanScreen()
            case .historyEditing: AuraHistoryEditingScreen()
            case .historyBusy:
                AuraMainView(
                    model: Self.previewModel(screen) {
                        .preview(tab: .history, historyView: .list, busy: true)
                    })
            case .historyBusyTrend:
                AuraMainView(
                    model: Self.previewModel(screen) {
                        .preview(tab: .history, historyView: .trend, busy: true)
                    })
            case .historyBusyTimeline:
                AuraMainView(
                    model: Self.previewModel(screen) {
                        .preview(tab: .history, historyView: .timeline, busy: true)
                    })
            #if DEBUG
                case .brokenOverlap: AuraBrokenOverlapView()
                case .brokenSmallTarget: AuraBrokenSmallTargetView()
            #endif
            }
        }
    }

    #if DEBUG
        /// The audit's narrower windows (N19 S6): a test cannot resize an iPad window, so with
        /// `-aura-window third|half|two-thirds` the app is laid out in a window that wide, at the
        /// leading edge, with the size class a window that wide gets (compact below 678 points,
        /// as iPadOS gives Split View and Stage Manager windows). A debug build only.
        struct AuraWindowEmulation: ViewModifier {
            static let launchArgument = "-aura-window"
            let fraction: Double

            static func requested(in arguments: [String] = ProcessInfo.processInfo.arguments)
                -> Double?
            {
                guard let index = arguments.firstIndex(of: launchArgument),
                    index + 1 < arguments.count
                else { return nil }
                switch arguments[index + 1] {
                case "third": return 1.0 / 3
                case "half": return 0.5
                case "two-thirds": return 2.0 / 3
                default: return nil
                }
            }

            func body(content: Content) -> some View {
                // Only the window: beside it nothing is drawn. A divider and a filler there were
                // listed by the audit as elements without a description, though hidden.
                GeometryReader { proxy in
                    let width = (proxy.size.width * fraction).rounded(.down)
                    content
                        .frame(width: width)
                        .environment(\.horizontalSizeClass, width < 678 ? .compact : .regular)
                        .clipped()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            }
        }
    #endif

    /// A medicine screen on fake medicines, for the audit.
    struct AuraMedicationAuditScreen: View {
        let screen: AuraScreen
        @State private var model = AuraAppModel.preview(seeded: false)
        @State private var medicineId: String?

        var body: some View {
            NavigationStack {
                switch screen {
                case .medicationForm:
                    AuraMedicationForm(model: model, before: nil)
                case .doseHistory:
                    AuraDoseHistoryView(model: model)
                case .supplyForm, .supplyHistory:
                    if let medication = model.medications.first(where: { $0.id == medicineId }) {
                        if screen == .supplyForm {
                            AuraSupplyForm(model: model, medication: medication, mode: .box)
                        } else {
                            AuraSupplyHistoryView(model: model, medication: medication)
                        }
                    } else {
                        ProgressView()
                    }
                default:
                    if let medicineId {
                        AuraMedicationDetailView(model: model, medicationId: medicineId)
                    } else {
                        ProgressView()
                    }
                }
            }
            .task {
                for _ in 0..<300 where model.patientId.isEmpty {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                let id = await model.seedMedicinePreview()
                if let id, screen != .medicationForm, screen != .doseHistory {
                    await model.seedSupplyPreview(medicationId: id)
                }
                medicineId = id
            }
        }
    }

    #Preview("Medications") {
        AuraMainView(model: .preview(tab: .medications, medicines: true))
    }

    #Preview("History trend, 2, 5 and 20 seizures") {
        AuraMainView(model: .preview(tab: .history, historyView: .trend, busy: true))
    }

    #Preview("History timeline, 2, 5 and 20 seizures") {
        AuraMainView(model: .preview(tab: .history, historyView: .timeline, busy: true))
    }

    /// A recording 40 seconds in, with every part of the plan written (fake).
    private struct AuraRecordingPlanScreen: View {
        @State private var model = AuraAppModel.preview(recordingStartedSecondsAgo: 40)

        var body: some View {
            AuraMainView(model: model)
                .task {
                    await model.previewSetUp?.value
                    await model.seedPlanPreview()
                }
        }
    }

    /// History with the newest fake seizure open in the editor.
    private struct AuraHistoryEditingScreen: View {
        @State private var model = AuraAppModel.preview(tab: .history)

        var body: some View {
            AuraMainView(model: model)
                .task {
                    await model.previewSetUp?.value
                    if let id = model.historyEntries.first?.id { model.requestWindow(.edit(id)) }
                }
        }
    }
#endif
