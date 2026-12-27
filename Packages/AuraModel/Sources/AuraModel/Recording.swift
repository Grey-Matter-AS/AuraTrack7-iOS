// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// Who recorded: the person (`self`) or a carer.
public enum RecordedBy: String, Sendable, Equatable {
    case person = "self"
    case carer
}

/// One thing that happened during a recording (docs/spec/recording.md#events).
public struct RecordingEvent: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case start(seizureId: String, patientId: String, recordedBy: RecordedBy, timeZone: String)
        case endAura(late: Bool)
        case endSeizure(late: Bool)
        case backToNormal(late: Bool)
        case autoStop
        case finish
        case cancel
        case quickNote(label: String)
        case symptom(code: String, phase: String)
    }

    public var id: String
    public var atMs: Int64
    public var kind: Kind

    public init(id: String, atMs: Int64, kind: Kind) {
        self.id = id
        self.atMs = atMs
        self.kind = kind
    }
}

public enum RecordingStatus: String, Sendable, Equatable {
    case running, finished, cancelled
}

/// A symptom tapped during a recording.
public struct RecordedSymptom: Sendable, Equatable {
    public var code: String
    public var phase: String
    public var atMs: Int64
    /// The id of the event that added it; it becomes the symptom's id in the record.
    public var id: String

    public init(code: String, phase: String, atMs: Int64, id: String = "") {
        self.code = code
        self.phase = phase
        self.atMs = atMs
        self.id = id
    }
}

/// A quick note typed during a recording.
public struct RecordedQuickNote: Sendable, Equatable {
    public var label: String
    public var atMs: Int64
    /// The id of the event that added it.
    public var id: String

    public init(label: String, atMs: Int64, id: String = "") {
        self.label = label
        self.atMs = atMs
        self.id = id
    }
}

/// The result of replaying a recording's events (docs/spec/recording.md#session).
public struct RecordingSession: Sendable, Equatable {
    public var seizureId: String
    public var patientId: String
    public var recordedBy: RecordedBy
    public var timeZone: String
    public var startMs: Int64
    public var auraEndMs: Int64?
    public var seizureEndMs: Int64?
    public var recoveryEndMs: Int64?
    /// True when the mark was typed in afterwards, not timed live.
    public var auraEndLate = false
    public var seizureEndLate = false
    public var recoveryEndLate = false
    public var symptoms: [RecordedSymptom] = []
    public var quickNotes: [RecordedQuickNote] = []
    public var status: RecordingStatus = .running
    public var autoStopped = false
    public var endedAtMs: Int64?
    /// Ids of the events already applied.
    public var appliedIds: Set<String> = []

    public init(
        seizureId: String, patientId: String, recordedBy: RecordedBy, timeZone: String,
        startMs: Int64
    ) {
        self.seizureId = seizureId
        self.patientId = patientId
        self.recordedBy = recordedBy
        self.timeZone = timeZone
        self.startMs = startMs
    }
}
