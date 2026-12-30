// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// The code catalogue (docs/spec/catalogue.json, version 2), read from the package resource.
public struct Catalogue: Sendable {
    public let version: Int
    /// Number of entries in each list, keyed by the list's name in the file.
    public let counts: [String: Int]
    /// Every code that has a label: all lists but the ILAE kinds (groups, categories, body regions,
    /// sub-regions and parts included). 262 in version 3.
    public let codes: Set<String>
    /// The kinds of generalized seizure (answers of the ILAE 2025 classification, `rules.md`).
    public let ilaeGeneralizedKinds: Set<String>
    /// The symptom categories, in catalogue order.
    public let symptomCategories: [String]
    /// The symptom groups, in catalogue order.
    public let symptomGroups: [SymptomGroup]
    /// Every symptom, in catalogue order.
    public let symptoms: [Symptom]
    /// The body map: regions, their sides or sub-areas, and parts.
    public let bodyRegions: [BodyRegion]
    public let findingGroups: [FindingGroup]
    public let findings: [Finding]
    public let triggers: [Trigger]
    /// The check-in's scale, Very Unpleasant to Very Pleasant (seven steps, in order).
    public let moods: [String]
    /// The feelings a check-in may add, in catalogue order.
    public let feelings: [String]
    /// The groups the factors are shown in, in order.
    public let wellbeingFactorGroups: [String]
    /// Every catalogue factor, with its group; `extra` ones are off until turned on.
    public let wellbeingFactors: [WellbeingFactor]
    /// The groups of the EEG diary's entries, in order.
    public let eegActivityGroups: [String]
    /// The EEG diary's entries, in catalogue order.
    public let eegActivities: [EegActivityKind]

    /// The catalogue shipped with the app.
    public static func bundled() throws -> Catalogue {
        guard let url = Bundle.module.url(forResource: "catalogue", withExtension: "json") else {
            throw CatalogueError.missing
        }
        return try Catalogue(json: try Data(contentsOf: url))
    }

    public init(json: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: json) as? [String: Any],
            let version = root["catalogueVersion"] as? Int
        else { throw CatalogueError.unreadable }
        var counts: [String: Int] = [:]
        var codes: Set<String> = []
        var kinds: Set<String> = []
        for (name, value) in root where name != "catalogueVersion" {
            guard let list = value as? [Any] else { continue }
            if name != "symptomCategories" { counts[name] = list.count }
            if name == "ilae2025Generalized" {
                kinds = Set(list.compactMap { $0 as? String })
            } else {
                Self.collect(list, into: &codes)
            }
        }
        ilaeGeneralizedKinds = kinds
        func list(_ name: String) -> [[String: Any]] { root[name] as? [[String: Any]] ?? [] }
        symptomCategories = (root["symptomCategories"] as? [String]) ?? []
        symptomGroups = list("symptomGroups").compactMap { o in
            (o["code"] as? String).map {
                SymptomGroup(
                    code: $0, category: o["category"] as? String ?? "",
                    skipRegion: o["skipRegion"] as? Bool ?? false)
            }
        }
        symptoms = list("symptoms").compactMap { o in
            (o["code"] as? String).map {
                Symptom(
                    code: $0, group: o["group"] as? String ?? "",
                    medicalTerm: o["medicalTerm"] as? String,
                    forceRegion: o["forceRegion"] as? String,
                    forceSubRegion: o["forceSubRegion"] as? String)
            }
        }
        bodyRegions = list("bodyRegions").compactMap { region in
            (region["code"] as? String).map { code in
                BodyRegion(
                    code: code,
                    subRegions: ((region["subRegions"] as? [[String: Any]]) ?? []).compactMap {
                        sub in
                        (sub["code"] as? String).map {
                            BodySubRegion(
                                code: $0,
                                parts: ((sub["parts"] as? [[String: Any]]) ?? []).compactMap {
                                    $0["code"] as? String
                                })
                        }
                    })
            }
        }
        findingGroups = list("findingGroups").compactMap { o in
            (o["code"] as? String).map { FindingGroup(code: $0, open: o["open"] as? Bool ?? false) }
        }
        findings = list("findings").compactMap { o in
            (o["code"] as? String).map {
                Finding(
                    code: $0, group: o["group"] as? String ?? "",
                    location: o["location"] as? Bool ?? false)
            }
        }
        triggers = list("triggers").compactMap { o in
            (o["code"] as? String).map { Trigger(code: $0, factor: o["factor"] as? String) }
        }
        moods = list("moods").compactMap { $0["code"] as? String }
        feelings = list("feelings").compactMap { $0["code"] as? String }
        wellbeingFactorGroups = list("wellbeingFactorGroups").compactMap { $0["code"] as? String }
        wellbeingFactors = list("wellbeingFactors").compactMap { o in
            (o["code"] as? String).map {
                WellbeingFactor(
                    code: $0, type: o["type"] as? String ?? "boolean",
                    unit: o["unit"] as? String ?? "", group: o["group"] as? String ?? "",
                    extra: o["extra"] as? Bool ?? false)
            }
        }
        eegActivityGroups = list("eegActivityGroups").compactMap { $0["code"] as? String }
        eegActivities = list("eegActivities").compactMap { o in
            (o["code"] as? String).map {
                EegActivityKind(
                    code: $0, group: o["group"] as? String ?? "",
                    moment: o["moment"] as? Bool ?? false)
            }
        }
        self.version = version
        self.counts = counts
        self.codes = codes
    }

    /// Entries are either a plain code or an object with a `code` and maybe nested lists.
    private static func collect(_ items: [Any], into codes: inout Set<String>) {
        for item in items {
            if let code = item as? String {
                codes.insert(code)
            } else if let object = item as? [String: Any] {
                if let code = object["code"] as? String { codes.insert(code) }
                for key in ["subRegions", "parts"] {
                    if let nested = object[key] as? [Any] { collect(nested, into: &codes) }
                }
            }
        }
    }
}

