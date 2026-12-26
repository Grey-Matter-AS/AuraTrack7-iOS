// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// The code catalogue (docs/spec/catalogue.json, version 2), read from the package resource.
public struct Catalogue: Sendable {
    public let version: Int
    /// Number of entries in each list, keyed by the list's name in the file.
    public let counts: [String: Int]
    /// Every code that has a label: all lists but the ILAE kinds (groups, categories, body regions,
    /// sub-regions and parts included). 325 in version 2.
    public let codes: Set<String>
    /// The kinds of generalized seizure (answers of the ILAE 2025 classification, `rules.md`).
    public let ilaeGeneralizedKinds: Set<String>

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

public enum CatalogueError: Error, Sendable {
    case missing
    case unreadable
}
