// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import SwiftUI
    import UIKit

    /// The recording screen: the timer, the phase tiles (or one Stop in self mode), quick notes, the
    /// warning and the red emergency screen. **No other buttons** (settled rule) **except Video**
    /// (D-27), below the phase tiles: Cancel is a small button at the top, a way out and not a
    /// recording action.
    struct AuraRecordingView: View {
        let controller: RecordingController
        let quickNotes: [String]
        /// After the recording has ended: open the editor for it (F-310). Never shown while it runs.
        var onAddDetails: (String) -> Void = { _ in }
        /// The person recorded for, named under the title when there are two or more (F-111).
        var personName: String?
        /// A tap on a tile is felt (F-602, recording haptics). The alert is always felt.
        var haptics = true
        /// For the emergency screen's plan (N12.13); nil in previews without one.
        var model: AuraAppModel?
        @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = 72
        /// On iPad the timer is read from an arm's length away (N19).
        @ScaledMetric(relativeTo: .largeTitle) private var wideTimerSize: CGFloat = 136
        @Environment(\.horizontalSizeClass) private var sizeClass
        @Environment(\.dynamicTypeSize) private var typeSize
        /// The window's width: the plan goes beside the controls only where both have room.
        @State private var width: CGFloat = 0
        @State private var emergencyDismissed = false
        /// The travel card from the emergency screen (N12.14).
        @State private var showTravelCard = false
        @State private var confirmCancel = false
        @State private var recoveryEndedAt = Date()
        @State private var askingWhen = false
        /// The camera over the recording (N13).
        @State private var filming = false
        /// The quick notes tapped in this recording, with the second of the last tap.
        @State private var notedAt: [String: Int] = [:]

        /// Simple (one Stop) or Advanced (care-circle.md rule 21); without a model, as stored.
        private var simple: Bool {
            guard let session = controller.session else { return false }
            return model?.simpleRecording(for: session.patientId) ?? (session.recordedBy == .person)
        }

        var body: some View {
            NavigationStack {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    content
                        .onChange(of: Self.tickToken()) { controller.refresh() }
                }
                .navigationTitle("Recording")
                .navigationSubtitle(personName ?? "")
                .navigationBarTitleDisplayMode(.inline)
                // The Live Activity follows the phase, and goes when the recording ends.
                .onChange(of: controller.view?.stage) { _, stage in
                    switch stage {
                    case .aura:
                        Task { await AuraLiveActivity.update(phase: simple ? .seizure : .aura) }
                    case .seizure: Task { await AuraLiveActivity.update(phase: .seizure) }
                    case .recovery: Task { await AuraLiveActivity.update(phase: .recovery) }
                    case .done, .cancelled:
                        Task { await AuraLiveActivity.end() }
                        AuraLockedStart.clearMarker()
                    case nil: break
                    }
                }
                .confirmationDialog(
                    "Cancel this recording?", isPresented: $confirmCancel, titleVisibility: .visible
                ) {
                    Button("Cancel This Recording", role: .destructive) { controller.send(.cancel) }
                    Button("Keep Recording", role: .cancel) {}
                } message: {
                    Text("The recording is kept and marked as cancelled. You can delete it later.")
                }
                .confirmationDialog(
                    "Is it still happening, or did it end?",
                    isPresented: .constant(controller.needsRecoveryAnswer && !askingWhen),
                    titleVisibility: .visible
                ) {
                    Button("It Is Still Happening") { controller.recoveryStillHappening() }
                    Button("It Ended") {
                        recoveryEndedAt = Date(
                            timeIntervalSince1970: Double(controller.lastTapMs ?? 0) / 1000)
                        askingWhen = true
                    }
                } message: {
                    Text("The app was closed during this recording.")
                }
                .sheet(isPresented: $askingWhen) { whenEnded }
                .fullScreenCover(isPresented: $filming) {
                    AuraCameraView(controller: controller, model: model)
                }
            }
            .interactiveDismissDisabled()
            // The Watch shows the phone's recording while it runs, and its Start again after.
            .onChange(of: controller.session?.status) { _, _ in model?.publishWatchContext() }
            .onChange(of: controller.session?.seizureId) { notedAt = [:] }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .sensoryFeedback(.impact, trigger: haptics ? controller.events.count : 0)
            .sensoryFeedback(.warning, trigger: controller.view?.alert)
        }

        /// A value that changes every tick, so the view recomputes the clock each time.
        private static func tickToken() -> Int { Int(Date().timeIntervalSince1970 * 4) }

        private var whenEnded: some View {
            NavigationStack {
                Form {
                    DatePicker(
                        "When did it end?", selection: $recoveryEndedAt, in: ...Date.now)
                    Text("It is saved and marked Entered Later.")
                }
                .navigationTitle("It Ended")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            controller.recoveryEnded(
                                atMs: Int64(recoveryEndedAt.timeIntervalSince1970 * 1000))
                            askingWhen = false
                        }
                        // No Return shortcut during a recording: nothing there answers to a
                        // stray key (N19 S4).
                    }
                }
            }
        }

        @ViewBuilder private var content: some View {
            let view = controller.view
            ZStack {
                Group {
                    if wide && besideFits {
                        // iPad, a wide window (N19): the controls in the middle at a size read from
                        // an arm's length, the plan beside them to read without a tap. The plan has
                        // no buttons here: Call is on the emergency screen only (settled rule).
                        HStack(alignment: .top, spacing: 0) {
                            ScrollView {
                                controls(view)
                                    .frame(maxWidth: 560)
                                    .padding(24)
                                    .frame(maxWidth: .infinity)
                            }
                            if let model, planBeside(model) {
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 16) {
                                        Text("Emergency Plan")
                                            .font(.title2.bold())
                                            .accessibilityAddTraits(.isHeader)
                                        AuraEmergencyPlanCard(model: model, showsCalls: false)
                                    }
                                    .padding(24)
                                }
                                .frame(width: 380)
                                .background(Color(.secondarySystemBackground))
                                .accessibilityIdentifier("aura.recording.plan")
                            }
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 24) {
                                controls(view)
                                // iPhone: the written plan below the controls, to read by scrolling. Text
                                // only; Call stays on the emergency screen (settled rule).
                                if let model, planBeside(model) {
                                    VStack(alignment: .leading, spacing: 16) {
                                        Text("Emergency Plan")
                                            .font(.title2.bold())
                                            .accessibilityAddTraits(.isHeader)
                                        AuraEmergencyPlanCard(model: model, showsCalls: false)
                                    }
                                    .accessibilityIdentifier("aura.recording.plan")
                                }
                            }
                            // On an iPad too narrow for two columns, one readable column.
                            .frame(maxWidth: wide ? 640 : .infinity)
                            .padding()
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                // The emergency screen covers the controls: they are hidden from VoiceOver and the
                // audit while it shows, so nothing behind it is reachable or overlaps it.
                .accessibilityHidden(showsEmergency(view))
                if showsEmergency(view) {
                    emergency(view)
                }
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
            .labelStyle(.auraWrapping)
        }

        /// The plan beside the controls needs 380 points and the controls about 440: on a narrower
        /// window (iPad mini, Split View) or at the largest text sizes the plan goes underneath,
        /// so the recording has the full width and nothing is cut short.
        private var besideFits: Bool { width >= 820 && !typeSize.isAccessibilitySize }

        /// The timer, the phase, warnings and the buttons, in one column.
        private func controls(_ view: RecordingView?) -> some View {
            VStack(spacing: 20) {
                if controller.isRecording {
                    Button("Cancel") { confirmCancel = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("aura.recording.cancel")
                }
                timer(view)
                stageLine(view)
                if controller.clusterWarning {
                    AuraEmergencyBanner(
                        title: "Seizures Close Together",
                        message:
                            "Several seizures have happened within the cluster time in the emergency plan."
                    )
                }
                if controller.saveFailed {
                    Label(
                        "The recording could not be saved yet. It continues, and the app keeps trying to save it.",
                        systemImage: "exclamationmark.triangle")
                }
                if view?.alert == .warning {
                    Label("One Minute to the Alert", systemImage: "bell")
                        .font(.headline)
                }
                actions(view)
                if controller.isRecording { videoButton }
                if controller.isRecording { noteChips }
            }
        }

        /// Two columns where there is room for them.
        private var wide: Bool { AuraDevice.isPad && sizeClass == .regular }

        /// The plan beside the timer: while recording, when the family has written some of it.
        private func planBeside(_ model: AuraAppModel) -> Bool {
            controller.isRecording
                && (model.planContent.hasInstructions || !model.emergencyMedications.isEmpty)
        }

        private func timer(_ view: RecordingView?) -> some View {
            let seconds = view?.elapsedSec ?? 0
            let stopped = controller.session?.autoStopped == true
            return Text(stopped ? "12:00+" : String(format: "%d:%02d", seconds / 60, seconds % 60))
                .font(
                    .system(size: wide ? wideTimerSize : timerSize, weight: .bold, design: .rounded)
                )
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("aura.recording.timer")
        }

        @ViewBuilder private func stageLine(_ view: RecordingView?) -> some View {
            switch view?.stage {
            // Simple has no aura phase on screen: it showed "Aura" for the whole seizure
            // (2027-01-02). The timing is unchanged, counted from Start.
            case .aura where simple:
                AuraPhaseBadge(.seizure).accessibilityIdentifier("aura.recording.stage.seizure")
            case .aura: AuraPhaseBadge(.aura).accessibilityIdentifier("aura.recording.stage.aura")
            case .seizure:
                AuraPhaseBadge(.seizure).accessibilityIdentifier("aura.recording.stage.seizure")
            case .recovery:
                HStack {
                    AuraPhaseBadge(.recovery)
                    Text(
                        String(
                            format: "%d:%02d", (view?.stageSec ?? 0) / 60,
                            (view?.stageSec ?? 0) % 60)
                    )
                    .monospacedDigit()
                }
                .accessibilityIdentifier("aura.recording.stage.recovery")
            case .done:
                Text(
                    controller.session?.autoStopped == true
                        ? "The timer stopped automatically at 12 minutes. The end of the seizure is unknown."
                        : "The recording is saved."
                )
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(
                    controller.session?.autoStopped == true
                        ? "aura.recording.outcome.autoStopped" : "aura.recording.outcome.saved")
            case .cancelled:
                Text("Cancelled. The recording is kept.")
                    .accessibilityIdentifier("aura.recording.outcome.cancelled")
            case nil: EmptyView()
            }
        }

        @ViewBuilder private func actions(_ view: RecordingView?) -> some View {
            if controller.session?.status == .finished, let id = controller.session?.seizureId {
                Button("Add Details") {
                    onAddDetails(id)
                    controller.dismiss()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("aura.recording.addDetails")
                Button("Later") { controller.dismiss() }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.recording.close")
            } else if controller.session?.status != .running {
                Button("Close") { controller.dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.recording.close")
            } else if simple {
                Button {
                    controller.send(.endSeizure(late: false))
                    controller.send(.backToNormal(late: false))
                } label: {
                    // On iPad, as wide as the phase tiles: one large target at arm's length.
                    Text("Stop")
                        .font(wide ? .title2.weight(.semibold) : .body)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .accessibilityIdentifier("aura.recording.stop")
            } else {
                VStack(spacing: 12) {
                    switch view?.stage {
                    case .aura:
                        tile("End Aura", id: "endAura") { controller.send(.endAura(late: false)) }
                        tile("End Seizure", id: "endSeizure") {
                            controller.send(.endSeizure(late: false))
                        }
                    case .seizure:
                        tile("End Seizure", id: "endSeizure") {
                            controller.send(.endSeizure(late: false))
                        }
                    case .recovery:
                        tile("Back to Usual Self", id: "backToNormal") {
                            controller.send(.backToNormal(late: false))
                        }
                    default: EmptyView()
                    }
                }
            }
        }

        private func tile(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void)
            -> some View
        {
            Button(action: action) {
                Text(title)
                    .font(wide ? .title2.weight(.semibold) : .body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            .accessibilityIdentifier("aura.recording.\(id)")
        }

        /// Video (D-27): one button below the phase tiles. While the recording was started from the
        /// Lock Screen it shows only with Video While Locked on (F-209). One video per seizure.
        @ViewBuilder private var videoButton: some View {
            let locked = controller.recordedWhileLocked
            if let model, !locked || model.settings.bool("lockedVideo") {
                if let id = controller.session?.seizureId, model.seizures[id]?.video != nil {
                    Label("Video Saved", systemImage: "checkmark.circle")
                        .accessibilityIdentifier("aura.recording.videoSaved")
                } else {
                    Button("Video", systemImage: "video") { filming = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("aura.recording.video")
                }
            }
        }

        private var noteChips: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("Quick Notes").font(.headline).accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(quickNotes, id: \.self) { label in
                    Button {
                        let second = controller.view?.elapsedSec ?? 0
                        controller.send(.quickNote(label: label))
                        notedAt[label] = second
                        AccessibilityNotification.Announcement(
                            String(localized: "\(label) noted")
                        ).post()
                    } label: {
                        // Shows that the tap was kept, and when (2027-01-02: no feedback before).
                        if let second = notedAt[label] {
                            Label {
                                Text(
                                    verbatim:
                                        "\(label) · \(String(format: "%d:%02d", second / 60, second % 60))"
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            } icon: {
                                Image(systemName: "checkmark.circle.fill")
                            }
                        } else {
                            Text(verbatim: label).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .foregroundStyle(.primary)
                    .sensoryFeedback(.success, trigger: notedAt[label])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func showsEmergency(_ view: RecordingView?) -> Bool {
            guard controller.isRecording, !emergencyDismissed else { return false }
            return view?.alert == .alert || view?.alert == .autoStop
        }

        /// The red screen at the alert time, with the person's plan (N12.13): what to do, rescue
        /// medication, when to call and Call buttons. Dismissable.
        private func emergency(_ view: RecordingView?) -> some View {
            // A scroll view that centres its content when short, so large text never runs under the bar.
            ScrollView {
                VStack(spacing: 24) {
                    AuraEmergencyBanner(
                        title: "Long Seizure",
                        message:
                            "\(controller.plan.alertMinutes) minutes have passed since Start. Follow the emergency plan and consider calling for help."
                    )
                    .accessibilityIdentifier("aura.emergency.banner")
                    if let model {
                        AuraEmergencyPlanCard(model: model)
                        if model.planContent.hasInstructions {
                            Button("Travel Card", systemImage: "globe") { showTravelCard = true }
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                                .accessibilityIdentifier("aura.emergency.travelCard")
                                .sheet(isPresented: $showTravelCard) {
                                    NavigationStack {
                                        AuraTravelCardView(model: model)
                                            .toolbar {
                                                ToolbarItem(placement: .confirmationAction) {
                                                    Button("Done") { showTravelCard = false }
                                                        .keyboardShortcut(.defaultAction)
                                                }
                                            }
                                    }
                                }
                        }
                    }
                    // Grey, so the Call buttons stay the one strong action on the screen.
                    Button("Dismiss") { emergencyDismissed = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("aura.emergency.dismiss")
                }
                // On iPad a readable column in the middle, not a line across the screen.
                .frame(maxWidth: 640)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
        }
    }
#endif
