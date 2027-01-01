// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import CoreTransferable
    import UniformTypeIdentifiers

    /// A made report (PDF) or CSV export, dragged out to Files, Mail or another app (N19 S5,
    /// X-205). Like Share, it is a deliberate act on a file the person made; the receiver gets a
    /// copy, never the app's own file.
    struct AuraMadeFile: Transferable {
        let url: URL
        let isPDF: Bool

        static var transferRepresentation: some TransferRepresentation {
            FileRepresentation(exportedContentType: .pdf) { file in
                SentTransferredFile(file.url, allowAccessingOriginalFile: false)
            }
            .exportingCondition { $0.isPDF }
            .suggestedFileName { $0.url.lastPathComponent }
            FileRepresentation(exportedContentType: .commaSeparatedText) { file in
                SentTransferredFile(file.url, allowAccessingOriginalFile: false)
            }
            .exportingCondition { !$0.isPDF }
            .suggestedFileName { $0.url.lastPathComponent }
        }
    }
#endif
