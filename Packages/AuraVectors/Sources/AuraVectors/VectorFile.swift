// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Any JSON value. The shape of a case's `input` and `expected` depends on the area; the spec
/// file for the area says what it is (docs/spec/README.md).
public enum JSONValue: Sendable, Equatable, Codable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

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
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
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
}

/// One test case: an input and the expected result, tied to a spec section.
public struct VectorCase: Sendable, Equatable, Codable {
    public let id: String
    public let rule: String
    public let title: String
    public let why: String
    /// `standard`, `crosscheck`, `hand` or `example`.
    public let source: String
    /// `example`, `proposed` or `approved`.
    public let status: String
    /// `YYYY-MM-DD`; required when `status` is `approved`.
    public let approvedOn: String?
    /// For `standard`: the document and test name.
    public let reference: String?
    /// For `crosscheck`: the command or tool that made the value.
    public let tool: String?
    public let input: JSONValue
    public let expected: JSONValue
}

/// One entry of a file's change history (an approved case that was changed).
public struct VectorHistoryEntry: Sendable, Equatable, Codable {
    public let date: String
    public let caseID: String
    public let change: String
}

/// One vector file, as in docs/spec/README.md.
public struct VectorFile: Sendable, Equatable, Codable {
    public let area: String
    public let specVersion: Int
    public let dataVersion: Int
    public let cases: [VectorCase]
    public let history: [VectorHistoryEntry]?
}

// Reading helpers for tests: a missing key or a wrong type gives `nil`, never a guess.
extension JSONValue {
    public subscript(key: String) -> JSONValue? {
        if case .object(let object) = self { return object[key] }
        return nil
    }

    public var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    public var intValue: Int? {
        switch self {
        case .int(let value): value
        case .double(let value): Int(exactly: value)
        default: nil
        }
    }

    public var doubleValue: Double? {
        switch self {
        case .int(let value): Double(value)
        case .double(let value): value
        default: nil
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }
}
