// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraReports
import AuraRules
import Foundation

/// The words of a report in the language chosen on the export page (D-27). The report's own texts
/// come from `Reports.xcstrings` and the codes' labels from `Labels.xcstrings`, both from the shared
/// i18n package; a text a language lacks is the English one, never an invented translation.
public struct AuraReportText: Sendable {
    /// One of `AuraLabels.languages`.
    public let language: String

    public init(language: String) {
        self.language = AuraLabels.languages.contains(language) ? language : "en"
    }

    /// The app's language when it has report texts, else English.
    public static var appLanguage: String {
        let preferred = Bundle.main.preferredLocalizations.first ?? "en"
        let code = Locale(identifier: preferred).language.languageCode?.identifier ?? "en"
        return AuraLabels.languages.contains(code) ? code : "en"
    }

    /// The report's locale, for dates and numbers.
    public var locale: Locale { Locale(identifier: language) }

    /// The language's own name ("Deutsch"), for the language line and the picker.
    public static func name(of language: String) -> String {
        Locale(identifier: language).localizedString(forLanguageCode: language)?
            .capitalized(with: Locale(identifier: language)) ?? language
    }

    /// A report text with its `{name}` placeholders filled in.
    public func callAsFunction(_ key: String, _ values: [String: String] = [:]) -> String {
        var text = Self.lookup(key, table: "Reports", language: language)
        for (name, value) in values {
            text = text.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return text
    }

    /// A code's words in the report's language. A Care Circle's own code shows its own words; a code
    /// this version does not know shows itself, so nothing is hidden (D-18).
    public func label(_ code: String, custom: [CustomCode] = []) -> String {
        if AuraCode.isCustom(code) {
            return custom.first { $0.code == code }?.label ?? code
        }
        return Self.lookup(code, table: "Labels", language: language)
    }

    /// An ILAE 2025 type's name, or the type's code when this version does not know it.
    public func typeName(_ type: String) -> String {
        label("classify.type.\(type)")
    }

    /// What kind of seizure it was: the profile, else the ILAE 2025 type, else "Type not set".
    public func kind(_ seizure: SeizureRecord) -> String {
        if let profile = seizure.profile { return profile.name }
        if let type = seizure.ilae2025.flatMap(Ilae.type) { return typeName(type) }
        return self("rep.untyped")
    }

    /// A length as m:ss, or h:mm:ss from an hour.
    public func length(_ seconds: Int) -> String {
        seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// A seizure's length, or the timer's words when the timer stopped it.
    public func length(of seizure: SeizureRecord) -> String {
        if let seconds = ReportData.lengthSec(seizure) { return length(seconds) }
        if seizure.isEmergencyStop { return self("rep.badgeAuto") }
        return self("rep.notRecorded")
    }

    /// A local day (`YYYY-MM-DD`) as the language writes it.
    public func day(_ key: String, zone: TimeZone) -> String {
        guard let ms = LocalDates.parseDate(key, zone: zone) else { return key }
        return date(ms, zone: zone).formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: zone))
    }

    /// An instant as date and time in the language.
    public func dateTime(_ ms: Int64, zone: TimeZone) -> String {
        date(ms, zone: zone).formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: zone))
    }

    /// An instant's local clock time.
    public func time(_ ms: Int64, zone: TimeZone) -> String {
        date(ms, zone: zone).formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: zone))
    }

    /// A number with one decimal in the language ("2,5" in German).
    public func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(locale))
    }

    private func date(_ ms: Int64, zone: TimeZone) -> Date {
        Date(timeIntervalSince1970: Double(ms) / 1000)
    }

    // MARK: Lookup

    /// Each language's tables, opened once; English is the fallback.
    private static let bundles: [String: Bundle] = Dictionary(
        uniqueKeysWithValues: AuraLabels.languages.compactMap { language in
            Bundle.module.path(forResource: language, ofType: "lproj")
                .flatMap(Bundle.init(path:)).map { (language, $0) }
        })

    private static func lookup(_ key: String, table: String, language: String) -> String {
        if let bundle = bundles[language] {
            let value = bundle.localizedString(forKey: key, value: nil, table: table)
            if value != key { return value }
        }
        if language != "en", let english = bundles["en"] {
            let value = english.localizedString(forKey: key, value: nil, table: table)
            if value != key { return value }
        }
        return Bundle.module.localizedString(forKey: key, value: key, table: table)
    }
}
