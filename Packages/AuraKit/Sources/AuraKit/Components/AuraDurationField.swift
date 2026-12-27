// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// One HH:MM:SS row for every length (F-306). Tapping it opens hour, minute and second wheels
    /// under it, as the Clock app's timer does (the system time picker has no seconds). With
    /// `source`, the line under it says where the time came from (timed, edited, entered later).
    struct AuraDurationField: View {
        let title: LocalizedStringKey
        /// Whole seconds; 0 is no length entered.
        @Binding var seconds: Int
        /// The longest length the wheels give (warning signs may be up to 7 days, 168:00:00).
        var maxSeconds = 99 * 3600 + 59 * 60 + 59
        var source: String?
        var identifier: String?
        /// Open the wheels at once (a sheet that holds only this field).
        var startsOpen = false
        @State private var open: Bool?

        private var isOpen: Bool { open ?? startsOpen }

        var body: some View {
            Button {
                withAnimation { open = !isOpen }
            } label: {
                AuraTimeRowLabel(
                    title: title, value: valueText,
                    caption: source.map { AuraDurationField.sourceTitle($0) })
            }
            .tint(.primary)
            .accessibilityValue(Text(valueText))
            .accessibilityHint(Text(isOpen ? "Closes the time wheels." : "Opens the time wheels."))
            .accessibilityIdentifier(identifier ?? "")
            if isOpen {
                AuraTimeWheels(seconds: $seconds, maxSeconds: maxSeconds, identifier: identifier)
            }
        }

        /// 00:00:00 is no length entered.
        private var valueText: String { DurationDigits.text(seconds: seconds) }

        static func sourceTitle(_ source: String) -> LocalizedStringKey {
            switch source {
            case PhaseSource.timed: "Timed"
            case PhaseSource.edited: "Edited"
            case PhaseSource.enteredLater: "Entered Later"
            default: "\(source)"
            }
        }
    }

    /// When a seizure started: a Date row (calendar) and a Time row (HH:MM:SS wheels), each
    /// opening under its row. The time of day and the day are kept apart, so changing one never
    /// moves the other.
    struct AuraStartFields: View {
        @Binding var start: Date
        var source: String?
        var identifier = "aura.start"
        @State private var openDate = false
        @State private var openTime = false

        var body: some View {
            Button {
                withAnimation {
                    openDate.toggle()
                    openTime = false
                }
            } label: {
                AuraTimeRowLabel(
                    title: "Date", value: start.formatted(date: .abbreviated, time: .omitted))
            }
            .tint(.primary)
            .accessibilityValue(Text(start.formatted(date: .complete, time: .omitted)))
            .accessibilityIdentifier("\(identifier).date")
            if openDate {
                DatePicker(
                    "Date",
                    selection: Binding(
                        get: { start },
                        set: { start = Self.day($0, secondOfDay: Self.secondOfDay(start)) }),
                    in: ...Date.now, displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
            }
            Button {
                withAnimation {
                    openTime.toggle()
                    openDate = false
                }
            } label: {
                AuraTimeRowLabel(
                    title: "Time", value: DurationDigits.text(seconds: Self.secondOfDay(start)),
                    caption: source.map { AuraDurationField.sourceTitle($0) })
            }
            .tint(.primary)
            .accessibilityValue(Text(DurationDigits.text(seconds: Self.secondOfDay(start))))
            .accessibilityIdentifier("\(identifier).time")
            if openTime {
                AuraTimeWheels(
                    seconds: Binding(
                        get: { Self.secondOfDay(start) },
                        set: { start = Self.day(start, secondOfDay: $0) }),
                    maxSeconds: 86_399, identifier: "\(identifier).time")
            }
        }

        /// Seconds since the start of the day (local time), 0 to 86 399.
        static func secondOfDay(_ date: Date) -> Int {
            let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
            return (parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0)
        }

        /// The day of `date` at the given time of day, to the whole second.
        static func day(_ date: Date, secondOfDay: Int) -> Date {
            let calendar = Calendar.current
            var parts = calendar.dateComponents([.year, .month, .day], from: date)
            parts.hour = secondOfDay / 3600
            parts.minute = secondOfDay % 3600 / 60
            parts.second = secondOfDay % 60
            return calendar.date(from: parts) ?? date
        }
    }

    /// Hour, minute and second wheels (system wheel pickers) for a number of seconds.
    struct AuraTimeWheels: View {
        @Binding var seconds: Int
        /// The wheels stop here: at the last hour, minutes and seconds go no further than this.
        let maxSeconds: Int
        var identifier: String?

        var body: some View {
            // A stored value beyond the limit still shows as it is; the wheels never make one.
            let limit = max(maxSeconds, seconds)
            let hours = seconds / 3600
            let lastHour = hours == limit / 3600
            let minutes = seconds % 3600 / 60
            HStack(spacing: 0) {
                wheel("Hours", range: 0...limit / 3600, value: hours, id: "hours") {
                    set($0 * 3600 + seconds % 3600)
                }
                wheel(
                    "Minutes", range: 0...(lastHour ? limit % 3600 / 60 : 59), value: minutes,
                    id: "minutes"
                ) {
                    set(hours * 3600 + $0 * 60 + seconds % 60)
                }
                wheel(
                    "Seconds",
                    range: 0...(lastHour && minutes == limit % 3600 / 60 ? limit % 60 : 59),
                    value: seconds % 60, id: "seconds"
                ) {
                    set(seconds / 60 * 60 + $0)
                }
            }
        }

        private func set(_ value: Int) { seconds = min(value, max(maxSeconds, seconds)) }

        private func wheel(
            _ title: LocalizedStringKey, range: ClosedRange<Int>, value: Int, id: String,
            set: @escaping @MainActor (Int) -> Void
        ) -> some View {
            Picker(
                title,
                selection: Binding(
                    get: { value }, set: { new in MainActor.assumeIsolated { set(new) } })
            ) {
                ForEach(range, id: \.self) { Text(verbatim: String(format: "%02d", $0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .monospacedDigit()
            .frame(maxWidth: .infinity)
            // Side by side wheels must not take each other's touches.
            .clipped()
            .contentShape(Rectangle())
            .accessibilityIdentifier("\(identifier ?? "aura.time").\(id)")
        }
    }

    /// A time row's label: the name and its value side by side, or under each other at large
    /// text sizes, with an optional caption (where the time came from).
    struct AuraTimeRowLabel: View {
        let title: LocalizedStringKey
        let value: String
        var caption: LocalizedStringKey?

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(title).fixedSize()
                        Spacer(minLength: 8)
                        Text(verbatim: value).monospacedDigit().fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: value).monospacedDigit()
                    }
                }
                if let caption { Text(caption).font(.footnote) }
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: AuraMetrics.minimumTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
    }

    /// A row that only shows a value (no control): name and value, read as one.
    struct AuraValueRow: View {
        let title: LocalizedStringKey
        let value: String
        var identifier: String?

        var body: some View {
            AuraTimeRowLabel(title: title, value: value)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(identifier ?? "")
        }
    }

#endif
