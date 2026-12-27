//
//  KeyboardGridLayout.swift
//  Wurstfinger
//
//  SwiftUI Layout that positions keys with both column and row spans.
//

import SwiftUI

/// Positions keyboard keys on a fixed grid, honouring **both** column and row
/// spans. SwiftUI's `Grid` only supports column spans (`gridCellColumns`), which
/// is why a row-spanning key (e.g. the landscape return key) previously could
/// not be drawn — the old renderer trapped on it instead.
///
/// Cells are pre-resolved by `GridLayoutSolver`; the subviews handed to the
/// layout must be in the same order as `cells`. Each cell is given an explicit
/// frame, so a key can span multiple rows and/or columns.
struct KeyboardGridLayout: Layout {
    let cells: [SolvedCell]
    let columns: Int
    let rowHeight: CGFloat
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat
    /// Per-key learned offset in pitch fractions (`keyId` → `(dx, dy)`), driving
    /// Key-Target-Resizing of the touch cells (§5.4). Empty = no resizing.
    var offsets: [String: CGVector] = [:]
    /// Per-axis clamp on the offset (pitch fraction) so cells never invert (§4.3).
    var offsetClamp: CGFloat = 0.35

    private var rowCount: Int {
        cells.map { $0.row + $0.rowSpan }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews _: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let rows = rowCount
        let height = CGFloat(rows) * rowHeight + CGFloat(max(rows - 1, 0)) * verticalSpacing
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let frames = Self.cellFrames(
            cells: cells,
            columns: columns,
            bounds: bounds,
            rowHeight: rowHeight,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing,
            offsets: offsets,
            offsetClamp: offsetClamp
        )
        for (index, frame) in frames.enumerated() where index < subviews.count {
            subviews[index].place(
                at: CGPoint(x: frame.minX, y: frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }

    /// Computes the frame assigned to every cell — the pure geometry behind
    /// `placeSubviews`, exposed so touch coverage can be unit tested without a
    /// SwiftUI host. Frames are returned in the same order as `cells`.
    ///
    /// A cell's frame is the key's **effective touch target**: SwiftUI delivers
    /// touches to a Layout-placed subview within this frame. Each frame is grown
    /// by `gapInsets` so it meets its neighbours in the **middle** of the
    /// inter-key spacing, leaving no uncovered strip. `KeyView` draws the
    /// visible key inset from it by `keyInsets`, so the gap can vary while the
    /// touch frames tile the surface with no gaps — see
    /// `KeyboardGridLayoutTouchCoverageTests`.
    static func cellFrames(
        cells: [SolvedCell],
        columns: Int,
        bounds: CGRect,
        rowHeight: CGFloat,
        horizontalSpacing: CGFloat,
        verticalSpacing: CGFloat,
        offsets: [String: CGVector] = [:],
        offsetClamp: CGFloat = 0.35
    ) -> [CGRect] {
        guard columns > 0 else { return [] }
        let totalHorizontalSpacing = CGFloat(columns - 1) * horizontalSpacing
        let columnWidth = max((bounds.width - totalHorizontalSpacing) / CGFloat(columns), 0)
        let totalRows = cells.map { $0.row + $0.rowSpan }.max() ?? 0
        let (verticalShifts, horizontalShifts) = offsets.isEmpty
            ? ([CGFloat](repeating: 0, count: columns + 1), [CGFloat](repeating: 0, count: totalRows + 1))
            : lineShifts(
                cells: cells, columns: columns, totalRows: totalRows, offsets: offsets,
                clamp: offsetClamp, columnWidth: columnWidth, rowHeight: rowHeight
            )

        return cells.map { cell in
            // Cell frame: what the key fills at the grid's own spacing.
            let originX = bounds.minX + CGFloat(cell.column) * (columnWidth + horizontalSpacing)
            let originY = bounds.minY + CGFloat(cell.row) * (rowHeight + verticalSpacing)
            let width = CGFloat(cell.columnSpan) * columnWidth
                + CGFloat(cell.columnSpan - 1) * horizontalSpacing
            let height = CGFloat(cell.rowSpan) * rowHeight
                + CGFloat(cell.rowSpan - 1) * verticalSpacing

            // Touch frame: grow into the surrounding gaps so adjacent frames meet.
            let insets = gapInsets(
                for: cell,
                columns: columns,
                totalRows: totalRows,
                horizontalSpacing: horizontalSpacing,
                verticalSpacing: verticalSpacing
            )
            // Key-Target-Resizing (§5.4): the touch grid lines are perturbed
            // (separable per line), so the tiling stays a valid rectangular
            // partition even for 2D offsets. Each edge follows its shared line.
            let leftEdge = originX - insets.leading + verticalShifts[cell.column]
            let rightEdge = originX + width + insets.trailing + verticalShifts[cell.column + cell.columnSpan]
            let topEdge = originY - insets.top + horizontalShifts[cell.row]
            let bottomEdge = originY + height + insets.bottom + horizontalShifts[cell.row + cell.rowSpan]
            return CGRect(x: leftEdge, y: topEdge, width: rightEdge - leftEdge, height: bottomEdge - topEdge)
        }
    }

    private struct GridPosition: Hashable { let row: Int; let column: Int }

    /// Signed shift (points) of every interior grid line, derived from per-key
    /// offsets. A single vertical/horizontal line is shared by all cells along
    /// it, so it must move by **one** value — hence the per-key offsets adjacent
    /// to a line are averaged onto it (the smooth reach-bias component is
    /// captured; per-key residual is partially realized). A key without an
    /// offset (the slide keys never have one) has no say in the average: as a
    /// zero it would hold the line back. Outer lines stay at 0.
    /// This guarantees a disjoint, gapless partition for arbitrary 2D offsets,
    /// which independent per-edge shifts cannot (diagonal-corner mismatch).
    ///
    /// Per-line touch-grid shifts (points), exposed so `KeyboardGridView` can
    /// derive the matching **visible** compensation (keep the drawn key fixed
    /// while the touch frame moves, §5.5). Both callers must use the same
    /// `columnWidth`/`rowHeight` for the shifts to agree.
    static func lineShifts(
        cells: [SolvedCell], columns: Int, totalRows: Int,
        offsets: [String: CGVector], clamp: CGFloat, columnWidth: CGFloat, rowHeight: CGFloat
    ) -> (vertical: [CGFloat], horizontal: [CGFloat]) {
        var cellsByPosition: [GridPosition: SolvedCell] = [:]
        for cell in cells {
            for row in cell.row ..< cell.row + cell.rowSpan {
                for column in cell.column ..< cell.column + cell.columnSpan {
                    cellsByPosition[GridPosition(row: row, column: column)] = cell
                }
            }
        }

        /// Average offset of the keys on both sides of a line, or `nil` if
        /// neither has one or the line runs through the middle of a key.
        func sharedOffset(
            _ first: GridPosition, _ second: GridPosition, _ axis: KeyPath<CGVector, CGFloat>
        ) -> CGFloat? {
            guard let firstKey = cellsByPosition[first]?.keyId,
                  let secondKey = cellsByPosition[second]?.keyId,
                  firstKey != secondKey
            else { return nil }
            return average([firstKey, secondKey].compactMap { offsets[$0] }.map {
                min(max($0[keyPath: axis], -clamp), clamp)
            })
        }

        let vertical = (0 ... columns).map { line -> CGFloat in
            guard line > 0, line < columns else { return 0 }
            return columnWidth * (average((0 ..< totalRows).compactMap { row in
                sharedOffset(
                    GridPosition(row: row, column: line - 1), GridPosition(row: row, column: line), \.dx
                )
            }) ?? 0)
        }
        let horizontal = (0 ... totalRows).map { line -> CGFloat in
            guard line > 0, line < totalRows else { return 0 }
            return rowHeight * (average((0 ..< columns).compactMap { column in
                sharedOffset(
                    GridPosition(row: line - 1, column: column), GridPosition(row: line, column: column), \.dy
                )
            }) ?? 0)
        }
        return (vertical, horizontal)
    }

    private static func average(_ values: [CGFloat]) -> CGFloat? {
        values.isEmpty ? nil : values.reduce(0, +) / CGFloat(values.count)
    }

    /// Per-side amount by which a cell's touch frame grows into the gap toward
    /// its neighbours: half the spacing on each interior side, and zero at the
    /// keyboard's outer edges (so the grid still ends exactly at `bounds`).
    ///
    /// Single source of truth shared by `cellFrames`, which expands the touch
    /// frame, and `keyInsets`, which places the **visible** key inside it.
    static func gapInsets(
        for cell: SolvedCell,
        columns: Int,
        totalRows: Int,
        horizontalSpacing: CGFloat,
        verticalSpacing: CGFloat
    ) -> (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        let halfH = horizontalSpacing / 2
        let halfV = verticalSpacing / 2
        return (
            top: cell.row == 0 ? 0 : halfV,
            leading: cell.column == 0 ? 0 : halfH,
            bottom: cell.row + cell.rowSpan >= totalRows ? 0 : halfV,
            trailing: cell.column + cell.columnSpan >= columns ? 0 : halfH
        )
    }

    /// Distance from each side of a cell's touch frame to the key drawn in it.
    ///
    /// `keyOutset` moves all four sides alike, the outer ones too: every key
    /// stays centered on its place and keeps the size of its neighbours. At the
    /// keyboard's edge the result is negative for a gap narrower than the
    /// grid's, so the key reaches a little into the board's padding.
    static func keyInsets(
        for cell: SolvedCell,
        columns: Int,
        totalRows: Int,
        keyOutset: CGFloat
    ) -> EdgeInsets {
        let gap = gapInsets(
            for: cell,
            columns: columns,
            totalRows: totalRows,
            horizontalSpacing: KeyboardConstants.Layout.gridHorizontalSpacing,
            verticalSpacing: KeyboardConstants.Layout.gridVerticalSpacing
        )
        return EdgeInsets(
            top: gap.top - keyOutset,
            leading: gap.leading - keyOutset,
            bottom: gap.bottom - keyOutset,
            trailing: gap.trailing - keyOutset
        )
    }
}
