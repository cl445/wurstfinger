//
//  KeyTouchGeometry.swift
//  Wurstfinger
//
//  Relates a touchdown to the key's nominal place, whatever Key-Target-Resizing
//  did to its touch cell (spec §4.1, §5.5).
//

import SwiftUI

/// Where a touch landed on a key.
struct KeyTouchdown: Equatable {
    /// Normalized to the key's nominal grid cell: 0.5 is its center, one unit
    /// is the size of the cell. Lies outside `[0,1]` for a touch in the gap or
    /// on ground the cell gained by resizing.
    let position: CGPoint
    /// Whether the touch would have hit a neighbour without the correction.
    var isReassigned = false
    /// How long the finger rested on the key, if measured.
    var duration: TimeInterval?
}

/// How a key's touch cell differs from its nominal grid cell.
struct KeyTouchGeometry {
    /// Growth of the touch cell into the gaps around it.
    var gapInsets = EdgeInsets()
    /// Insets that undo the shift of the cell's grid lines: positive where the
    /// cell has grown, negative where it has shrunk, zero at the keyboard's
    /// outer edges.
    var resizingCompensation = EdgeInsets()

    /// - Parameters:
    ///   - point: The touchdown, in the same space as `touchCell`.
    ///   - touchCell: The rendered, possibly resized cell.
    /// - Returns: `nil` as long as the cell has not been measured.
    func touchdown(at point: CGPoint, inTouchCell touchCell: CGRect) -> KeyTouchdown? {
        let unshiftedCell = Self.inset(touchCell, by: resizingCompensation)
        let gridCell = Self.inset(unshiftedCell, by: gapInsets)
        guard gridCell.width > 0, gridCell.height > 0 else { return nil }
        // Only a line that moved can have taken ground from a neighbour. A key
        // drawn beyond the outer edge takes touches there without doing so.
        let isReassigned = resizingCompensation.leading > 0 && point.x < unshiftedCell.minX
            || resizingCompensation.trailing > 0 && point.x > unshiftedCell.maxX
            || resizingCompensation.top > 0 && point.y < unshiftedCell.minY
            || resizingCompensation.bottom > 0 && point.y > unshiftedCell.maxY
        return KeyTouchdown(
            position: CGPoint(
                x: (point.x - gridCell.minX) / gridCell.width,
                y: (point.y - gridCell.minY) / gridCell.height
            ),
            isReassigned: isReassigned
        )
    }

    /// The keyboard is pinned to left-to-right, so leading is always left.
    private static func inset(_ rect: CGRect, by insets: EdgeInsets) -> CGRect {
        CGRect(
            x: rect.minX + insets.leading,
            y: rect.minY + insets.top,
            width: rect.width - insets.leading - insets.trailing,
            height: rect.height - insets.top - insets.bottom
        )
    }
}
