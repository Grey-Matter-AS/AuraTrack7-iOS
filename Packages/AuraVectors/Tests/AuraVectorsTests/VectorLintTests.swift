// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

@testable import AuraVectors

/// The vector lint (docs/spec/README.md): the shipped files must be well formed, and the lint
/// itself must catch deliberately broken files (a lint that never fails proves nothing).
@Suite struct VectorLintTests {
    @Test func shippedVectorFilesAreWellFormed() throws {
        let entries = try VectorLibrary.loadAll()
        #expect(!entries.isEmpty)
        #expect(VectorLint.problems(in: entries).isEmpty)
    }

    @Test func aFileThatCannotBeDecodedIsReportedNotSkipped() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-vectors-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("{ not json".utf8).write(to: folder.appendingPathComponent("broken.json"))
        #expect(throws: VectorLibraryError.self) { try VectorLibrary.load(from: folder) }
    }

    /// A case with every field right, then one thing changed per test.
    private static func caseJSON(
        id: String = "area-001", rule: String = "rules.md#x", source: String = "hand",
        status: String = "proposed", extra: String = ""
    ) -> String {
        """
        { "id": "\(id)", "rule": "\(rule)", "title": "t", "why": "w", "source": "\(source)",
          "status": "\(status)", "input": {}, "expected": {} \(extra) }
        """
    }

    private static func fileJSON(
        area: String = "area", dataVersion: Int = 2, cases: [String]
    ) -> String {
        """
        { "area": "\(area)", "specVersion": 1, "dataVersion": \(dataVersion),
          "cases": [\(cases.joined(separator: ","))] }
        """
    }

    private static func entry(_ json: String, fileName: String = "area") throws -> VectorFileEntry {
        VectorFileEntry(
            fileName: fileName,
            file: try JSONDecoder().decode(VectorFile.self, from: Data(json.utf8)))
    }

    @Test func aCorrectFilePasses() throws {
        let file = try Self.entry(Self.fileJSON(cases: [Self.caseJSON()]))
        #expect(VectorLint.problems(in: [file]).isEmpty)
    }

    @Test(
        "The lint catches a broken file",
        arguments: [
            ("area differs from the file name", "other", "must equal the file name"),
            ("wrong data version", "area", "dataVersion 3"),
            ("duplicate id", "area", "duplicate id"),
            ("id without the area prefix", "area", "id must be 'area-'"),
            ("empty rule", "area", "rule is empty"),
            ("unknown status", "area", "unknown status"),
            ("unknown source", "area", "unknown source"),
            ("approved without a date", "area", "approved without approvedOn"),
            ("approved with a bad date", "area", "is not YYYY-MM-DD"),
            ("example source with another status", "area", "both be 'example'"),
            ("standard without a reference", "area", "needs a reference"),
            ("crosscheck without a tool", "area", "needs a tool"),
        ])
    func lintCatchesBrokenFiles(name: String, fileName: String, expected: String) throws {
        let json: String
        switch name {
        case "area differs from the file name":
            json = Self.fileJSON(cases: [Self.caseJSON()])
        case "wrong data version":
            json = Self.fileJSON(dataVersion: 3, cases: [Self.caseJSON()])
        case "duplicate id":
            json = Self.fileJSON(cases: [Self.caseJSON(), Self.caseJSON()])
        case "id without the area prefix":
            json = Self.fileJSON(cases: [Self.caseJSON(id: "other-001")])
        case "empty rule":
            json = Self.fileJSON(cases: [Self.caseJSON(rule: " ")])
        case "unknown status":
            json = Self.fileJSON(cases: [Self.caseJSON(status: "done")])
        case "unknown source":
            json = Self.fileJSON(cases: [Self.caseJSON(source: "guess")])
        case "approved without a date":
            json = Self.fileJSON(cases: [Self.caseJSON(status: "approved")])
        case "approved with a bad date":
            let badDate = ", \"approvedOn\": \"26/12/2026\""
            json = Self.fileJSON(cases: [Self.caseJSON(status: "approved", extra: badDate)])
        case "example source with another status":
            json = Self.fileJSON(cases: [Self.caseJSON(source: "example")])
        case "standard without a reference":
            json = Self.fileJSON(cases: [Self.caseJSON(source: "standard")])
        default:
            json = Self.fileJSON(cases: [Self.caseJSON(source: "crosscheck")])
        }
        let problems = VectorLint.problems(in: [try Self.entry(json, fileName: fileName)])
        #expect(
            problems.contains { $0.contains(expected) },
            "expected a problem containing '\(expected)', got \(problems)")
    }
}
