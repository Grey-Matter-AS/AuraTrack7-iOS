// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// The app's App Store page, from the Info.plist key `AuraAppStoreURL` (empty until the app is
/// listed). Used where a device must be updated to keep sharing with its Care Circle (D-34).
enum AuraAppStoreLink {
    static var url: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "AuraAppStoreURL") as? String,
            !text.isEmpty, let url = URL(string: text), url.scheme == "https"
        else { return nil }
        return url
    }
}
