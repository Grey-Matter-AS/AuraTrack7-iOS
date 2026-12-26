// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// A vector file together with the name of the file it was read from (without `.json`).
public struct VectorFileEntry: Sendable, Equatable {
    public let fileName: String
    public let file: VectorFile

    public init(fileName: String, file: VectorFile) {
        self.fileName = fileName
        self.file = file
    }
}

public enum VectorLibraryError: Error, Equatable {
    /// The `Vectors` resource folder is missing from the package bundle.
    case folderMissing
    /// A file could not be read or decoded. A broken vector is never skipped.
    case unreadable(fileName: String, reason: String)
}

/// Loads the vector files that ship in this package's bundle.
public enum VectorLibrary {
    /// Every vector file, sorted by file name. Throws if any file cannot be decoded.
    public static func loadAll() throws -> [VectorFileEntry] {
        guard let folder = Bundle.module.url(forResource: "Vectors", withExtension: nil) else {
            throw VectorLibraryError.folderMissing
        }
        return try load(from: folder)
    }

    /// The vector file for one area (the file name without `.json`), or `nil` if there is none.
    public static func load(area: String) throws -> VectorFile? {
        try loadAll().first { $0.fileName == area }?.file
    }

    /// Reads every `.json` file in a folder. Used by `loadAll()` and by tests.
    static func load(from folder: URL) throws -> [VectorFileEntry] {
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
        return try names.map { name in
            let fileName = String(name.dropLast(".json".count))
            do {
                let data = try Data(contentsOf: folder.appendingPathComponent(name))
                let file = try JSONDecoder().decode(VectorFile.self, from: data)
                return VectorFileEntry(fileName: fileName, file: file)
            } catch {
                throw VectorLibraryError.unreadable(
                    fileName: fileName, reason: String(describing: error))
            }
        }
    }
}
