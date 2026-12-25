//
//  KeySpacingTests.swift
//  WurstfingerTests
//
//  The gap between the drawn keys: it must never move a key or its touch
//  target, and the labels have to follow the size that is left for them.
//

import SwiftUI
import Testing
@testable import WurstfingerApp

struct KeySpacingTests {
    private func metrics(spacing: CGFloat, width: CGFloat = 270, aspectRatio: CGFloat = 1) -> KeyboardLayoutMetrics {
        KeyboardLayoutMetrics.resolve(
            wishWidth: width,
            aspectRatio: aspectRatio,
            columns: 4,
            availableWidth: 0,
            screenHeight: 0,
            keySpacing: spacing
        )
    }

    /// The drawn frame of every 1×1 key, by row and column.
    private func drawnKeys(_ metrics: KeyboardLayoutMetrics) throws -> [[Int]: CGRect] {
        let arrangement = try #require(StandardArrangements.grid3x3[.portrait])
        let cells = GridLayoutSolver.solve(arrangement)
        let rows = GridLayoutSolver.rowCount(arrangement)
        let padding = KeyboardConstants.Layout.self
        let frames = KeyboardGridLayout.cellFrames(
            cells: cells,
            columns: arrangement.columns,
            bounds: CGRect(x: 0, y: 0, width: metrics.keyboardWidth - 2 * padding.horizontalPadding, height: 0),
            rowHeight: metrics.rowHeight,
            horizontalSpacing: padding.gridHorizontalSpacing,
            verticalSpacing: padding.gridVerticalSpacing
        )
        var drawn: [[Int]: CGRect] = [:]
        for (cell, frame) in zip(cells, frames) where cell.columnSpan == 1 && cell.rowSpan == 1 {
            let insets = KeyboardGridLayout.keyInsets(
                for: cell, columns: arrangement.columns, totalRows: rows, keyOutset: metrics.keyOutset
            )
            drawn[[cell.row, cell.column]] = CGRect(
                x: frame.minX + insets.leading,
                y: frame.minY + insets.top,
                width: frame.width - insets.leading - insets.trailing,
                height: frame.height - insets.top - insets.bottom
            )
        }
        return drawn
    }

    @Test(arguments: [0, 3, 5, 10] as [CGFloat])
    func keysKeepTheirCentersAndShareOneSize(spacing: CGFloat) throws {
        let metrics = metrics(spacing: spacing)
        let drawn = try drawnKeys(metrics)
        let stock = try drawnKeys(self.metrics(spacing: 5))
        #expect(drawn.count == 13)
        for (position, key) in drawn {
            let reference = try #require(stock[position])
            #expect(abs(key.midX - reference.midX) < 0.001)
            #expect(abs(key.midY - reference.midY) < 0.001)
            #expect(abs(key.width - metrics.keyWidth) < 0.001)
            #expect(abs(key.height - metrics.keyHeight) < 0.001)
        }
        let first = try #require(drawn[[0, 0]])
        let right = try #require(drawn[[0, 1]])
        let below = try #require(drawn[[1, 0]])
        #expect(abs(right.minX - first.maxX - spacing) < 0.001)
        #expect(abs(below.minY - first.maxY - spacing) < 0.001)
    }

    /// Only the drawing changes: a different size or cell would move the keys
    /// under the user's thumb and reclassify swipes.
    @Test func theGridDoesNotDependOnTheSpacing() {
        let stock = metrics(spacing: 5)
        for spacing in [0, 10] as [CGFloat] {
            let other = metrics(spacing: spacing)
            #expect(other.keyboardWidth == stock.keyboardWidth)
            #expect(other.totalHeight == stock.totalHeight)
            #expect(other.cellWidth == stock.cellWidth)
            #expect(other.cellAspectRatio == stock.cellAspectRatio)
        }
    }

    @Test func labelsScaleWithTheDrawnKey() {
        let stock = metrics(spacing: 5)
        #expect(stock.fontScale == stock.cellHeight / KeyboardConstants.KeyDimensions.height)
        for spacing in [0, 10] as [CGFloat] {
            let other = metrics(spacing: spacing)
            #expect(abs(other.fontScale / stock.fontScale - other.keyHeight / stock.keyHeight) < 0.001)
        }
    }

    /// The limit depends on the shorter side of a key: a wide aspect ratio
    /// leaves less height, and there the labels run out of room first.
    @Test func smallKeysLimitTheSpacing() {
        #expect(metrics(spacing: 10).keySpacing == 10)
        #expect(metrics(spacing: 10, width: 200).keySpacing == 7)
        #expect(metrics(spacing: 10, aspectRatio: 1.62).keySpacing == 6)
        // Never below what the smallest keyboard always had.
        #expect(metrics(spacing: 10, width: 90).keySpacing == 5)
        #expect(metrics(spacing: 0, width: 90).keySpacing == 0)
    }
}
