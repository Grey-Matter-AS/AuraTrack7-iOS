// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import SwiftUI

/// Where to find the body figures (N8c): the 3D model (`figure_1.usdz`) and the flat outlines
/// (`figure_1-outline.json`) of a figure code. They live in the `AuraBodyModel` library, which
/// only the iPhone and iPad app links, so the Watch app and the widgets never carry them.
/// AuraKit does not depend on that library; the app passes the figures in through the
/// environment. When they are missing, screens show the labelled list only (it is always there
/// as the accessible way, so nothing is lost).
public struct AuraBodyFigures: Sendable {
    public let model: @Sendable (String) -> URL?
    public let outline: @Sendable (String) -> URL?

    public init(
        model: @escaping @Sendable (String) -> URL?,
        outline: @escaping @Sendable (String) -> URL?
    ) {
        self.model = model
        self.outline = outline
    }
}

extension EnvironmentValues {
    /// The body figures, when the app has them (iPhone and iPad); nil on the Watch and in widgets.
    @Entry public var auraBodyFigures: AuraBodyFigures? = nil
}
