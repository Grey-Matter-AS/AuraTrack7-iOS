// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import UserNotifications

// Set AURA_NOTIFY_LINKED (Active Compilation Conditions) once the AuraNotify package product is
// linked to this target; until then every push shows the neutral text below.
#if AURA_NOTIFY_LINKED
    import AuraNotify
#endif

/// Opens a sealed alert from the relay, checks who sent it against this device's own copy of the
/// Care Circle, and shows it; anything it cannot check is never shown as an alert (relay.md 11 to 13).
final class NotificationService: UNNotificationServiceExtension {
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var fallback: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        let fallback = UNMutableNotificationContent()
        fallback.title = "AuraTrack7"
        fallback.body = String(localized: "AuraTrack7 received a message it could not check.")
        fallback.interruptionLevel = .passive
        self.fallback = fallback
        #if AURA_NOTIFY_LINKED
            nonisolated(unsafe) let handler = contentHandler
            nonisolated(unsafe) let request = request
            Task {
                let content = await RemoteAlert.handle(request)
                handler(content)
            }
        #else
            contentHandler(fallback)
        #endif
    }

    override func serviceExtensionTimeWillExpire() {
        // Out of time: the refused text, never the alert unchecked.
        if let contentHandler, let fallback { contentHandler(fallback) }
    }
}
