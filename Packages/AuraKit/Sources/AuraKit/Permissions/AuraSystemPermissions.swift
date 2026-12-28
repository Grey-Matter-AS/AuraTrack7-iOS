// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import CoreLocation
    import Foundation
    import LocalAuthentication
    import MapKit

    /// Face ID: asked the first time the app uses it. iOS does not say whether it was asked, only
    /// whether it is refused, so the app remembers that it asked. Touch ID and the passcode need
    /// no permission, so the row shows only on a phone with Face ID.
    enum AuraFaceID {
        private static let askedKey = "aura.permission.faceIDAsked"

        static var isOnThisPhone: Bool {
            let context = LAContext()
            var error: NSError?
            _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            return context.biometryType == .faceID
        }

        /// true allowed, false refused (or not set up), nil not asked yet.
        static var state: Bool? {
            let context = LAContext()
            var error: NSError?
            let usable = context.canEvaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics, error: &error)
            if !usable { return false }
            return UserDefaults.standard.bool(forKey: askedKey) ? true : nil
        }

        /// Asks once by unlocking with Face ID; the reason is the Info.plist text.
        static func request(reason: String) async {
            let context = LAContext()
            _ = try? await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
            UserDefaults.standard.set(true, forKey: askedKey)
        }
    }

    /// Location, while the app is in use: only for the travel card's emergency number.
    @MainActor
    final class AuraLocation: NSObject, @MainActor CLLocationManagerDelegate {
        private let manager = CLLocationManager()
        private var waiting: CheckedContinuation<Void, Never>?

        override init() {
            super.init()
            manager.delegate = self
        }

        /// true allowed, false refused or restricted, nil not asked yet.
        var state: Bool? {
            switch manager.authorizationStatus {
            case .notDetermined: nil
            case .authorizedWhenInUse, .authorizedAlways: true
            default: false
            }
        }

        /// Asks, and returns when the person has answered.
        func request() async {
            guard state == nil else { return }
            await withCheckedContinuation { continuation in
                waiting = continuation
                manager.requestWhenInUseAuthorization()
            }
        }

        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
            guard state != nil, let waiting else { return }
            self.waiting = nil
            waiting.resume()
        }

        /// The country the phone is in (ISO region code), or nil without permission or a fix.
        /// The location goes to Apple Maps to name the country and is not kept.
        func currentRegion() async -> String? {
            if state == nil { await request() }
            guard state == true else { return nil }
            var location: CLLocation?
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let found = update.location {
                        location = found
                        break
                    }
                    if update.authorizationDenied || update.authorizationRestricted { break }
                }
            } catch {
                return nil
            }
            guard let location, let request = MKReverseGeocodingRequest(location: location)
            else { return nil }
            let items = try? await request.mapItems
            return items?.first?.addressRepresentations?.region?.identifier
        }
    }
#endif
