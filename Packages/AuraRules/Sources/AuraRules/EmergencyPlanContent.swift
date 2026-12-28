// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The emergency plan's content for one person (docs/spec/rules.md#emergency-plan-content): the
/// doctor's written instructions as the family typed them, the contacts chosen from iPhone
/// Contacts and the emergency number. The app adds no advice of its own; empty parts are not
/// shown. The clinical rules (alert time, cluster, 12-minute stop) are `EmergencyPlan`, unchanged.
public struct EmergencyPlanContent: Sendable, Equatable {
    /// A contact as chosen: the name and number are copied, so they back up and sync.
    public struct Contact: Sendable, Equatable, Hashable {
        public var name: String
        public var phone: String

        public init(name: String, phone: String) {
            self.name = name
            self.phone = phone
        }

        public var json: AuraJSON { .object(["name": .string(name), "phone": .string(phone)]) }
    }

    public static let maxContacts = 3

    public var firstAid: String
    public var rescueInstructions: String
    public var callWhen: String
    /// The number as stored; empty means "from the region" (`number(region:)`).
    public var emergencyNumber: String
    /// `YYYY-MM-DD` or empty.
    public var reviewedOn: String
    public var contacts: [Contact]

    public init(
        firstAid: String = "", rescueInstructions: String = "", callWhen: String = "",
        emergencyNumber: String = "", reviewedOn: String = "", contacts: [Contact] = []
    ) {
        self.firstAid = firstAid
        self.rescueInstructions = rescueInstructions
        self.callWhen = callWhen
        self.emergencyNumber = emergencyNumber
        self.reviewedOn = reviewedOn
        self.contacts = contacts
    }

    /// Whether any written instruction is there (the contacts and number aside).
    public var hasInstructions: Bool {
        ![firstAid, rescueInstructions, callWhen].allSatisfy {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// The number to call: the stored one, else the region's. `fromRegion` says which.
    public func number(region: String?) -> (number: String, fromRegion: Bool) {
        let stored = emergencyNumber.trimmingCharacters(in: .whitespaces)
        if !stored.isEmpty { return (stored, false) }
        return (Self.number(region: region), true)
    }

    // MARK: Values

    /// A phone number as typed: digits, spaces, "+", "-", "(", ")", at most 20 characters, at
    /// least one digit; or empty.
    public static func isNumber(_ text: String) -> Bool {
        guard text.count <= 20 else { return false }
        if text.isEmpty { return true }
        let allowed = Set("0123456789+-() ")
        return text.allSatisfy(allowed.contains) && text.contains(where: \.isNumber)
    }

    /// A real calendar day `YYYY-MM-DD`.
    public static func isDay(_ text: String) -> Bool {
        LocalDates.parseDate(text, zone: TimeZone(identifier: "UTC") ?? .current) != nil
    }

    /// The contacts in a stored value, or nil when the value is not allowed: at most 3, each with
    /// a name of 1 to 120 characters and a phone number of 1 to 40.
    public static func contacts(json: AuraJSON) -> [Contact]? {
        guard let items = json.arrayValue, items.count <= maxContacts else { return nil }
        var result: [Contact] = []
        for item in items {
            guard let fields = item.objectValue, let name = fields["name"]?.stringValue,
                let phone = fields["phone"]?.stringValue,
                (1...120).contains(name.count), (1...40).contains(phone.count)
            else { return nil }
            result.append(Contact(name: name, phone: phone))
        }
        return result
    }

    // MARK: Emergency numbers

    /// The medical emergency number (an ambulance) by region, ISO 3166 alpha-2. Where a country
    /// has its own medical number it is used (Norway 113; 112 there is the police). To be checked
    /// in the clinical review (N23). A region not listed gets 112, which mobile phones in Europe
    /// and many other countries route to emergency services.
    public static let numbers: [String: String] = [
        "NO": "113", "SE": "112", "DK": "112", "FI": "112", "IS": "112",
        "DE": "112", "NL": "112", "BE": "112", "LU": "112", "ES": "112", "PT": "112",
        "IE": "112", "PL": "112", "EE": "112", "LV": "112", "LT": "112", "CZ": "112",
        "SK": "112", "SI": "112", "HR": "112", "HU": "112", "RO": "112", "BG": "112",
        "GR": "112", "CY": "112", "MT": "112", "LI": "112",
        "FR": "15", "IT": "118", "AT": "144", "CH": "144",
        "GB": "999", "US": "911", "CA": "911", "AU": "000", "NZ": "111",
    ]

    public static let fallbackNumber = "112"

    public static func number(region: String?) -> String {
        guard let region else { return fallbackNumber }
        return numbers[region.uppercased()] ?? fallbackNumber
    }
}
