// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// The ILAE 2025 classification, worked out from the stored answers (docs/spec/rules.md).
/// Only the answers are stored; the type and every other word come from here.
public enum Ilae {
    public enum Consciousness: String, Sendable, Equatable {
        case impaired, preserved
    }

    /// Impaired wins over preserved; preserved needs both answers `yes`; otherwise unknown.
    public static func consciousness(_ a: IlaeAnswers) -> Consciousness? {
        if a.recall == "no" || a.responsive == "no" { return .impaired }
        if a.recall == "yes" && a.responsive == "yes" { return .preserved }
        return nil
    }

    /// The type code, or `nil` when not classified.
    public static func type(_ a: IlaeAnswers) -> String? {
        guard let seizureClass = a.seizureClass else { return nil }
        if seizureClass == "generalized" {
            return a.generalized.map { "g.\($0)" } ?? "generalized"
        }
        if a.bilateralTonicClonic == "yes" {
            if seizureClass == "focal" { return "focal_to_bilateral_tonic_clonic" }
            if seizureClass == "unknown" { return "unknown_bilateral_tonic_clonic" }
        }
        if let consciousness = consciousness(a) {
            return "\(seizureClass)_\(consciousness.rawValue)_consciousness"
        }
        return seizureClass
    }

    /// Observable manifestations: none for generalized or unclassified; `yes` by definition for
    /// impaired consciousness or bilateral tonic-clonic; otherwise the answer given.
    public static func observable(_ a: IlaeAnswers) -> String? {
        guard let seizureClass = a.seizureClass, seizureClass != "generalized" else { return nil }
        if consciousness(a) == .impaired || a.bilateralTonicClonic == "yes" { return "yes" }
        return a.observable
    }

    /// A focal seizure with preserved consciousness and no observable manifestations.
    public static func isAuraLike(_ a: IlaeAnswers) -> Bool {
        a.seizureClass == "focal" && consciousness(a) == .preserved && observable(a) == "no"
    }

    /// Which questions apply; the others are hidden and their answers are not saved.
    public struct Questions: Sendable, Equatable {
        public let recall: Bool
        public let responsive: Bool
        public let bilateralTonicClonic: Bool
        public let observable: Bool
        public let generalized: Bool
    }

    public static func questions(_ a: IlaeAnswers) -> Questions {
        let focalOrUnknown = a.seizureClass == "focal" || a.seizureClass == "unknown"
        return Questions(
            recall: focalOrUnknown, responsive: focalOrUnknown,
            bilateralTonicClonic: focalOrUnknown,
            observable: focalOrUnknown && consciousness(a) != .impaired
                && a.bilateralTonicClonic != "yes",
            generalized: a.seizureClass == "generalized")
    }

    /// What is saved: answers to questions that do not apply are cleared; with no answer left the
    /// whole classification is `nil`.
    public static func forSaving(_ a: IlaeAnswers) -> IlaeAnswers? {
        let q = questions(a)
        var saved = a
        if !q.recall { saved.recall = nil }
        if !q.responsive { saved.responsive = nil }
        if !q.bilateralTonicClonic { saved.bilateralTonicClonic = nil }
        if !q.observable { saved.observable = nil }
        if !q.generalized { saved.generalized = nil }
        return saved.isEmpty ? nil : saved
    }

    /// Switching seizure profile from `from` to `to` (either may be none): every answer `to` sets is
    /// set; an answer `from` set that `to` leaves open is cleared only if nobody changed it since;
    /// answers given by hand are kept.
    public static func switchProfile(
        current: IlaeAnswers, from: IlaeAnswers?, to: IlaeAnswers?
    ) -> IlaeAnswers {
        func pick(_ keyPath: WritableKeyPath<IlaeAnswers, String?>) -> String? {
            if let set = to?[keyPath: keyPath] { return set }
            if let was = from?[keyPath: keyPath], current[keyPath: keyPath] == was { return nil }
            return current[keyPath: keyPath]
        }
        return IlaeAnswers(
            seizureClass: pick(\.seizureClass), recall: pick(\.recall),
            responsive: pick(\.responsive), bilateralTonicClonic: pick(\.bilateralTonicClonic),
            observable: pick(\.observable), generalized: pick(\.generalized))
    }
}
