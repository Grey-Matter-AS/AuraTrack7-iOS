// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation

    /// Where the locked entry points and the app meet: the app group folder (N7,
    /// docs/decisions/locked-start.md part D). Nothing here holds a record.
    public enum AuraLockedStart {
        public static let appGroup = "group.eu.greymatter.auratrack7"

        /// The shared folder, or `nil` when the app group is not set up for this build. Locked
        /// Start is then unavailable; the app itself is not affected (D-20).
        public static func sharedFolder() -> URL? {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
                .appendingPathComponent("LockedStart", isDirectory: true)
        }

        /// The recording is over: a new Start from outside may begin.
        public static func clearMarker() {
            guard let folder = sharedFolder() else { return }
            try? FileManager.default.removeItem(at: folder.appendingPathComponent("marker.json"))
        }

        /// What the person sees in Set-up about locked Start.
        public static var isSetUp: Bool {
            guard let folder = sharedFolder() else { return false }
            return LockedStartPoster(folder: folder).isAvailable
        }

        /// Starts a recording from outside the app (Control Center, Lock Screen, Siri, Action
        /// Button): seals the Start into the drop box, schedules the alerts and shows the Live
        /// Activity. Nothing else is read or changed.
        @MainActor
        public static func startFromOutside() async throws {
            guard let folder = sharedFolder() else { throw AuraLockedStartProblem.noAppGroup }
            let result: LockedStartResult
            do {
                result = try LockedStartPoster(folder: folder).start()
            } catch {
                throw AuraLockedStartProblem.notReady
            }
            guard !result.alreadyRunning else { return }
            let plan = EmergencyPlan(EmergencySettings(emergencyAlertMinutes: result.alertMinutes))
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            await AuraAlerts.scheduler().schedule(
                AlertSchedule.make(
                    startMs: result.startMs, plan: plan, nowMs: now,
                    lockScreenText: result.lockScreenText),
                nowMs: now)
            await AuraLiveActivity.start(
                startedAt: Date(timeIntervalSince1970: Double(result.startMs) / 1000),
                card: result.lockScreenText.map(AuraEmergencyText.card))
        }
    }

    /// The running recording of the app, when there is one, so a tap from the Live Activity
    /// goes to the screen's own controller. Set by the app model.
    @MainActor
    public enum AuraRecordingBridge {
        public static weak var controller: RecordingController?
    }

    extension AuraLockedStart {
        /// A tap from the Live Activity: End aura, End seizure or Back to normal. With the app's
        /// own recording running, it goes to that recording; otherwise it is sealed into the drop
        /// box for the locked recording and merged at unlock.
        @MainActor
        public static func tap(_ kind: RecordingEvent.Kind) async throws {
            if let controller = AuraRecordingBridge.controller, controller.isRecording {
                controller.send(kind)
            } else {
                guard let folder = sharedFolder() else { throw AuraLockedStartProblem.noAppGroup }
                do {
                    try LockedStartPoster(folder: folder).tap(kind)
                } catch {
                    throw AuraLockedStartProblem.noRecording
                }
            }
            switch kind {
            case .endAura: await AuraLiveActivity.update(phase: .seizure)
            case .endSeizure:
                await AuraLiveActivity.update(phase: .recovery)
                // No alert once the seizure has ended, though recovery is still timed (C1).
                await AuraAlertScheduler().cancelAll()
            case .backToNormal:
                await AuraLiveActivity.end()
                await AuraAlertScheduler().cancelAll()
            default: break
            }
        }
    }

    /// Why a start from outside did not work, in words the system shows.
    public enum AuraLockedStartProblem: Error, CustomLocalizedStringResourceConvertible {
        case noAppGroup, notReady, noRecording

        public var localizedStringResource: LocalizedStringResource {
            switch self {
            case .noAppGroup: "Start From the Lock Screen is not set up in this build."
            case .notReady: "Open AuraTrack7 once to turn on Start From the Lock Screen."
            case .noRecording: "No recording is running. Open AuraTrack7."
            }
        }
    }
#endif
