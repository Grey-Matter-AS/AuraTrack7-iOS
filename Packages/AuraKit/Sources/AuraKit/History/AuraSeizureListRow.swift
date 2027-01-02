// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// One seizure in a list (F-103, F-401): its name (profile or ILAE 2025 type), when to the
    /// second, how long, and its badges.
    struct AuraSeizureListRow: View {
        let model: AuraAppModel
        let seizure: SeizureRecord
        let flags: DangerFlags?

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.name(of: seizure.id)).font(.headline)
                // The date wraps at large text sizes; the length keeps its place.
                HStack(alignment: .firstTextBaseline) {
                    when
                    Spacer(minLength: 8)
                    length.layoutPriority(1)
                }
                let badges = AuraSeizureBadges.titles(
                    seizure, flags: flags, recordedTwice: model.recordedTwice[seizure.id] != nil)
                if !badges.isEmpty {
                    Text(badges.joined(separator: " · ")).font(.callout)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }

        private var when: some View {
            Text(
                Date(timeIntervalSince1970: Double(seizure.start.atMs) / 1000),
                format: .dateTime.day().month().year().hour().minute().second())
        }

        private var length: some View {
            Text(verbatim: AuraSeizureBadges.lengthText(seizure)).monospacedDigit().bold()
        }
    }

    /// The badges of a seizure, the same on Home, in History and on its detail screen.
    enum AuraSeizureBadges {
        static func titles(
            _ seizure: SeizureRecord, flags: DangerFlags?, recordedTwice: Bool = false
        ) -> [String] {
            var titles: [String] = []
            if recordedTwice { titles.append(String(localized: "Recorded Twice")) }
            if seizure.status == "in_progress" {
                titles.append(String(localized: "Still Recording"))
            }
            if seizure.status == "recorded" {
                titles.append(String(localized: "Needs Details"))
            }
            if seizure.isManualEntry { titles.append(String(localized: "Entered Later")) }
            let marks = [seizure.start, seizure.auraEnd, seizure.seizureEnd, seizure.recoveryEnd]
            if marks.contains(where: { $0?.source == PhaseSource.edited }) {
                titles.append(String(localized: "Edited"))
            }
            if seizure.recordedWhileLocked {
                titles.append(String(localized: "Recorded While Locked"))
            }
            if seizure.isEmergencyStop {
                titles.append(String(localized: "The Timer Stopped Itself"))
            }
            if seizure.cancelled { titles.append(String(localized: "Cancelled")) }
            if let flags {
                if flags.flags.contains(.longDuration) { titles.append(String(localized: "Long")) }
                if flags.flags.contains(.cluster) {
                    titles.append(String(localized: "Cluster of \(flags.clusterCount)"))
                }
            }
            if hasValue(seizure.stored["video"]) { titles.append(String(localized: "Video")) }
            if hasValue(seizure.stored["eegSessionId"]) { titles.append(String(localized: "EEG")) }
            return titles
        }

        private static func hasValue(_ value: AuraJSON?) -> Bool {
            guard let value else { return false }
            return !value.isNull
        }

        /// `00:01:35`; `00:12:00+` when the timer stopped itself; a dash without an end. A record
        /// is always HH:MM:SS; only running timers show m:ss (your rule, 2027-01-02).
        static func lengthText(_ seizure: SeizureRecord) -> String {
            if seizure.isEmergencyStop && seizure.seizureEnd == nil { return "00:12:00+" }
            guard let seconds = SeizureLengths(seizure.phases).seizureLengthSec else { return "–" }
            return DurationDigits.text(seconds: seconds)
        }
    }

    /// A section title in the primary colour (the system's grey fails the contrast check).
    struct AuraSectionHeader: View {
        let title: Text
        init(_ title: LocalizedStringKey) { self.title = Text(title) }
        /// A title that is not translated (a date, a name).
        init(verbatim: String) { self.title = Text(verbatim: verbatim) }

        var body: some View {
            // `Color.primary`: a header's `.primary` would be its own dimmed style.
            title.font(.headline).foregroundStyle(Color.primary).textCase(nil)
                .accessibilityAddTraits(.isHeader)
        }
    }

    extension View {
        /// Asks before deleting the seizure `id` (F-404); a deleted seizure leaves a tombstone.
        func auraDeleteConfirmation(
            model: AuraAppModel, id: Binding<String?>,
            onDeleted: @escaping (String) -> Void = { _ in }
        ) -> some View {
            // An alert, not a confirmation dialog: as a popover the dialog hid its Keep It button
            // (2027-01-02); deleting medical data needs a visible way out.
            alert(
                "Delete This Seizure?",
                isPresented: Binding(
                    get: { id.wrappedValue != nil }, set: { if !$0 { id.wrappedValue = nil } })
            ) {
                Button("Delete Seizure", role: .destructive) {
                    guard let target = id.wrappedValue else { return }
                    id.wrappedValue = nil
                    Task {
                        if await model.deleteSeizure(target) { onDeleted(target) }
                    }
                }
                .accessibilityIdentifier("aura.delete.confirm")
                Button("Keep It", role: .cancel) {}
            } message: {
                Text(
                    "It will be removed from History and the charts. This cannot be undone."
                )
            }
        }
    }
#endif
