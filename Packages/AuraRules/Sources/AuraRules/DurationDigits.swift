// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// A duration typed as one HH:MM:SS box filled from the right (docs/AuraTrack7/ios-requirements.md
/// IOS-C-08): typing 1, 3, 0 shows 00:01:30. Digits only; at most six.
public enum DurationDigits {
    public static let maxDigits = 6

    /// Only the digits of what was typed, the last six.
    public static func clean(_ text: String) -> String {
        String(text.filter { $0.isASCII && $0.isNumber }.suffix(maxDigits))
    }

    /// The seconds the digits stand for. `90` typed is 00:00:90, which is one minute and 30 seconds:
    /// nothing is refused or guessed, the box is read as the time it shows after carrying.
    public static func seconds(_ digits: String) -> Int {
        let padded = String(repeating: "0", count: maxDigits - clean(digits).count) + clean(digits)
        let parts = stride(from: 0, to: 6, by: 2).map { start -> Int in
            let from = padded.index(padded.startIndex, offsetBy: start)
            return Int(padded[from..<padded.index(from, offsetBy: 2)]) ?? 0
        }
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    }

    /// `HH:MM:SS` for a number of seconds (hours are not limited to 99 on display).
    public static func text(seconds: Int) -> String {
        let s = max(0, seconds)
        let hours = s / 3600
        return "\(pad(hours)):\(pad(s % 3600 / 60)):\(pad(s % 60))"
    }

    /// The digits that show a number of seconds (for filling the box with a stored value).
    public static func digits(seconds: Int) -> String {
        clean(text(seconds: seconds))
    }

    private static func pad(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
}