public struct SymptomGroup: Sendable, Equatable {
    public let code: String
    public let category: String
    /// Symptoms of this group have no place on the body (feelings, states, speech).
    public let skipRegion: Bool
}

public struct Symptom: Sendable, Equatable {
    public let code: String
    public let group: String
    public let medicalTerm: String?
    /// Always in this place (tongue biting is the mouth): nothing is asked.
    public let forceRegion: String?
    public let forceSubRegion: String?
}

public struct BodyRegion: Sendable, Equatable {
    public let code: String
    public let subRegions: [BodySubRegion]
}

public struct BodySubRegion: Sendable, Equatable {
    public let code: String
    public let parts: [String]
}

public struct FindingGroup: Sendable, Equatable {
    public let code: String
    /// Shown open at first.
    public let open: Bool
}

public struct Finding: Sendable, Equatable {
    public let code: String
    public let group: String
    /// Asks where on the body (weakness, numbness, injury).
    public let location: Bool
}

public struct Trigger: Sendable, Equatable {
    public let code: String
    /// The wellbeing factor it links to while that module is on (N12).
    public let factor: String?
}

public enum CatalogueError: Error, Sendable {
    case missing
    case unreadable
}

/// A factor asked at a wellbeing check-in: yes or no (`boolean`), a little to a lot (`scale`), or a
/// number with a unit. One the person added has a label in their own words and is in the "More
/// Factors" group.
public struct WellbeingFactor: Sendable, Equatable, Hashable {
    public static let ownGroup = "factor_group.more"
    public static let menstrualGroup = "factor_group.menstrual_cycle"
    public static let missedMedication = "factor.missed_medication"
    public static let periodToday = "factor.period_today"

    public let code: String
    public let type: String
    public let unit: String
    public let label: String?
    public let group: String
    /// Off until the person turns it on (Constipation, Recreational Drugs).
    public let extra: Bool

    public init(
        code: String, type: String, unit: String, label: String? = nil,
        group: String = WellbeingFactor.ownGroup, extra: Bool = false
    ) {
        self.code = code
        self.type = type
        self.unit = unit
        self.label = label
        self.group = group
        self.extra = extra
    }
}

/// An entry of the EEG diary's list: its group, and whether it is a moment (Went to Bed, Woke Up)
/// that has no length.
public struct EegActivityKind: Sendable, Equatable, Hashable {
    public let code: String
    public let group: String
    public let moment: Bool

    public init(code: String, group: String, moment: Bool = false) {
        self.code = code
        self.group = group
        self.moment = moment
    }
}
