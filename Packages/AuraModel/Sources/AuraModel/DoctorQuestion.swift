// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// A question for the doctor (D-26, N14): kept between visits, printed at the top of the
/// neurologist report while open, ticked off after the visit (`answeredAt`).
public struct DoctorQuestion: Sendable, Equatable, Identifiable {
    public static let type = "doctorQuestion"
    public static let maxText = 500

    public var id: String
    public var patientId: String
    public var text: String
    public var createdAtMs: Int64
    /// When it was ticked off; nil while open.
    public var answeredAtMs: Int64?

    public init(
        id: String, patientId: String, text: String, createdAtMs: Int64, answeredAtMs: Int64? = nil
    ) {
        self.id = id
        self.patientId = patientId
        self.text = text
        self.createdAtMs = createdAtMs
        self.answeredAtMs = answeredAtMs
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let text = fields["text"]?.stringValue, let created = fields["createdAt"]?.intValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", text: text,
            createdAtMs: Int64(created),
            answeredAtMs: fields["answeredAt"]?.intValue.map(Int64.init))
    }

    public var isOpen: Bool { answeredAtMs == nil }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "text": .string(String(text.prefix(Self.maxText))),
            "createdAt": .int(Int(createdAtMs)),
            "answeredAt": answeredAtMs.map { .int(Int($0)) } ?? .null,
        ]
    }
}
