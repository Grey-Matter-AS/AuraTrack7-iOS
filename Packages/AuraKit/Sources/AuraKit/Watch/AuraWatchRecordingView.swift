// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// The Watch app (N9 part 1): Start, then the timer and the same phase buttons as the iPhone
    /// (End Aura and End Seizure in the aura, End Seizure in the seizure, Back to Usual Self in
    /// recovery; one Stop when the person records for themselves). Nothing else is added. The red
    /// alert at the plan's minutes, and the 12-minute stop, as on the iPhone.
    public struct AuraWatchRecordingView: View {
        @Bindable var recorder: AuraWatchRecorder
        @State private var confirmCancel = false

        public init(recorder: AuraWatchRecorder = .shared) {
            self.recorder = recorder
        }

        public var body: some View {
            NavigationStack {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    content
                        .onAppear { recorder.refresh() }
                        .task(id: Int(Date().timeIntervalSince1970)) { recorder.refresh() }
                }
                .toolbar {
                    if recorder.isRecording {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Cancel", systemImage: "xmark") { confirmCancel = true }
                                .accessibilityIdentifier("aura.watch.cancel")
                        }
                    }
                }
                .confirmationDialog("Cancel This Recording?", isPresented: $confirmCancel) {
                    Button("Cancel This Recording", role: .destructive) {
                        recorder.send(.cancel)
                    }
                    Button("Keep Recording", role: .cancel) {}
                }
            }
        }

        @ViewBuilder private var content: some View {
            if AuraWatchMonitor.shared.countdownEnds != nil {
                AuraWatchCountdownView(monitor: .shared)
            } else {
                recordingContent
            }
        }

        @ViewBuilder private var recordingContent: some View {
            if let session = recorder.session {
                recording(session, view: recorder.view)
            } else if recorder.phoneIsRecording, let start = recorder.context.phoneRecordingStartMs
            {
                phoneRecording(start)
            } else {
                startScreen
            }
        }

        private var startScreen: some View {
            // Scrolls when the EEG Diary row is there too; Start stays at the top.
            ScrollView {
                VStack(spacing: 8) {
                    startButtons
                    Text(forWhom)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("aura.watch.forWhom")
                    if recorder.settings.sendChoice == nil {
                        NavigationLink {
                            AuraWatchSettingsView(recorder: recorder)
                        } label: {
                            Label("Set Up This Watch", systemImage: "applewatch")
                        }
                        .accessibilityIdentifier("aura.watch.setUp")
                    }
                    if !recorder.notSentYet.isEmpty {
                        NavigationLink {
                            AuraWatchNotSentView(recorder: recorder)
                        } label: {
                            Label(
                                "Not Sent Yet: \(recorder.notSentYet.count)",
                                systemImage: "tray.and.arrow.up")
                        }
                        .accessibilityIdentifier("aura.watch.notSent")
                    }
                    if recorder.context.eegSessionId != nil {
                        // Quick diary entries while the iPhone runs an EEG session (N12d D11).
                        NavigationLink {
                            AuraWatchEegView(recorder: recorder)
                        } label: {
                            Label("EEG Diary", systemImage: "waveform.path.ecg")
                        }
                        .accessibilityIdentifier("aura.watch.eeg")
                    }
                    // Automatic Recording: opt-in, off by default (detection.md rule 11, D-30).
                    AuraWatchMonitorRow()
                    NavigationLink {
                        AuraWatchSettingsView(recorder: recorder)
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("aura.watch.settings")
                }
            }
        }

        /// One Start, round, for the owner or the only person; one Start for each person on a
        /// watch that records for several (D-35), the owner first.
        @ViewBuilder private var startButtons: some View {
            let starts = recorder.starts
            if starts.count <= 1 {
                Button {
                    recorder.start(for: starts.first?.id ?? "")
                } label: {
                    Text("Start")
                        .font(.title2.bold())
                        .frame(width: 110, height: 110)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .tint(Color.auraDanger)
                // Double Tap presses Start (N9).
                .handGestureShortcut(.primaryAction)
                .accessibilityIdentifier("aura.watch.start")
            } else {
                ForEach(Array(starts.enumerated()), id: \.element.id) { index, person in
                    Button {
                        recorder.start(for: person.id)
                    } label: {
                        Text(
                            person.id == recorder.context.owner
                                ? String(localized: "Start for Me")
                                : String(localized: "Start for \(person.name)")
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(Color.auraDanger)
                    .modifier(AuraFirstStartShortcut(isFirst: index == 0))
                    .accessibilityIdentifier("aura.watch.start.\(person.id)")
                }
            }
        }

        /// Whom Start records for, and whether this watch measures (D-35).
        private var forWhom: String {
            let starts = recorder.starts
            if recorder.isOwnWatch {
                return String(localized: "Heart rate is kept in your own recordings.")
            }
            guard let only = starts.first else {
                return String(localized: "Starts the seizure timer.")
            }
            if starts.count == 1 {
                return String(
                    localized:
                        "Starts the seizure timer for \(only.name). To measure \(only.name)'s heart rate, pair this watch with \(only.name)'s own iPhone or use Family Setup."
                )
            }
            return String(
                localized:
                    "This watch belongs to a Caregiver and takes no heart rate. To measure someone's heart rate, pair a watch with their own iPhone or use Family Setup."
            )
        }

        private func phoneRecording(_ startMs: Int64) -> some View {
            let start = Date(timeIntervalSince1970: Double(startMs) / 1000)
            return VStack(spacing: 6) {
                Label("Recording on iPhone", systemImage: "iphone")
                    .font(.headline)
                Text(timerInterval: start...start.addingTimeInterval(720), countsDown: false)
                    .font(.title.monospacedDigit().bold())
                Text("Tap the phases on the iPhone.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)
        }

        @ViewBuilder
        private func recording(_ session: RecordingSession, view: RecordingView?) -> some View {
            let alerting = session.status == .running && view?.alert == .alert
            ScrollView {
                VStack(spacing: 8) {
                    if alerting {
                        Text("Long Seizure")
                            .font(.headline)
                            .accessibilityIdentifier("aura.watch.alert")
                        Text("\(recorder.plan.alertMinutes) minutes since Start.")
                            .font(.footnote)
                    }
                    if let name = AuraWatchSharing.name(
                        of: session.patientId, in: recorder.context.people)
                    {
                        Text("Recording for \(name)")
                            .font(.footnote)
                            .accessibilityIdentifier("aura.watch.recordingFor")
                    }
                    timer(session, view: view)
                    stage(session, view: view)
                    actions(session, view: view)
                }
                .frame(maxWidth: .infinity)
            }
            .background(alerting ? Color.red.opacity(0.35) : Color.clear)
        }

        private func timer(_ session: RecordingSession, view: RecordingView?) -> some View {
            let seconds = view?.elapsedSec ?? 0
            return Text(
                session.autoStopped
                    ? "12:00+" : String(format: "%d:%02d", seconds / 60, seconds % 60)
            )
            .font(.system(size: 40, weight: .bold, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.6)
            .accessibilityIdentifier("aura.watch.timer")
        }

        @ViewBuilder
        private func stage(_ session: RecordingSession, view: RecordingView?) -> some View {
            switch view?.stage {
            case .aura: AuraPhaseBadge(.aura)
            case .seizure: AuraPhaseBadge(.seizure)
            case .recovery: AuraPhaseBadge(.recovery)
            case .done:
                Text(
                    session.autoStopped
                        ? "The timer stopped automatically at 12 minutes. The end of the seizure is unknown."
                        : "The recording is saved."
                )
                .font(.footnote)
                .multilineTextAlignment(.center)
                Text(sentText)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("aura.watch.sent")
                if !recorder.currentReleased {
                    // Only When I Choose, or nothing chosen yet (D-32, rule 15).
                    Button("Send to iPhone") { recorder.sendToPhone(session.seizureId) }
                        .accessibilityIdentifier("aura.watch.sendToPhone")
                }
            case .cancelled:
                Text("Cancelled. The recording is kept.").font(.footnote)
            case nil: EmptyView()
            }
        }

        private var sentText: LocalizedStringKey {
            if recorder.savedOnPhone { return "On the iPhone." }
            if recorder.currentReleased { return "Sent to the iPhone when it is nearby." }
            return "Kept on this watch until you send it."
        }

        @ViewBuilder
        private func actions(_ session: RecordingSession, view: RecordingView?) -> some View {
            if session.status != .running {
                Button("Close") { recorder.dismiss() }
                    .accessibilityIdentifier("aura.watch.close")
            } else if session.recordedBy == .person {
                tile("Stop", id: "stop") {
                    recorder.send(.endSeizure(late: false))
                    recorder.send(.backToNormal(late: false))
                }
            } else {
                switch view?.stage {
                case .aura:
                    tile("End Aura", id: "endAura") { recorder.send(.endAura(late: false)) }
                    tile("End Seizure", id: "endSeizure", primary: false) {
                        recorder.send(.endSeizure(late: false))
                    }
                case .seizure:
                    tile("End Seizure", id: "endSeizure") {
                        recorder.send(.endSeizure(late: false))
                    }
                case .recovery:
                    tile("Back to Usual Self", id: "backToNormal") {
                        recorder.send(.backToNormal(late: false))
                    }
                default: EmptyView()
                }
            }
        }

        /// A phase button; Double Tap presses the first one on the screen (N9).
        @ViewBuilder
        private func tile(
            _ title: LocalizedStringKey, id: String, primary: Bool = true,
            action: @escaping () -> Void
        ) -> some View {
            let button = Button(action: action) { Text(title).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("aura.watch.\(id)")
            if primary {
                button.handGestureShortcut(.primaryAction)
            } else {
                button
            }
        }
    }

    /// Double Tap presses the first Start only (N9): never a choice between people.
    private struct AuraFirstStartShortcut: ViewModifier {
        let isFirst: Bool

        func body(content: Content) -> some View {
            if isFirst {
                content.handGestureShortcut(.primaryAction)
            } else {
                content
            }
        }
    }
#endif
