// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// Every system permission the app asks for, in one list. The set-up wizard's Permissions page and
/// Settings → Permissions are both drawn from it, so a permission is always asked in the wizard and
/// can be granted later in Settings. Each entry says what it is for and what happens without it;
/// safety never depends on one (D-20). A unit test compares `usageKey` with the app's Info.plist, so
/// a permission cannot be added without its reason; the page's switches are exhaustive, so it
/// cannot be added without its row either.
public enum AuraPermission: String, CaseIterable, Sendable, Identifiable {
    case notifications
    case timeSensitive
    case criticalAlerts
    case alarms
    case faceID
    case location
    case camera
    case microphone
    case health
    case localNetwork

    public var id: String { rawValue }

    /// The Info.plist key holding the reason iOS shows when it asks, or nil when iOS needs none.
    public var usageKey: String? {
        switch self {
        case .notifications, .timeSensitive, .criticalAlerts: nil
        case .alarms: "NSAlarmKitUsageDescription"
        case .faceID: "NSFaceIDUsageDescription"
        case .location: "NSLocationWhenInUseUsageDescription"
        case .camera: "NSCameraUsageDescription"
        case .microphone: "NSMicrophoneUsageDescription"
        case .health: "NSHealthShareUsageDescription"
        case .localNetwork: "NSLocalNetworkUsageDescription"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .notifications: "Notifications"
        case .timeSensitive: "Time Sensitive"
        case .criticalAlerts: "Critical Alerts"
        case .alarms: "Alarms"
        case .faceID: "Face ID"
        case .location: "Location"
        case .camera: "Camera"
        case .microphone: "Microphone"
        case .health: "Apple Health"
        case .localNetwork: "Local Network"
        }
    }

    var systemImage: String {
        switch self {
        case .notifications: "bell.badge"
        case .timeSensitive: "clock.badge.exclamationmark"
        case .criticalAlerts: "exclamationmark.triangle"
        case .alarms: "alarm"
        case .faceID: "faceid"
        case .location: "location"
        case .camera: "camera"
        case .microphone: "mic"
        case .health: "heart.text.square"
        case .localNetwork: "network"
        }
    }

    /// What the permission is for.
    var reason: LocalizedStringKey {
        switch self {
        case .notifications:
            "Shows the warning, the alert, the 12-minute stop and dose reminders when the app is closed."
        case .timeSensitive:
            "Lets the alert through a Focus."
        case .criticalAlerts:
            "Sounds the alert even when this device is silenced. Only if Apple allows it for this app."
        case .alarms:
            "Sounds an alarm for the warning, the alert and the 12-minute stop, even when this device is silenced or in a Focus. Off unless you turn on Sound Alarms."
        case .faceID:
            "Unlocks the app when App Lock is on."
        case .location:
            "Finds the country you are in when you open the travel card, to show the local emergency number. The location is sent to Apple Maps to name the country. It is not kept."
        case .camera:
            "Films a seizure when you tap Video during a recording, and reads a medication box or pharmacy label to fill in the form. Videos are kept in the app. A box scan is not kept."
        case .microphone:
            "Records sound with a seizure video. Only while filming."
        case .health:
            "Reads State of Mind and Cycle Tracking to fill in the wellbeing check-in, for the person whose device this is, chosen in Settings > Wellbeing. The app only reads from Health and never writes to it."
        case .localNetwork:
            "Finds your Care Circle's other devices on the same Wi-Fi to sync records directly between them. You are asked the first time the Care Circle looks for them. To change it, go to Settings > Privacy & Security > Local Network."
        }
    }

    /// What happens without it.
    var without: LocalizedStringKey {
        switch self {
        case .notifications: "Without them the alert only shows while the app is open."
        case .timeSensitive: "Without it the alert may be held back by Focus modes."
        case .criticalAlerts: "Optional. Without it the alert follows this device's sound settings."
        case .alarms: "Without it the alerts are notifications only."
        case .faceID: "Without it the app is unlocked with this device's passcode."
        case .location: "Without it, choose the country on the travel card yourself."
        case .camera: "Without it there is no video, and medication details are typed in."
        case .microphone: "Without it the video has no sound."
        case .health: "Without it, the check-in is filled in by hand."
        case .localNetwork: "Without it the Care Circle syncs by QR codes and files."
        }
    }
}
