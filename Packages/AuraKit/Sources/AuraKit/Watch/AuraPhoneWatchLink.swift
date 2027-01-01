// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation
    import WatchConnectivity

    /// The iPhone's side of the Watch link (N9 part 1): takes in recordings timed on the Watch and
    /// tells the Watch whom it records for, the plan's numbers and the phone's own recording.
    /// Without a paired Watch it does nothing.
    @MainActor
    final class AuraPhoneWatchLink: NSObject, WCSessionDelegate {
        static let shared = AuraPhoneWatchLink()
        weak var model: AuraAppModel?
        private var pending: [AuraWatchContext] = []

        func attach(_ model: AuraAppModel) {
            self.model = model
            guard WCSession.isSupported() else { return }
            let session = WCSession.default
            if session.delegate == nil {
                session.delegate = self
                session.activate()
            }
        }

        /// The newest context replaces the one before (the Watch only needs the latest).
        func publish(_ context: AuraWatchContext) {
            guard WCSession.isSupported() else { return }
            let session = WCSession.default
            guard session.activationState == .activated else {
                pending = [context]
                return
            }
            guard session.isPaired, session.isWatchAppInstalled else { return }
            try? session.updateApplicationContext(context.applicationContext)
        }

        // MARK: WCSessionDelegate

        nonisolated func session(
            _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
            error: (any Error)?
        ) {
            Task { @MainActor in
                if let context = self.pending.last {
                    self.pending = []
                    self.publish(context)
                }
            }
        }

        nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

        nonisolated func sessionDidDeactivate(_ session: WCSession) {
            // A new Watch was paired: start again with it.
            session.activate()
        }

        nonisolated func session(
            _ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]
        ) {
            if let eeg = AuraWatchEegMessage(userInfo: userInfo) {
                Task { @MainActor in await self.model?.receiveWatchEeg(eeg) }
                return
            }
            if let alert = AuraWatchAlertMessage(userInfo: userInfo) {
                Task { @MainActor in await self.model?.receiveWatchAlert(alert) }
                return
            }
            if let detection = AuraWatchDetectionMessage(userInfo: userInfo) {
                Task { @MainActor in await self.model?.receiveWatchDetection(detection) }
                return
            }
            guard let message = AuraWatchRecordingMessage(userInfo: userInfo) else { return }
            Task { @MainActor in await self.model?.receiveWatchRecording(message) }
        }
    }

    extension AuraAppModel {
        /// The Watch recordings saved on this phone, newest last: the Watch lets go of its copy
        /// once its recording is here.
        private static let savedKey = "aura.watch.saved"

        /// A recording from the Watch: merged into its seizure record (every order of messages
        /// gives the same record), then the Watch is told it is saved.
        /// A detection's outcome from the Watch: kept once, by its id (a message that comes twice
        /// changes nothing).
        func receiveWatchDetection(_ message: AuraWatchDetectionMessage) async {
            await retryWatchItems()
            if !(await save(.detection(message))) {
                watchItemsNotSaved.append(.detection(message))
            }
            await refresh()
        }

        /// A quick diary entry from the Watch: added once, by its id, to the session it names
        /// (rules.md#eeg-diary 3). A session that has gone keeps nothing.
        func receiveWatchEeg(_ message: AuraWatchEegMessage) async {
            await retryWatchItems()
            if !(await save(.eeg(message))) { watchItemsNotSaved.append(.eeg(message)) }
            await refresh()
        }

        /// Saves one entry from the Watch once, by its id. True when it is here (now or
        /// before) or has nowhere to go (its diary session was deleted); false when saving
        /// failed and it must be tried again.
        private func save(_ item: AuraPendingWatchItem) async -> Bool {
            guard let store = recordStore else { return false }
            switch item {
            case .detection(let message):
                if await store.record(type: "detectionEvent", id: message.id) != nil { return true }
                return
                    (try? await store.create(
                        type: "detectionEvent", id: message.id, values: message.fields)) != nil
            case .eeg(let message):
                if await store.record(type: EegActivity.type, id: message.id) != nil { return true }
                guard
                    await store.record(type: EegSession.type, id: message.sessionId)?.isDeleted
                        == false
                else { return true }
                return
                    (try? await store.create(
                        type: EegActivity.type, id: message.id, values: message.entry.fields))
                    != nil
            }
        }

        /// Tries again the Watch entries that could not be saved; keeps those that still fail.
        func retryWatchItems() async {
            guard !watchItemsNotSaved.isEmpty else { return }
            var still: [AuraPendingWatchItem] = []
            for item in watchItemsNotSaved where !(await save(item)) { still.append(item) }
            watchItemsNotSaved = still
        }

        /// A Watch recording started or ended (D-32, sharing.md rules 15 and 25): the household is
        /// alerted and Home shows it running, whether or not the recording itself is sent here.
        /// Nothing is saved from it. A message that comes twice, or after the recording itself,
        /// alerts nobody twice.
        func receiveWatchAlert(_ message: AuraWatchAlertMessage) async {
            let session = message.session
            let wasRunning = watchSession?.seizureId == message.recordingId
            let known = UserDefaults.standard.stringArray(forKey: Self.alertedKey) ?? []
            if session.status == .running, wasRunning, session.seizureEndMs != nil,
                watchSession?.seizureEndMs == nil
            {
                // End Seizure on the Watch while recovery is still timed (C2).
                watchSession = session
                await sendAlert(.seizureEnded, session: session)
            } else if session.status == .running {
                guard !wasRunning, !known.contains(message.recordingId) else { return }
                UserDefaults.standard.set(
                    Array((known + [message.recordingId]).suffix(20)), forKey: Self.alertedKey)
                watchSession = session
                await sendAlert(.started, session: session)
            } else {
                guard wasRunning else { return }
                watchSession = nil
                await sendAlert(.ended, session: session)
                await household?.search(for: 180)
            }
        }

        /// Watch recordings whose Start this phone has already alerted, newest last (at most 20).
        private static let alertedKey = "aura.watch.alerted"

        func receiveWatchRecording(_ message: AuraWatchRecordingMessage) async {
            guard let store = recordStore else { return }
            do {
                guard
                    let result = try await store.mergeWatchRecording(
                        id: message.recordingId, events: message.events, patientId: patientId,
                        heartRate: message.heartRate)
                else { return }
                // The household hears of a Watch recording through this iPhone (N9.9, N17).
                let wasRunning = watchSession?.seizureId == message.recordingId
                let alerted = (UserDefaults.standard.stringArray(forKey: Self.alertedKey) ?? [])
                    .contains(message.recordingId)
                if result.session.status == .running, !wasRunning, !alerted {
                    Task { await sendAlert(.started, session: result.session) }
                } else if result.session.status == .running, wasRunning,
                    result.session.seizureEndMs != nil, watchSession?.seizureEndMs == nil
                {
                    // End Seizure on the Watch while recovery is still timed (C2).
                    Task { await sendAlert(.seizureEnded, session: result.session) }
                } else if result.session.status != .running, wasRunning {
                    Task {
                        await sendAlert(.ended, session: result.session)
                        await household?.search(for: 180)
                    }
                }
                watchSession = result.session.status == .running ? result.session : nil
                var saved = UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []
                saved.removeAll { $0 == message.recordingId }
                saved.append(message.recordingId)
                UserDefaults.standard.set(Array(saved.suffix(20)), forKey: Self.savedKey)
            } catch {
                // Not saved: the Watch keeps its copy and sends it again with its next message.
                return
            }
            publishWatchContext()
            await refresh()
        }

        /// What the Watch needs: the people by id and name, no records.
        func publishWatchContext() {
            guard usesDevicePreferences else { return }
            let plan = self.plan
            let running = controller?.isRecording == true ? controller?.session?.startMs : nil
            AuraPhoneWatchLink.shared.publish(
                AuraWatchContext(
                    patientId: patientId, recordedBy: recordedBy.rawValue,
                    alertMinutes: plan.alertMinutes, clusterMinCount: plan.clusterMinCount,
                    clusterWindowMinutes: plan.clusterWindowMinutes,
                    phoneRecordingStartMs: running,
                    saved: UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? [],
                    eegSessionId: eegOn ? activeEegSession?.id : nil,
                    people: patients.map { AuraWatchPerson(id: $0.id, name: auraDisplayName($0)) }
                ))
        }

        /// The Watch's recording, while it runs and the phone has heard of it.
        var watchRecordingRunning: RecordingSession? {
            guard let session = watchSession, session.status == .running,
                currentMs - session.startMs < Int64(EmergencyPlan.autoStopSec) * 1000
            else { return nil }
            return session
        }
    }
    /// An entry from the Watch waiting to be saved on this iPhone.
    public enum AuraPendingWatchItem: Sendable {
        case eeg(AuraWatchEegMessage)
        case detection(AuraWatchDetectionMessage)
    }
#endif
