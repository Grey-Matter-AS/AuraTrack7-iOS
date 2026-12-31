// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// Marking places on the body in two levels (N8c, docs/spec/editor.md#places): a clinical area
/// ("Left Hand") is a full answer; a finer part of it ("Left Thumb") is a more precise one. The
/// list and the 3D map both mark through these rules, so a place never shows twice.
public enum BodyMarking {
    /// The places after marking `place`:
    /// - a finer part replaces its area on the same side;
    /// - an area is not added while a finer part of it on that side is marked (that says more);
    /// - a place already marked stays once.
    public static func marking(_ place: BodyPlace, in places: [BodyPlace], catalogue: Catalogue)
        -> [BodyPlace]
    {
        guard !places.contains(place) else { return places }
        let area = catalogue.clinicalArea(of: place.part)
        if place.part == area {
            let finer = places.contains {
                $0.part != area && $0.side == place.side
                    && catalogue.clinicalArea(of: $0.part) == area
            }
            return finer ? places : places + [place]
        }
        guard let area else { return places + [place] }
        return places.filter { $0 != BodyPlace(part: area, side: place.side) } + [place]
    }

    /// The places after unmarking `place`; unmarking an area also unmarks its finer parts on
    /// that side.
    public static func unmarking(_ place: BodyPlace, in places: [BodyPlace], catalogue: Catalogue)
        -> [BodyPlace]
    {
        let isArea = catalogue.clinicalArea(of: place.part) == place.part
        return places.filter { other in
            if other == place { return false }
            guard isArea, other.side == place.side else { return true }
            return catalogue.clinicalArea(of: other.part) != place.part
        }
    }

    /// Whether `place` counts as marked: marked itself, or (for an area) through a finer part
    /// on that side.
    public static func isMarked(_ place: BodyPlace, in places: [BodyPlace], catalogue: Catalogue)
        -> Bool
    {
        if places.contains(place) { return true }
        guard catalogue.clinicalArea(of: place.part) == place.part else { return false }
        return places.contains {
            $0.side == place.side && catalogue.clinicalArea(of: $0.part) == place.part
        }
    }

    /// Marks or unmarks every area of a group on one side.
    public static func settingGroup(
        _ group: BodyGroup, side: String, on: Bool, in places: [BodyPlace], catalogue: Catalogue
    ) -> [BodyPlace] {
        group.areas.reduce(places) { result, area in
            let place = BodyPlace(part: area, side: side)
            return on
                ? marking(place, in: result, catalogue: catalogue)
                : unmarking(place, in: result, catalogue: catalogue)
        }
    }

    /// The clinical areas the places count in, each once with its side, in the order first
    /// marked: what reports, the heat map and the side summary read. The whole body and codes
    /// this version does not know are kept as they are.
    public static func areas(_ places: [BodyPlace], catalogue: Catalogue) -> [BodyPlace] {
        places.reduce(into: [BodyPlace]()) { result, place in
            let rolled = BodyPlace(
                part: catalogue.clinicalArea(of: place.part) ?? place.part, side: place.side)
            if !result.contains(rolled) { result.append(rolled) }
        }
    }
}
