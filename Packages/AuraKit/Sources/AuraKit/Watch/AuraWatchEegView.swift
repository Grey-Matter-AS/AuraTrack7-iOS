// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import AuraModel
    import Foundation
    import SwiftUI
    import WatchConnectivity
    import WatchKit

    extension AuraWatchRecorder {
        /// Sends a quick diary entry to the iPhone (N12d D11). The system queues it while the
        /// iPhone is away; the entry keeps the time it was tapped.
        func sendEeg(activityCode: String?, eventButton: Bool? = nil) -> Bool {
            guard let sessionId = context.eegSessionId, WCSession.isSupported() else {
                return false
            }
            let message = AuraWatchEegMessage(
                sessionId: sessionId, patientId: context.eegPatientId,
                atMs: Int64(Date().timeIntervalSince1970 * 1000), activityCode: activityCode,
                eventButton: eventButton)
            WCSession.default.transferUserInfo(message.userInfo)
            return true
        }
    }

    /// Quick EEG diary entries on the Watch while the iPhone has a session running: one tap adds
    /// the entry at this moment; everything else is changed on the iPhone.
    struct AuraWatchEegView: View {
        let recorder: AuraWatchRecorder
        @State private var sent: String?
        @State private var askingButton = false

        var body: some View {
            List {
                ForEach(AuraWatchEegMessage.quickCodes, id: \.self) { code in
                    Button(AuraLabels.text(code)) { send(code) }
                        .accessibilityIdentifier("aura.watch.eeg.\(code)")
                }
                Button {
                    askingButton = true
                } label: {
                    Label("Felt Something Unusual", systemImage: "exclamationmark.circle")
                }
                .tint(.red)
                .accessibilityIdentifier("aura.watch.eeg.event")
                if let sent {
                    Text("Added: \(sent)")
                        .font(.footnote)
                        .accessibilityIdentifier("aura.watch.eeg.sent")
                }
            }
            .navigationTitle("EEG Diary")
            .confirmationDialog("Event Button Pressed?", isPresented: $askingButton) {
                Button("Yes") { sendEvent(true) }
                Button("No") { sendEvent(false) }
                Button("Not Sure") { sendEvent(nil) }
            }
        }

        private func send(_ code: String) {
            if recorder.sendEeg(activityCode: code) {
                sent = AuraLabels.text(code)
                WKInterfaceDevice.current().play(.click)
            }
        }

        private func sendEvent(_ button: Bool?) {
            if recorder.sendEeg(activityCode: nil, eventButton: button) {
                sent = String(localized: "Felt Something Unusual")
                WKInterfaceDevice.current().play(.click)
            }
        }
    }

#endif
