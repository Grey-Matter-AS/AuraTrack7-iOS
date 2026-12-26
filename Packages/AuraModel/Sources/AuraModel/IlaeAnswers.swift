// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// The stored answers of the ILAE 2025 classification (docs/spec/rules.md). Values are kept as the
/// codes they are (`focal`, `yes`, `tonic_clonic`, ...), so a value this version does not know
/// is kept as it is (D-18). `nil` means not answered.
public struct IlaeAnswers: Sendable, Equatable {
    public var seizureClass: String?
    public var recall: String?
    public var responsive: String?
    public var bilateralTonicClonic: String?
    public var observable: String?
    public var generalized: String?

    public init(
        seizureClass: String? = nil, recall: String? = nil, responsive: String? = nil,
        bilateralTonicClonic: String? = nil, observable: String? = nil, generalized: String? = nil
    ) {
        self.seizureClass = seizureClass
        self.recall = recall
        self.responsive = responsive
        self.bilateralTonicClonic = bilateralTonicClonic
        self.observable = observable
        self.generalized = generalized
    }

    /// True when no question has an answer.
    public var isEmpty: Bool { self == IlaeAnswers() }
}
