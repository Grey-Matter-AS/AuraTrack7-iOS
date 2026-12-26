// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraRules

struct DurationDigitsTests {
    @Test func digitsFillFromTheRight() {
        #expect(DurationDigits.seconds("130") == 90)
        #expect(DurationDigits.seconds("5") == 5)
        #expect(DurationDigits.seconds("10000") == 3600)
        #expect(DurationDigits.seconds("") == 0)
    }

    @Test func overflowingPartsCarry() {
        #expect(DurationDigits.seconds("90") == 90)
        #expect(DurationDigits.seconds("0099") == 99)
    }

    @Test func onlyDigitsCountAndOnlySixAreKept() {
        #expect(DurationDigits.clean("1a:2b") == "12")
        #expect(DurationDigits.clean("1234567") == "234567")
    }

    @Test func textRoundTrips() {
        for seconds in [0, 5, 90, 3600, 3725, 86_399] {
            #expect(DurationDigits.seconds(DurationDigits.digits(seconds: seconds)) == seconds)
        }
        #expect(DurationDigits.text(seconds: 90) == "00:01:30")
    }
}
