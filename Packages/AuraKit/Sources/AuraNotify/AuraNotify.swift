// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraCrypto
    import AuraSync
    import Foundation
    import Security
    import UserNotifications

    /// The alert kit in the app group's shared Keychain (docs/spec/relay.md rule 14): this device only,
    /// readable after the first unlock, so the notification service extension and a Lock Screen start
    /// can use it.
    public enum AlertKitStore {
        public static let accessGroup = "group.eu.greymatter.auratrack7"
        static let service = "eu.greymatter.auratrack7.alertkit"
        static let account = "kit"

        private static var query: [String: Any] {
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecAttrAccessGroup as String: accessGroup,
                kSecUseDataProtectionKeychain as String: true,
            ]
        }

        /// False when the Keychain refused it: the caller says so, never silently (2027-01-01).
        @discardableResult
        public static func save(_ kit: AlertKit) -> Bool {
            guard let data = try? JSONEncoder().encode(kit) else { return false }
            let update: [String: Any] = [
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]
            let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
            if status == errSecItemNotFound {
                var add = query
                add.merge(update) { $1 }
                return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
            }
            return status == errSecSuccess
        }

        public static func load() -> AlertKit? {
            var request = query
            request[kSecReturnData as String] = true
            request[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
                let data = result as? Data
            else { return nil }
            return try? JSONDecoder().decode(AlertKit.self, from: data)
        }

        public static func delete() {
            SecItemDelete(query as CFDictionary)
        }
    }

    /// Alert ids already shown (replay check, relay.md rule 11). Ids only, no content; the last 200.
    public enum SeenAlerts {
        static let key = "aura.alerts.seen"

        static var defaults: UserDefaults? { UserDefaults(suiteName: AlertKitStore.accessGroup) }

        public static func all() -> Set<String> {
            Set(defaults?.stringArray(forKey: key) ?? [])
        }

        public static func add(_ id: String) {
            var list = defaults?.stringArray(forKey: key) ?? []
            list.append(id)
            defaults?.set(Array(list.suffix(200)), forKey: key)
        }
    }

    /// What the notification service extension does with a push from the relay (relay.md rules 11
    /// to 13). Never shows a refused alert as an alert.
    public enum RemoteAlert {
        public static let category = "aura.remote"
        public static func longId(_ recordingId: String) -> String {
            "aura.remote.long.\(recordingId)"
        }

        /// Opens the payload `p`, checks it, and rewrites the notification. Returns the content to show.
        public static func handle(
            _ request: UNNotificationRequest,
            nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
        ) async -> UNNotificationContent {
            let shown =
                (request.content.mutableCopy() as? UNMutableNotificationContent)
                ?? UNMutableNotificationContent()
            guard let payload = request.content.userInfo["p"] as? String,
                let kit = AlertKitStore.load()
            else { return refused(shown) }
            switch Alerts.open(payload: payload, kit: kit, seen: SeenAlerts.all(), nowMs: nowMs) {
            case .failure:
                return refused(shown)
            case .success(let (alert, sender)):
                SeenAlerts.add(alert.id)
                await describe(alert, sender: sender, into: shown)
                return shown
            }
        }

        static func refused(_ content: UNMutableNotificationContent) -> UNNotificationContent {
            content.title = "AuraTrack7"
            content.subtitle = ""
            content.body = String(localized: "AuraTrack7 received a message it could not check.")
            content.userInfo = [:]
            content.interruptionLevel = .passive
            content.sound = nil
            return content
        }

        static func describe(
            _ alert: AlertContent, sender: AlertKit.Member,
            into content: UNMutableNotificationContent
        ) async {
            let start = Date(timeIntervalSince1970: Double(alert.st) / 1000)
            let time = start.formatted(date: .omitted, time: .shortened)
            let who = alert.n.map { "\($0) · " } ?? ""
            let minutes = max(1, Int((alert.al - alert.st) / 60_000))
            var info: [String: Any] = [
                "kind": alert.k.rawValue, "rid": alert.rid, "pid": alert.pid,
            ]
            if let loc = alert.loc {
                info["la"] = loc.latitude
                info["lo"] = loc.longitude
            }
            content.userInfo = info
            content.categoryIdentifier = category
            content.threadIdentifier = "aura.remote.\(alert.rid)"
            let place = alert.loc == nil ? "" : " " + String(localized: "Place shared.")
            let center = UNUserNotificationCenter.current()
            switch alert.k {
            case .started:
                content.title = String(localized: "Seizure recording started")
                content.body =
                    who + String(localized: "Started at \(time) on \(sender.name).") + place
                await scheduleLong(alert, minutes: minutes, who: who, center: center)
            case .long:
                content.title = String(localized: "Long seizure: over \(minutes) minutes")
                content.body = who + String(localized: "Started at \(time).") + place
                center.removePendingNotificationRequests(withIdentifiers: [longId(alert.rid)])
            case .seizureEnded:
                let length = max(0, (alert.en ?? alert.sent) - alert.st) / 1000
                let text = Duration.seconds(length).formatted(.time(pattern: .minuteSecond))
                content.title = String(localized: "Seizure ended")
                content.body =
                    who
                    + String(
                        localized: "Started at \(time), lasted \(text). Recovery is being timed.")
                content.interruptionLevel = .active
                center.removePendingNotificationRequests(withIdentifiers: [longId(alert.rid)])
            case .ended:
                let length = max(0, (alert.en ?? alert.sent) - alert.st) / 1000
                let text = Duration.seconds(length).formatted(.time(pattern: .minuteSecond))
                content.title = String(localized: "Recording ended")
                content.body = who + String(localized: "Started at \(time), lasted \(text).")
                content.interruptionLevel = .active
                center.removePendingNotificationRequests(withIdentifiers: [longId(alert.rid)])
            }
        }

        /// This device's own reminder at the alert time, so it reaches the carer even if the
        /// sender's phone sleeps (rule 12).
        static func scheduleLong(
            _ alert: AlertContent, minutes: Int, who: String, center: UNUserNotificationCenter
        ) async {
            let wait = Double(alert.al - Int64(Date().timeIntervalSince1970 * 1000)) / 1000
            guard wait > 1 else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Long seizure: over \(minutes) minutes")
            content.body = who + String(localized: "No end has been received. Check on them.")
            content.categoryIdentifier = category
            content.threadIdentifier = "aura.remote.\(alert.rid)"
            content.interruptionLevel = .timeSensitive
            content.sound = .defaultCritical
            content.userInfo = ["kind": "long", "rid": alert.rid, "pid": alert.pid]
            let request = UNNotificationRequest(
                identifier: longId(alert.rid), content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false))
            try? await center.add(request)
        }
    }

    /// The relay's address and public key, from the app's Info.plist (`AuraRelayURL`,
    /// `AuraRelayPublicKey`); both empty until the relay is deployed (D-29), so alerts stay off.
    public enum AuraRelayConfig {
        public static var url: URL? {
            guard let text = Bundle.main.object(forInfoDictionaryKey: "AuraRelayURL") as? String,
                !text.isEmpty, let url = URL(string: text), url.scheme == "https"
            else { return nil }
            return url
        }

        public static var publicKey: Data? {
            guard
                let text = Bundle.main.object(forInfoDictionaryKey: "AuraRelayPublicKey")
                    as? String,
                !text.isEmpty
            else { return nil }
            return Base64URL.decode(text)
        }

        public static var isAvailable: Bool { url != nil && publicKey != nil }

        /// What a send did, per recipient: passed on to the relay, or not (an error, a timeout, a
        /// refusal). A failure is reported, never taken for a delivery (C7).
        public struct SendReport: Sendable, Equatable {
            public var sent = 0
            public var failed = 0

            public init(sent: Int = 0, failed: Int = 0) {
                self.sent = sent
                self.failed = failed
            }
        }

        /// Sends one alert to every recipient through the relay. Does nothing without a relay or
        /// with the Care Circle's relay choice off: the Care Circle works without it (D-20). Only
        /// over HTTPS; `base` and `session` are parameters for the tests.
        @discardableResult
        public static func send(
            _ content: AlertContent, kit: AlertKit, base: URL? = url,
            session: URLSession = .shared
        ) async -> SendReport {
            var report = SendReport()
            guard kit.relayOn, let base, base.scheme == "https",
                let requests = try? Relay.requests(for: content, kit: kit)
            else { return report }
            let endpoint = base.appendingPathComponent("v1/send")
            for body in requests where !body.items.isEmpty {
                var request = URLRequest(url: endpoint, timeoutInterval: 15)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try? JSONEncoder().encode(body)
                let passed: Bool
                do {
                    let (_, response) = try await session.data(for: request)
                    passed =
                        (response as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) }
                        ?? false
                } catch {
                    passed = false
                }
                if passed {
                    report.sent += body.items.count
                } else {
                    report.failed += body.items.count
                }
            }
            return report
        }
    }
#endif
