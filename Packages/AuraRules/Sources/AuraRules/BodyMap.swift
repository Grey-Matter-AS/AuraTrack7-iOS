// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// The 3D body map's rules (N8c.3–N8c.6): what a tap on the model means, the spread path, the
/// usual pattern and what History and the report count. The app only draws; these decide.
public enum BodyMap {
    // MARK: Taps (N8c.3)

    /// The place a tap on one piece of the model means. The model's pieces are finer parts on
    /// one side (`body.palm`, `left`). On the whole figure a tap means the piece's clinical area
    /// on that side; zoomed into that area it means the finer part itself. A part with no side
    /// (the nose) is the part without a side. `nil` for a piece this version does not know.
    public static func place(
        tappedPart part: String, side: String, zoomedInto zoom: BodyPlace?, catalogue: Catalogue
    ) -> BodyPlace? {
        guard let area = catalogue.clinicalArea(of: part) else { return nil }
        let areaPlace = BodyPlace(
            part: area, side: catalogue.sideKind(of: area).hasSide ? side : nil)
        guard zoom == areaPlace else { return areaPlace }
        return BodyPlace(part: part, side: catalogue.sideKind(of: part).hasSide ? side : nil)
    }

    /// How a piece of the model is drawn while marking places.
    public enum Paint: Sendable, Equatable {
        /// Not marked; the plain figure.
        case plain
        /// Marked (itself, or through its area or a finer part).
        case marked
        /// A finer part of the area zoomed into, not marked: one of four calm tones, so parts
        /// that touch never look alike.
        case tone(Int)
        /// Outside the area zoomed into.
        case faded
    }

    /// The paint of the piece (`part`, `side`), given the places marked and the area zoomed into.
    public static func paint(
        part: String, side: String, places: [BodyPlace], zoomedInto zoom: BodyPlace?,
        catalogue: Catalogue, tone: (String) -> Int
    ) -> Paint {
        guard let area = catalogue.clinicalArea(of: part) else {
            return zoom == nil ? .plain : .faded
        }
        let areaPlace = BodyPlace(
            part: area, side: catalogue.sideKind(of: area).hasSide ? side : nil)
        let partPlace = BodyPlace(
            part: part, side: catalogue.sideKind(of: part).hasSide ? side : nil)
        let partMarked = places.contains(partPlace)
        // An area itself marked (not only through a finer part) colours all of it.
        let areaMarked = places.contains(areaPlace)
        let finerMarked = BodyMarking.isMarked(areaPlace, in: places, catalogue: catalogue)
        guard let zoom else {
            return partMarked || areaMarked || finerMarked ? .marked : .plain
        }
        guard zoom == areaPlace else { return .faded }
        return partMarked || areaMarked ? .marked : .tone(tone(part))
    }

    // MARK: Spread (N8c.4)

    /// The path after tapping `place`: added as the next step, unless it is the last step
    /// already (a second tap on the same place does nothing).
    public static func adding(_ place: BodyPlace, to spread: SeizureSpread) -> SeizureSpread {
        guard spread.steps.last?.place != place else { return spread }
        var next = spread
        next.steps.append(SpreadStep(place: place))
        return next
    }

    /// Undo: takes back Spread to Whole Body first, then the last step.
    public static func undoing(_ spread: SeizureSpread) -> SeizureSpread {
        var next = spread
        if next.toWholeBody {
            next.toWholeBody = false
        } else if !next.steps.isEmpty {
            next.steps.removeLast()
        }
        return next
    }

    /// Links a step to one of the seizure's symptoms (or to none).
    public static func linking(step index: Int, to signId: String?, in spread: SeizureSpread)
        -> SeizureSpread
    {
        guard spread.steps.indices.contains(index) else { return spread }
        var next = spread
        next.steps[index].signId = signId
        return next
    }

    // MARK: Same as last time, the usual pattern (N8c.3)

    /// The places and direction given for the same symptom in the latest other seizure that
    /// gave any; `nil` when none did. Cancelled seizures are left out.
    public static func lastTime(
        code: String, in seizures: [SeizureRecord], excluding id: String
    ) -> (places: [BodyPlace], direction: String?)? {
        let latest = seizures.filter { $0.id != id && !$0.cancelled }
            .sorted {
                $0.start.atMs != $1.start.atMs ? $0.start.atMs > $1.start.atMs : $0.id < $1.id
            }
        for seizure in latest {
            if let entry = seizure.symptoms.first(where: {
                $0.code == code && (!$0.places.isEmpty || $0.direction != nil)
            }) {
                return (entry.places, entry.direction)
            }
        }
        return nil
    }

