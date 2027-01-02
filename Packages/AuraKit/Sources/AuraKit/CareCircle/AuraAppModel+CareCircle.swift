// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraNotify
    import AuraStore
    import AuraSync
    import BackgroundTasks
    import CoreLocation
    import Foundation
    import UIKit

    extension AuraAppModel {
        /// A recording started or ended here (N16, N17): the other devices are alerted through the
        /// relay when it is on, and after the end this device looks for them for three minutes.
        func recordingLifecycle(_ event: RecordingLifecycle) {
            guard usesDevicePreferences else { return }
            switch event {
            case .started(let session):
                Task {
                    alertPlace = nil
                    if AlertKitStore.load()?.alertLocation == true {
                        alertPlace = await AuraAlertLocation.current(within: 3)
                    }
                    await sendAlert(.started, session: session)
                }
            case .seizureEnded(let session):
                Task { await sendAlert(.seizureEnded, session: session) }
            case .ended(let session):
                Task {
                    await sendAlert(.ended, session: session)
                    await careCircle?.search(for: 180)
                }
            }
        }

        /// Seals and sends one alert to the Care Circle's devices that follow this person (relay.md
        /// rules 8, 9). Does nothing without a relay, without a Care Circle or with the choice off.
        func sendAlert(_ kind: AlertContent.Kind, session: RecordingSession) async {
            guard AuraRelayConfig.isAvailable, let kit = AlertKitStore.load(), kit.relayOn else {
                return
            }
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            let name =
                kit.namesInAlerts
                ? auraDisplayName(patients.first { $0.id == session.patientId }) : nil
            let content = AlertContent(
                kind: kind, from: kit.deviceId, recordingId: session.seizureId,
                personId: session.patientId, name: name, startMs: session.startMs,
                alertAtMs: session.startMs + Int64(plan.alertSec) * 1000,
                endMs: kind == .ended
                    ? (session.endedAtMs ?? now)
                    : kind == .seizureEnded ? (session.seizureEndMs ?? now) : nil,
                sentMs: now,
                place: kit.alertLocation ? alertPlace : nil)
            await AuraRelayConfig.send(content, kit: kit)
        }

        /// Keeps the alert kit in the shared Keychain in step with the Care Circle (relay.md rule 14).
        func publishAlertKit() async {
            guard usesDevicePreferences else { return }
            guard let careCircle = careCircle?.careCircle,
                let kit = await AlertKit.make(careCircle: careCircle)
            else {
                AlertKitStore.delete()
                alertKitNotSaved = false
                return
            }
            // A refusal (a full or locked Keychain) is shown on Home and tried again next time.
            alertKitNotSaved = !AlertKitStore.save(kit)
            // A push token is asked for only when a relay exists and the Care Circle uses it.
            if AuraRelayConfig.isAvailable, kit.relayOn, careCircle.deviceId == kit.deviceId,
                kit.members.contains(where: { $0.deviceId == kit.deviceId && $0.alerts })
            {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }

        /// A new push token (N17): when the relay exists and this device takes alerts, its sealed
        /// address and push secret go into its own device record, which only the Care Circle syncs.
        public func pushTokenArrived(_ token: Data) async {
            guard let relayKey = AuraRelayConfig.publicKey, let careCircle,
                let me = careCircle.me, me.alerts
            else { return }
            let secret = me.pushSecret ?? Relay.makeSecret()
            #if DEBUG
                let production = false
            #else
                let production = true
            #endif
            guard
                let address = try? Relay.sealAddress(
                    token: token, production: production,
                    bundleId: Bundle.main.bundleIdentifier ?? "eu.greymatter.auratrack7",
                    secret: secret,
                    critical: me.criticalAlerts, relayPublicKey: relayKey)
            else { return }
            await careCircle.update(me.id) { device in
                device.pushAddress = address
                device.pushSecret = secret
            }
        }
    }

    /// One location fix for an alert, only when the Care Circle chose to share the place and the
    /// person already allowed location: a recording never asks for a permission. Gives up after a
    /// few seconds, so the alert is never held back for it.
    enum AuraAlertLocation {
        @MainActor static func current(within seconds: Double) async -> AlertContent.Place? {
            let status = CLLocationManager().authorizationStatus
            guard status == .authorizedWhenInUse || status == .authorizedAlways else { return nil }
            return await withTaskGroup(of: AlertContent.Place?.self) { group in
                group.addTask {
                    do {
                        for try await update in CLLocationUpdate.liveUpdates() {
                            if let fix = update.location, fix.horizontalAccuracy >= 0 {
                                return AlertContent.Place(
                                    latitude: fix.coordinate.latitude,
                                    longitude: fix.coordinate.longitude,
                                    accuracy: fix.horizontalAccuracy)
                            }
                        }
                    } catch {}
                    return nil
                }
                group.addTask {
                    try? await Task.sleep(for: .seconds(seconds))
                    return nil
                }
                let first = await group.next() ?? nil
                group.cancelAll()
                return first
            }
        }
    }

    /// Background sync (N16, sync.md rule 23): when iOS gives the app a moment, it looks for the
    /// Care Circle's devices for half a minute. iOS decides when, and never for a closed app.
    public enum AuraSyncTask {
        public static let identifier = "eu.greymatter.auratrack7.sync"

        @MainActor public static func register() {
            BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) {
                task in
                MainActor.assumeIsolated {
                    let work = Task { @MainActor in
                        if let careCircle = AuraAppModel.current?.careCircle {
                            await careCircle.search(for: 25)
                            try? await Task.sleep(for: .seconds(26))
                        }
                        task.setTaskCompleted(success: true)
                        schedule()
                    }
                    task.expirationHandler = { work.cancel() }
                }
            }
        }

        @MainActor public static func schedule() {
            guard AuraAppModel.current?.careCircle?.phase == .member else { return }
            let request = BGAppRefreshTaskRequest(identifier: identifier)
            request.earliestBeginDate = Date().addingTimeInterval(30 * 60)
            try? BGTaskScheduler.shared.submit(request)
        }
    }
#endif
