// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// A planned stay abroad (N12.15, docs/spec/rules.md#trips): the country, the first and last day,
/// the language of the travel card, and the card's translation when it was prepared.
public struct Trip: Sendable, Equatable, Identifiable {
    public static let type = "trip"

    public var id: String
    public var patientId: String
    /// ISO 3166-1 alpha-2, upper case.
    public var country: String
    /// `YYYY-MM-DD`, the iPhone's calendar.
    public var firstDay: String
    public var lastDay: String
    /// A language code such as `es`; empty means the country's main language.
    public var language: String
    /// The prepared travel card; nil until it was made.
    public var translation: TripTranslation?
    public var createdAtMs: Int64

    public init(
        id: String, patientId: String, country: String, firstDay: String, lastDay: String,
        language: String = "", translation: TripTranslation? = nil, createdAtMs: Int64
    ) {
        self.id = id
        self.patientId = patientId
        self.country = country
        self.firstDay = firstDay
        self.lastDay = lastDay
        self.language = language
        self.translation = translation
        self.createdAtMs = createdAtMs
    }

    /// Reads a stored trip; nil when a required field is missing (the record is then kept as it
    /// is and counted, never dropped: D-18).
    public init?(id: String, fields: [String: AuraJSON]) {
        guard let country = fields["country"]?.stringValue,
            let first = fields["firstDay"]?.stringValue,
            let last = fields["lastDay"]?.stringValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", country: country,
            firstDay: first, lastDay: last, language: fields["language"]?.stringValue ?? "",
            translation: TripTranslation(json: fields["translation"]),
            createdAtMs: Int64(fields["createdAt"]?.intValue ?? 0))
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "country": .string(country),
            "firstDay": .string(firstDay), "lastDay": .string(lastDay),
            "language": .string(language), "translation": translation?.json ?? .null,
            "createdAt": .int(Int(createdAtMs)),
        ]
    }
}

/// The travel card as it was translated on the device before leaving: kept so it opens without a
/// signal. Each part keeps the original it was made from, so a plan changed later is noticed.
public struct TripTranslation: Sendable, Equatable {
    public struct Part: Sendable, Equatable {
        public var id: String
        public var title: String
        public var text: String
        public var translatedTitle: String
        public var translatedText: String

        public init(
            id: String, title: String, text: String, translatedTitle: String,
            translatedText: String
        ) {
            self.id = id
            self.title = title
            self.text = text
            self.translatedTitle = translatedTitle
            self.translatedText = translatedText
        }
    }

    public var language: String
    public var madeAtMs: Int64
    /// "Machine translation" in the trip's language.
    public var heading: String
    public var parts: [Part]

    public init(language: String, madeAtMs: Int64, heading: String, parts: [Part]) {
        self.language = language
        self.madeAtMs = madeAtMs
        self.heading = heading
        self.parts = parts
    }

    public init?(json: AuraJSON?) {
        guard let fields = json?.objectValue, let language = fields["language"]?.stringValue,
            let items = fields["parts"]?.arrayValue
        else { return nil }
        var parts: [Part] = []
        for item in items {
            guard let part = item.objectValue, let id = part["id"]?.stringValue,
                let title = part["title"]?.stringValue, let text = part["text"]?.stringValue,
                let translatedTitle = part["translatedTitle"]?.stringValue,
                let translatedText = part["translatedText"]?.stringValue
            else { return nil }
            parts.append(
                Part(
                    id: id, title: title, text: text, translatedTitle: translatedTitle,
                    translatedText: translatedText))
        }
        self.init(
            language: language, madeAtMs: Int64(fields["madeAt"]?.intValue ?? 0),
            heading: fields["heading"]?.stringValue ?? "", parts: parts)
    }

    public var json: AuraJSON {
        .object([
            "language": .string(language), "madeAt": .int(Int(madeAtMs)),
            "heading": .string(heading),
            "parts": .array(
                parts.map {
                    .object([
                        "id": .string($0.id), "title": .string($0.title),
                        "text": .string($0.text), "translatedTitle": .string($0.translatedTitle),
                        "translatedText": .string($0.translatedText),
                    ])
                }),
        ])
    }
}
