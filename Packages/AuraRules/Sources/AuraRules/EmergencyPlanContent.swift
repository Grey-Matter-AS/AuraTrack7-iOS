// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The emergency plan's content for one person (docs/spec/rules.md#emergency-plan-content): the
/// doctor's written instructions as the family typed them, the contacts chosen from iPhone
/// Contacts and the emergency number. The app adds no advice of its own; empty parts are not
/// shown. The clinical rules (alert time, cluster, 12-minute stop) are `EmergencyPlan`, unchanged.
public struct EmergencyPlanContent: Sendable, Equatable {
    /// A contact as chosen (D-35): from the iPhone's Contacts, anyone with a number, copied; or
    /// a Caregiver of the Care Circle (`caregiverId`), whose current name and number are read from
    /// the circle, with the last ones copied here so they stay if the Caregiver leaves.
    public struct Contact: Sendable, Equatable, Hashable {
        public var name: String
        public var phone: String
        /// A Caregiver of the Care Circle, or nil for a contact chosen from Contacts.
        public var caregiverId: String?

        public init(name: String, phone: String, caregiverId: String? = nil) {
            self.name = name
            self.phone = phone
            self.caregiverId = caregiverId
        }

        public var json: AuraJSON {
            var fields: [String: AuraJSON] = ["name": .string(name), "phone": .string(phone)]
            if let caregiverId { fields["caregiverId"] = .string(caregiverId) }
            return .object(fields)
        }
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

    /// The contacts in a stored value, or nil when the value is not allowed: at most 3 of both
    /// kinds together, each with a name of 1 to 120 characters and a phone number of 1 to 40; a
    /// Caregiver's id, when there, 1 to 120.
    public static func contacts(json: AuraJSON) -> [Contact]? {
        guard let items = json.arrayValue, items.count <= maxContacts else { return nil }
        var result: [Contact] = []
        for item in items {
            guard let fields = item.objectValue, let name = fields["name"]?.stringValue,
                let phone = fields["phone"]?.stringValue,
                (1...120).contains(name.count), (1...40).contains(phone.count)
            else { return nil }
            var caregiver: String?
            if let value = fields["caregiverId"] {
                guard let id = value.stringValue, (1...120).contains(id.count) else { return nil }
                caregiver = id
            }
            result.append(Contact(name: name, phone: phone, caregiverId: caregiver))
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
        // N12.15: beyond the first list. The medical number (an ambulance) where the country has
        // one. Every entry is proposed until checked against an official source; a country left
        // out gets 112 and "check the local number", never a guess.
        // Europe, outside the first list.
        "MC": "112", "SM": "118", "AD": "112", "FO": "112", "MD": "112", "TR": "112",
        "GE": "112", "RS": "194", "BA": "124", "ME": "124", "MK": "194", "AL": "127",
        "UA": "103", "BY": "103", "RU": "103", "AZ": "103", "KZ": "103", "UZ": "103",
        // The Americas.
        "PR": "911", "MX": "911", "CR": "911", "PA": "911", "DO": "911", "EC": "911",
        "UY": "911", "BR": "192", "AR": "107", "CL": "131", "CO": "123", "PE": "106",
        // Asia.
        "JP": "119", "KR": "119", "TW": "119", "CN": "120", "HK": "999", "MO": "999",
        "SG": "995", "MY": "999", "TH": "1669", "VN": "115", "PH": "911", "IN": "112",
        "BD": "999",
        // The Middle East and Africa.
        "AE": "998", "SA": "997", "QA": "999", "BH": "999", "KW": "112", "OM": "9999",
        "IL": "101", "JO": "911", "LB": "140", "EG": "123", "TN": "190", "ZA": "10177",
        "KE": "999", "NG": "112",
    ]

    /// The EU and EEA, where 112 reaches emergency services by law: a country number other than
    /// 112 is shown with "112 also works" (rules.md#trips 4).
    public static let law112: Set<String> = [
        "AT", "BE", "BG", "HR", "CY", "CZ", "DK", "EE", "FI", "FR", "DE", "GR", "HU", "IE",
        "IT", "LV", "LT", "LU", "MT", "NL", "PL", "PT", "RO", "SK", "SI", "ES", "SE", "IS",
        "LI", "NO",
    ]

    public static let fallbackNumber = "112"

    public static func number(region: String?) -> String {
        guard let region else { return fallbackNumber }
        return numbers[region.uppercased()] ?? fallbackNumber
    }
}
