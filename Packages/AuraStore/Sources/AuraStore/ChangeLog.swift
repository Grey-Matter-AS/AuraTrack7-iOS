// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// One line of the append-only audit trail (docs/spec/data-model.md). It names what changed, never
/// the values.
public struct ChangeLogEntry: Sendable, Hashable, Codable {
    public enum Kind: String, Sendable, Codable {
        case create, update, delete, `import`
        /// This device let go of its copy; the record lives on its person's own devices (D-32).
        case removedHere
    }

    public var id: String
    public var stamp: Stamp
    /// Epoch milliseconds of the device clock when it happened.
    public var at: Int64
    public var recordType: String
    public var recordId: String
    public var kind: Kind
    public var fields: [String]

    public init(
        id: String, stamp: Stamp, at: Int64, recordType: String, recordId: String, kind: Kind,
        fields: [String]
    ) {
        self.id = id
        self.stamp = stamp
        self.at = at
        self.recordType = recordType
        self.recordId = recordId
        self.kind = kind
        self.fields = fields
    }

    /// As a JSON value for the append-only union.
    var json: AuraJSON? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return try? JSONDecoder().decode(AuraJSON.self, from: data)
    }
}
