// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

public enum TripError: Error, Sendable, Equatable {
    case notAllowed(TripRules.Problem)
}

extension RecordStore {
    /// The person's trips that this version can read, in no particular order (the screens sort
    /// them with `TripRules.lists`).
    public func trips(patientId: String) -> [Trip] {
        records(ofType: Trip.type)
            .compactMap { Trip(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { $0.patientId == patientId }
    }

    /// The person's trip records this version cannot read at all (kept and counted, D-18).
    public func unreadableTrips(patientId: String) -> Int {
        records(ofType: Trip.type).filter { record in
            let fields = record.fields.mapValues(\.value)
            guard fields["patientId"]?.stringValue == patientId else { return false }
            guard let trip = Trip(id: record.id, fields: fields) else { return true }
            return !TripRules.readable(trip)
        }.count
    }

    /// A new trip; refused (nothing written) when its values are not allowed (rules.md#trips 1).
    @discardableResult
    public func addTrip(
        patientId: String, country: String, firstDay: String, lastDay: String, language: String,
        nowMs: Int64
    ) throws -> Trip {
        let code = country.uppercased()
        if let problem = TripRules.problem(country: code, firstDay: firstDay, lastDay: lastDay) {
            throw TripError.notAllowed(problem)
        }
        let trip = Trip(
            id: UUID().uuidString.lowercased(), patientId: patientId, country: code,
            firstDay: firstDay, lastDay: lastDay, language: language, createdAtMs: nowMs)
        try create(type: Trip.type, id: trip.id, values: trip.fields)
        return trip
    }

    /// Changes a trip's country, days or language. A changed country or language drops the kept
    /// translation, which was made for the old one.
    public func changeTrip(
        _ trip: Trip, country: String, firstDay: String, lastDay: String,
        language: String
    ) throws {
        let code = country.uppercased()
        if let problem = TripRules.problem(country: code, firstDay: firstDay, lastDay: lastDay) {
            throw TripError.notAllowed(problem)
        }
        var changes: [String: AuraJSON] = [
            "country": .string(code), "firstDay": .string(firstDay), "lastDay": .string(lastDay),
            "language": .string(language),
        ]
        if code != trip.country || language != trip.language { changes["translation"] = .null }
        try update(type: Trip.type, id: trip.id, changes: changes)
    }

    /// Keeps the travel card's translation with the trip.
    public func setTripTranslation(_ id: String, _ translation: TripTranslation?) throws {
        try update(type: Trip.type, id: id, changes: ["translation": translation?.json ?? .null])
    }
}
