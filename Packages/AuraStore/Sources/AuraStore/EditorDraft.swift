// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The seizure editor's unsaved changes, kept on this device only (N19b, your decision
/// 2027-01-01): if iOS ends the app before Save, they are offered again when the editor opens.
/// Never synced, backed up or in a report; the saved seizure does not change until Save.
public struct EditorDraft: Sendable, Equatable, Codable {
    public var seizureId: String
    /// When the changes were last kept.
    public var savedAtMs: Int64
    /// The changed fields, as Save would write them.
    public var patch: [String: AuraJSON]
    /// Those fields as they were saved when editing began: if the seizure has changed since
    /// (another device), the editor says so before anything is saved.
    public var base: [String: AuraJSON]

    public init(
        seizureId: String, savedAtMs: Int64, patch: [String: AuraJSON], base: [String: AuraJSON]
    ) {
        self.seizureId = seizureId
        self.savedAtMs = savedAtMs
        self.patch = patch
        self.base = base
    }
}
