// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

public enum DoctorQuestionError: Error, Sendable, Equatable {
    case empty
}

extension RecordStore {
    /// The person's questions for the doctor: open ones first, each group oldest first.
    public func doctorQuestions(patientId: String) -> [DoctorQuestion] {
        records(ofType: DoctorQuestion.type)
            .compactMap { DoctorQuestion(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { $0.patientId == patientId }
            .sorted {
                if $0.isOpen != $1.isOpen { return $0.isOpen }
                return ($0.createdAtMs, $0.id) < ($1.createdAtMs, $1.id)
            }
    }

    /// A new question; empty text is refused, long text is cut to 500 characters.
    @discardableResult
    public func addDoctorQuestion(_ text: String, patientId: String, nowMs: Int64) throws
        -> DoctorQuestion
    {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DoctorQuestionError.empty }
        let question = DoctorQuestion(
            id: UUID().uuidString.lowercased(), patientId: patientId,
            text: String(trimmed.prefix(DoctorQuestion.maxText)), createdAtMs: nowMs)
        try create(type: DoctorQuestion.type, id: question.id, values: question.fields)
        return question
    }

    /// Ticks a question off after the visit, or opens it again (`answered` false).
    public func setDoctorQuestion(_ id: String, answered: Bool, nowMs: Int64) throws {
        try update(
            type: DoctorQuestion.type, id: id,
            changes: ["answeredAt": answered ? .int(Int(nowMs)) : .null])
    }
}