    /// The usual places and direction of a symptom in a profile (this type's usual pattern);
    /// `nil` when the profile has none for it.
    public static func usual(code: String, phase: String, in profile: SeizureProfile?) -> (
        places: [BodyPlace], direction: String?
    )? {
        guard
            let sign = profile?.signs.first(where: {
                $0.code == code && $0.phase == phase && (!$0.places.isEmpty || $0.direction != nil)
            })
        else { return nil }
        return (sign.places, sign.direction)
    }

    /// The profile with these places and direction as the symptom's usual pattern. A symptom
    /// the profile does not list yet is added to it, so the pattern is never lost.
    public static func settingUsual(
        code: String, phase: String, places: [BodyPlace], direction: String?,
        in profile: SeizureProfile
    ) -> SeizureProfile {
        var next = profile
        if let index = next.signs.firstIndex(where: { $0.code == code && $0.phase == phase }) {
            next.signs[index].places = places
            next.signs[index].direction = direction
        } else {
            next.signs.append(
                SignItem(code: code, phase: phase, places: places, direction: direction))
        }
        return next
    }

    // MARK: Counts for History and the report (N8c.6)

    /// How many seizures noted signs in each area (where signs were noted, and where it
    /// started), and on which side. Each seizure counts once per area and side.
    public struct Counts: Sendable, Equatable {
        /// The seizures counted (not cancelled).
        public var seizures = 0
        /// Seizures with any place given.
        public var withPlaces = 0
        /// Area (with its side, or none) to seizures that noted signs there; the whole body and
        /// codes this version does not know are kept as they are.
        public var noted: [BodyPlace: Int] = [:]
        /// Area to seizures that started there (the first step of the path).
        public var started: [BodyPlace: Int] = [:]
        /// Seizures whose places were on the left only, the right only, or both.
        public var leftOnly = 0
        public var rightOnly = 0
        public var bothSides = 0
        /// Seizures that spread to the whole body, or noted the whole body.
        public var wholeBody = 0

        public init() {}

        /// The most seizures in any one area: the top of the colour scale.
        public var highest: Int { noted.values.max() ?? 0 }

        /// The areas by how many seizures noted them, most first; the same count by code.
        public var ranked: [(place: BodyPlace, noted: Int, started: Int)] {
            noted.map { (place: $0.key, noted: $0.value, started: started[$0.key] ?? 0) }
                .sorted {
                    $0.noted != $1.noted
                        ? $0.noted > $1.noted
                        : ($0.place.part, $0.place.side ?? "") < (
                            $1.place.part, $1.place.side ?? ""
                        )
                }
        }
    }

    public static let wholeBody = "body.whole_body"

    public static func counts(_ seizures: [SeizureRecord], catalogue: Catalogue) -> Counts {
        var counts = Counts()
        for seizure in seizures where !seizure.cancelled {
            counts.seizures += 1
            let places =
                seizure.symptoms.flatMap(\.places) + seizure.spread.steps.map(\.place)
            let areas = BodyMarking.areas(places, catalogue: catalogue)
            if !areas.isEmpty { counts.withPlaces += 1 }
            for area in areas { counts.noted[area, default: 0] += 1 }
            if let start = seizure.spread.start {
                let area = BodyPlace(
                    part: catalogue.clinicalArea(of: start.part) ?? start.part, side: start.side)
                counts.started[area, default: 0] += 1
            }
            let sides = Set(areas.compactMap(\.side))
            switch (sides.contains(BodyPlace.left), sides.contains(BodyPlace.right)) {
            case (true, false): counts.leftOnly += 1
            case (false, true): counts.rightOnly += 1
            case (true, true): counts.bothSides += 1
            default: break
            }
            if seizure.spread.toWholeBody || areas.contains(where: { $0.part == wholeBody }) {
                counts.wholeBody += 1
            }
        }
        return counts
    }

    /// A step 0…1 on the colour scale for a count: 0 for none, then evenly up to the highest.
    public static func level(_ count: Int, highest: Int) -> Double {
        guard count > 0, highest > 0 else { return 0 }
        return Double(count) / Double(highest)
    }
}
