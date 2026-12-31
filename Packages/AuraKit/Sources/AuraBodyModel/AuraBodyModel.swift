// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraKit
import Foundation

/// The two body figures of the 3D body map and their flat outlines (N8c), about 4.5 MB together.
/// A library of their own, linked only to the iPhone and iPad app, so the Watch app and the
/// widgets do not carry them. The app hands them to AuraKit's screens:
///
///     .environment(\.auraBodyFigures, AuraBodyModel.figures)
///
/// Without it, the screens show the labelled list only. Made by `tools/body-model` from
/// MakeHuman's CC0 assets (`tools/body-model/SOURCES.md`).
public enum AuraBodyModel {
    public static let figures = AuraBodyFigures(
        model: { figure in
            Bundle.module.url(forResource: figure, withExtension: "usdz")
        },
        outline: { figure in
            Bundle.module.url(forResource: "\(figure)-outline", withExtension: "json")
        })
}
