// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import AuraStore
    import Foundation
    import SwiftUI

    #if canImport(AlarmKit)
        import AlarmKit
    #endif

    /// The person's choice about sound alarms (X-109). Off by default: a sound that rings through
    /// silent mode and Focus is something the person turns on. Kept in the app group so the Lock
    /// Screen entry points read the same choice.
    public enum AuraAlertPreferences {
        private static let key = "alarmsOn"

        private static var defaults: UserDefaults {
            UserDefaults(suiteName: AuraLockedStart.appGroup) ?? .standard
        }

        public static var alarmsOn: Bool {
            get { defaults.bool(forKey: key) }
            set { defaults.set(newValue, forKey: key) }
        }
    }

    /// The alerts of a recording: always the notifications, and the sound alarms when turned on.
    public enum AuraAlerts {
        public static func scheduler() -> any AlertScheduler {
            #if canImport(AlarmKit)
                if AuraAlertPreferences.alarmsOn {
                    return CombinedAlertScheduler(
                        base: SystemAlertScheduler(), extras: [AlarmKitAlertScheduler()])
                }
            #endif
            return SystemAlertScheduler()
        }
    }

    /// The alert scheduler the app uses: it looks at the person's choice each time, so turning the
    /// sound alarms on or off takes effect at the next recording.
    public struct AuraAlertScheduler: AlertScheduler {
        public init() {}
        public func schedule(_ alerts: [ScheduledAlert], nowMs: Int64) async {
            await AuraAlerts.scheduler().schedule(alerts, nowMs: nowMs)
        }
        public func cancelAll() async {
            // Cancel both kinds whatever the setting is now, so nothing is left ringing.
            await SystemAlertScheduler().cancelAll()
            #if canImport(AlarmKit)
                await AlarmKitAlertScheduler().cancelAll()
            #endif
        }
        public func permissions() async -> AlertPermissions {
            await AuraAlerts.scheduler().permissions()
        }
        public func requestPermission() async {
            await SystemAlertScheduler().requestPermission()
        }
    }

    #if canImport(AlarmKit)
        struct AuraAlarmMetadata: AlarmMetadata {}

        /// Alarms for the warning, the alert and the 12-minute stop, through AlarmKit. They ring
        /// through silent mode and Focus (X-109). Only with the person's permission; the
        /// notifications still fire without it.
        public struct AlarmKitAlertScheduler: AlertScheduler {
            public init() {}

            private static func id(_ kind: ScheduledAlert.Kind) -> UUID {
                let last: UInt8 =
                    switch kind {
                    case .warning: 1
                    case .alert: 2
                    case .autoStop: 3
                    }
                return UUID(uuid: (0xA7, 0x07, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, last))
            }

            public func schedule(_ alerts: [ScheduledAlert], nowMs: Int64) async {
                guard AlarmManager.shared.authorizationState == .authorized else { return }
                for alert in alerts {
                    let title = LocalizedStringResource(stringLiteral: alert.title)
                    let alertContent: AlarmPresentation.Alert
                    if #available(iOS 26.1, *) {
                        alertContent = AlarmPresentation.Alert(title: title)
                    } else {
                        alertContent = AlarmPresentation.Alert(
                            title: title,
                            stopButton: AlarmButton(
                                text: "Stop", textColor: .white, systemImageName: "stop.circle"))
                    }
                    let presentation = AlarmPresentation(alert: alertContent)
                    let attributes = AlarmAttributes(
                        presentation: presentation, metadata: AuraAlarmMetadata(),
                        tintColor: Color.accentColor)
                    let fire = Date(timeIntervalSince1970: Double(alert.fireAtMs) / 1000)
                    let configuration = AlarmManager.AlarmConfiguration<AuraAlarmMetadata>.alarm(
                        schedule: .fixed(fire), attributes: attributes, sound: .default)
                    _ = try? await AlarmManager.shared.schedule(
                        id: Self.id(alert.kind), configuration: configuration)
                }
            }

            public func cancelAll() async {
                for kind in [ScheduledAlert.Kind.warning, .alert, .autoStop] {
                    try? AlarmManager.shared.cancel(id: Self.id(kind))
                }
            }

            public func permissions() async -> AlertPermissions {
                let state: Bool? =
                    switch AlarmManager.shared.authorizationState {
                    case .authorized: true
                    case .denied: false
                    default: nil
                    }
                return AlertPermissions(alarmsAllowed: state)
            }

            public func requestPermission() async {
                _ = try? await AlarmManager.shared.requestAuthorization()
            }
        }
    #endif
#endif
