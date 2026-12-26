// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// The layout audit of N3: on the screen as it is drawn, no two controls overlap, nothing leaves the
/// screen sideways, and every button is at least 44 points each way. It complements
/// `performAccessibilityAudit()` (contrast, labels, text clipping, Dynamic Type), which does not look at
/// overlap between elements.
///
/// Limits: an element that lies completely inside another is taken as its parent or label, not as an
/// overlap; a switch, the switch inside it and its label are not compared (the label's frame spans the row). Vertical position is not checked, because a scroll view's content is meant to run off the
/// bottom.
enum LayoutAudit {
    static let minimumTarget: CGFloat = 44
    private static let leafTypes: [XCUIElement.ElementType] = [
        .button, .staticText, .textField, .secureTextField, .switch, .slider, .stepper,
    ]

    private struct Item {
        let label: String
        let type: XCUIElement.ElementType
        let frame: CGRect
    }

    @MainActor
    static func issues(in app: XCUIApplication) -> [String] {
        let screen = app.windows.firstMatch.frame
        var items: [Item] = []
        for type in leafTypes {
            for element in app.descendants(matching: type).allElementsBoundByIndex
            where element.exists && !element.frame.isEmpty {
                let name = element.identifier.isEmpty ? element.label : element.identifier
                items.append(
                    Item(label: "\(type.rawValue):\(name)", type: type, frame: element.frame))
            }
        }
        var found: [String] = []
        for item in items {
            if item.frame.minX < screen.minX - 1 || item.frame.maxX > screen.maxX + 1 {
                found.append("\(item.label) leaves the screen sideways: \(item.frame)")
            }
            if item.type == .button
                && (item.frame.width < minimumTarget - 0.5
                    || item.frame.height < minimumTarget - 0.5)
            {
                found.append("\(item.label) is smaller than 44 x 44 points: \(item.frame)")
            }
        }
        for (index, first) in items.enumerated() {
            for second in items[(index + 1)...] {
                let overlap = first.frame.intersection(second.frame)
                guard !overlap.isNull, overlap.width > 2, overlap.height > 2 else { continue }
                let contained =
                    first.frame.contains(second.frame) || second.frame.contains(first.frame)
                // A toggle is reported as a switch holding another switch and its label
                let labelAndSwitch =
                    [first.type, second.type].allSatisfy { $0 == .switch || $0 == .staticText }
                    && [first.type, second.type].contains(.switch)
                if !contained && !labelAndSwitch {
                    found.append("\(first.label) overlaps \(second.label): \(overlap)")
                }
            }
        }
        return found
    }
}
