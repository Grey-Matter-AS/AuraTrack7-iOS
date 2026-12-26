// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Calendar days are the local day in the zone in force, never the UTC day
/// (docs/spec/rules.md#local-calendar-dates). Never add 24 hours to get the next day.
public enum LocalDates {
    private static func calendar(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    private static func date(_ ms: Int64) -> Date {
        Date(timeIntervalSince1970: Double(ms) / 1000)
    }

    private static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    /// `YYYY-MM-DD` of the local day.
    public static func dateKey(ms: Int64, zone: TimeZone) -> String {
        let c = calendar(zone).dateComponents([.year, .month, .day], from: date(ms))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The first 7 characters of the date key.
    public static func monthKey(ms: Int64, zone: TimeZone) -> String {
        String(dateKey(ms: ms, zone: zone).prefix(7))
    }

    /// Reads `YYYY-MM-DD` as local midnight. Anything else (one-digit parts, a time, a day that
    /// does not exist) is invalid: `nil`.
    public static func parseDate(_ text: String, zone: TimeZone) -> Int64? {
        guard let components = dayComponents(text) else { return nil }
        let calendar = calendar(zone)
        guard let result = calendar.date(from: components),
            calendar.dateComponents([.year, .month, .day], from: result) == components
        else { return nil }
        return milliseconds(result)
    }

    /// Local midnight at the start of the day, and the start of the next calendar day.
    public static func dayBounds(
        _ day: String, zone: TimeZone
    ) -> (startMs: Int64, nextDayStartMs: Int64, hours: Int)? {
        guard let start = parseDate(day, zone: zone),
            let next = calendar(zone).date(byAdding: .day, value: 1, to: date(start))
        else { return nil }
        let nextMs = milliseconds(next)
        return (start, nextMs, Int(((nextMs - start) + 1_800_000) / 3_600_000))
    }

    /// The date key of the day after `day` and of `days` days later or earlier.
    public static func addingDays(_ days: Int, to day: String, zone: TimeZone) -> String? {
        guard let start = parseDate(day, zone: zone),
            let moved = calendar(zone).date(byAdding: .day, value: days, to: date(start))
        else { return nil }
        return dateKey(ms: milliseconds(moved), zone: zone)
    }

    /// The instant of local `HH:mm` on a `YYYY-MM-DD` day.
    public static func instant(day: String, time: String, zone: TimeZone) -> Int64? {
        guard var components = dayComponents(day) else { return nil }
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else {
            return nil
        }
        components.hour = hour
        components.minute = minute
        return calendar(zone).date(from: components).map(milliseconds)
    }

    /// 0 = Sunday to 6 = Saturday.
    public static func weekday(of day: String, zone: TimeZone) -> Int? {
        guard let start = parseDate(day, zone: zone) else { return nil }
        return calendar(zone).component(.weekday, from: date(start)) - 1
    }

    private static func dayComponents(_ text: String) -> DateComponents? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
            text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "-") }),
            let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        return DateComponents(year: year, month: month, day: day)
    }
}
