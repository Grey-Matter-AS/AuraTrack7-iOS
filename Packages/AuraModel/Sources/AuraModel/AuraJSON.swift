// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Any JSON value: what a record field holds, so a value or field this version does not know is
/// kept as it is (D-18).
public enum AuraJSON: Sendable, Hashable, Codable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([AuraJSON])
    case object([String: AuraJSON])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([AuraJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: AuraJSON].self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        switch self {
        case .int(let value): value
        case .double(let value): Int(exactly: value)
        default: nil
        }
    }

    public var objectValue: [String: AuraJSON]? {
        if case .object(let value) = self { return value }
        return nil
    }

    /// The same value as text with keys sorted at every level and no extra spaces, so equal values
    /// always give equal text (docs/spec/merge.md#stable-text). Whole numbers print as integers.
    public var stableText: String {
        switch self {
        case .null: return "null"
        case .bool(let value): return value ? "true" : "false"
        case .int(let value): return String(value)
        case .double(let value):
            if value.rounded() == value, abs(value) < 1e15 { return String(Int(value)) }
            return String(value)
        case .string(let value): return Self.quote(value)
        case .array(let items): return "[" + items.map(\.stableText).joined(separator: ",") + "]"
        case .object(let fields):
            let keys = fields.keys.sorted {
                Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8))
            }
            return "{"
                + keys.map { Self.quote($0) + ":" + (fields[$0]?.stableText ?? "null") }
                .joined(separator: ",") + "}"
        }
    }

    private static func quote(_ text: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let data = try? encoder.encode(text), let quoted = String(data: data, encoding: .utf8)
        else { return "\"\"" }
        return quoted
    }
}

extension String {
    /// Byte order of the UTF-8 text: the same order on every device.
    public func bytewiseLess(than other: String) -> Bool {
        Array(utf8).lexicographicallyPrecedes(Array(other.utf8))
    }
}
