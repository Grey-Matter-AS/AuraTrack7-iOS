// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

/// The glossary (docs/AuraTrack7/glossary.md) holds one term per meaning. This test reads the
/// app's Swift sources and fails when a retired term is back in an on-screen string, so the
/// wording cannot drift. Comments, accessibility identifiers ("aura.…") and setting keys are not
/// on screen and are skipped. Stored codes are never part of this: they stay as they are.
@Suite("Terminology")
struct AuraTerminologyTests {
    /// A retired term, the pattern that finds it, and the glossary term to use instead.
    private struct Retired {
        let pattern: String
        let use: String
    }

    private static let retired: [Retired] = [
        Retired(pattern: #"Back to Normal"#, use: "Back to Usual Self"),
        Retired(pattern: #"\bDiscard"#, use: "Cancel This Recording / Cancelled"),
        Retired(pattern: #"\bCancel Recording\b"#, use: "Cancel This Recording"),
        Retired(pattern: #"Typed in Later|typed in afterwards"#, use: "Entered Later"),
        Retired(pattern: #"Log Past Seizure"#, use: "Log a Past Seizure"),
        Retired(pattern: #"(?i)\bmedicines?\b"#, use: "Medication(s)"),
        Retired(pattern: #"Not Classified Yet"#, use: "Type Not Set"),
        Retired(pattern: #"Details Not Added"#, use: "Needs Details"),
        Retired(pattern: #"(?i)\bnot known\b"#, use: "Unknown"),
        Retired(pattern: #"(?i)\bclinician"#, use: "Care Team / your doctor"),
        Retired(pattern: #"(?i)\bneurologist"#, use: "Care Team / your doctor"),
        Retired(pattern: #"Log Symptoms"#, use: "Add Between-Seizure Note"),
        Retired(pattern: #"Unnamed Person"#, use: "The Person"),
        Retired(pattern: #"Feel Each Tap"#, use: "Haptics"),
        Retired(pattern: #"Take Up"#, use: "Restart Medication"),
        Retired(pattern: #"\b[Cc]arers?\b"#, use: "Caregiver (the stored code stays carer)"),
        // British English is the base language (glossary, decision 12).
        Retired(pattern: #"\b[Cc]olors?\b"#, use: "Colour"),
        Retired(pattern: #"\b[Cc]enter\b"#, use: "Centre (Control Centre)"),
        Retired(pattern: #"\bLicense\b"#, use: "Licence"),
        Retired(pattern: #"\b[Pp]ediatric"#, use: "Paediatric"),
    ]

    /// Proper names that keep their own spelling.
    private static let allowed = ["GNU General Public License"]

    /// Where on-screen text is written.
    private static let folders = [
        "Packages/AuraKit/Sources", "AuraTrack7", "AuraTrack7Watch", "AuraTrack7Widgets",
    ]

    private static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Every string literal outside comments, with its file and line.
    private static func literals() throws -> [(place: String, text: String)] {
        let literal = try Regex(#""(?:[^"\\]|\\.)*""#)
        var found: [(String, String)] = []
        for folder in folders {
            let base = root.appending(path: folder)
            guard
                let files = FileManager.default.enumerator(
                    at: base, includingPropertiesForKeys: nil)
            else { continue }
            for case let file as URL in files where file.pathExtension == "swift" {
                let lines = try String(contentsOf: file, encoding: .utf8)
                    .split(separator: "\n", omittingEmptySubsequences: false)
                for (index, line) in lines.enumerated() {
                    if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                    for match in line.matches(of: literal) {
                        let text = String(line[match.range].dropFirst().dropLast())
                        // Identifiers and setting keys are not on screen.
                        if text.hasPrefix("aura.")
                            || text.wholeMatch(of: /[a-z]+[A-Za-z0-9]*/) != nil
                        {
                            continue
                        }
                        // Code between two literals inside an interpolation, such as
                        // `"\(a ? "x" : "y")"`, is matched as a literal too: it starts with
                        // the end of an expression.
                        if let first = text.first,
                            ")],:?".contains(first)
                                || text.hasPrefix(" :") || text.hasPrefix(" ?")
                        {
                            continue
                        }
                        found.append(("\(file.lastPathComponent):\(index + 1)", text))
                    }
                }
            }
        }
        return found
    }

    @Test func theSourcesAreFound() throws {
        // Guards against a test that passes because it read nothing.
        #expect(try Self.literals().count > 300)
    }

    @Test func noRetiredTermIsOnScreen() throws {
        let strings = try Self.literals()
        for term in Self.retired {
            let pattern = try Regex(term.pattern)
            for (place, text) in strings {
                var checked = text
                for name in Self.allowed {
                    checked = checked.replacingOccurrences(of: name, with: "")
                }
                #expect(
                    checked.firstMatch(of: pattern) == nil,
                    "\(place): \"\(text)\" uses a retired term; the glossary says \(term.use).")
            }
        }
    }
}
