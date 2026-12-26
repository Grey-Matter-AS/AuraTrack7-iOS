// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Checks the vector files against the format rules in docs/spec/README.md.
/// It checks the form of the files, never whether an expected value is clinically right.
public enum VectorLint {
    public static let supportedSpecVersion = 1
    public static let supportedDataVersion = 2
    public static let knownSources: Set<String> = ["standard", "crosscheck", "hand", "example"]
    public static let knownStatuses: Set<String> = ["example", "proposed", "approved"]

    /// One line per problem, each starting with the file name. Empty means no problems.
    public static func problems(in entries: [VectorFileEntry]) -> [String] {
        var problems: [String] = []
        var seenIDs: Set<String> = []
        for entry in entries {
            let file = entry.file
            let name = entry.fileName
            if file.area != name {
                problems.append("\(name): area '\(file.area)' must equal the file name")
            }
            if file.specVersion != supportedSpecVersion {
                problems.append(
                    "\(name): specVersion \(file.specVersion) is not \(supportedSpecVersion)")
            }
            if file.dataVersion != supportedDataVersion {
                problems.append(
                    "\(name): dataVersion \(file.dataVersion) is not \(supportedDataVersion)")
            }
            for item in file.cases {
                problems += caseProblems(item, area: file.area, fileName: name)
                if !seenIDs.insert(item.id).inserted {
                    problems.append("\(name): duplicate id '\(item.id)'")
                }
            }
        }
        return problems
    }

    private static func caseProblems(
        _ item: VectorCase, area: String, fileName: String
    ) -> [String] {
        var problems: [String] = []
        let label = "\(fileName): \(item.id)"
        if !hasValidID(item.id, area: area) {
            problems.append("\(label): id must be '\(area)-' followed by digits")
        }
        if isBlank(item.rule) { problems.append("\(label): rule is empty") }
        if isBlank(item.title) { problems.append("\(label): title is empty") }
        if isBlank(item.why) { problems.append("\(label): why is empty") }
        if !knownSources.contains(item.source) {
            problems.append("\(label): unknown source '\(item.source)'")
        }
        if !knownStatuses.contains(item.status) {
            problems.append("\(label): unknown status '\(item.status)'")
        }
        if item.status == "approved" {
            if let date = item.approvedOn {
                if !isDate(date) {
                    problems.append("\(label): approvedOn '\(date)' is not YYYY-MM-DD")
                }
            } else {
                problems.append("\(label): approved without approvedOn")
            }
        }
        if (item.source == "example") != (item.status == "example") {
            problems.append("\(label): source and status must both be 'example', or neither")
        }
        if item.source == "standard", isBlank(item.reference) {
            problems.append("\(label): source 'standard' needs a reference")
        }
        if item.source == "crosscheck", isBlank(item.tool) {
            problems.append("\(label): source 'crosscheck' needs a tool")
        }
        return problems
    }

    private static func hasValidID(_ id: String, area: String) -> Bool {
        let prefix = area + "-"
        guard id.hasPrefix(prefix) else { return false }
        let number = id.dropFirst(prefix.count)
        return !number.isEmpty && number.allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func isBlank(_ text: String?) -> Bool {
        text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    private static func isDate(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else {
            return false
        }
        guard let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else {
            return false
        }
        return year >= 2026 && (1...12).contains(month) && (1...31).contains(day)
    }
}
