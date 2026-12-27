//
//  KeyboardGridView.swift
//  Wurstfinger
//
//  Generic SwiftUI grid renderer for any GridArrangement + key pool.
//

import SwiftUI

/// Generic grid renderer for a `GridArrangement` and key pool.
///
/// Uses `GridLayoutSolver` to resolve the arrangement into absolutely
/// positioned cells and `KeyboardGridLayout` to place them, so keys can span
/// multiple columns **and** rows (e.g. the landscape return key with
/// `heightMultiplier == 2`). Width/height multipliers map directly onto the
/// cell's column/row span, without hardcoding any positions.
struct KeyboardGridView: View {
    let arrangement: GridArrangement
    let keys: [String: KeyDefinition]
    let onGesture: (KeyDefinition, GestureClassification) -> Void
    var onTouchDown: (() -> Void)?
    var onSlide: ((KeyDefinition, SlidePhase) -> Void)?
    /// Forwarded to `KeyView`; returns whether the long press was handled.
    var onLongPress: ((KeyDefinition, LongPressType) -> Bool)?
    /// Active-language hint for the switch key, supplied by `KeyboardViewModel`
    /// so it reflects the loaded definition rather than re-derived storage.
    var languageLabel: String = ""
    var isLanguageLabelShown: Bool = false

    /// Render settings snapshot forwarded to every `KeyView`, read once in
    /// `DataDrivenKeyboardRootView` (see `KeyRenderSettings`). Undefaulted
    /// like `metrics`: the snapshot must come from the one observing read
    /// site, so a missing injection is a build error rather than a keyboard
    /// that silently ignores the user's label-visibility and long-press
    /// settings.
    let renderSettings: KeyRenderSettings

    @Environment(\.keyboardTheme) private var theme

    /// Learned per-key offsets in pitch fractions, driving Key-Target-Resizing
    /// (§5.4). Empty = no correction.
    var offsets: [String: CGVector] = [:]
    /// The width available to the grid (= the layout's `bounds.width`), needed to
    /// compute the visible compensation in points so drawn keys stay put (§5.5).
    var availableWidth: CGFloat = 0

    /// Resolved layout metrics injected by `DataDrivenKeyboardRootView` from
    /// the view model rather than read via `@AppStorage`: the root view
    /// derives the keyboard *width* from the same metrics, and reading the
    /// settings from a second source desynchronizes width and row height
    /// whenever the view model is configured programmatically (screenshot and
    /// showcase modes with `shouldPersistSettings: false`).
    let metrics: KeyboardLayoutMetrics

    /// Collects the touch path for the gesture trail. Held through a
    /// non-publishing store so the object is created once instead of on every
    /// body evaluation, and the samples arriving at up to 120 Hz still cannot
    /// re-render the grid and all of its keys. Only `GestureTrailOverlay`
    /// observes the recorder, and only for the one flag that says whether to
    /// draw.
    @StateObject private var trailStore = GestureTrailStore()

    private var gestureTrail: GestureTrailRecorder {
        trailStore.recorder
    }

    private static let offsetClamp = CGFloat(TouchOffsetConfiguration.default.clampFraction)

    /// The offsets that actually drive resizing: the validation spike when
    /// enabled (UI tests / device), otherwise the learned `offsets`.
    private var effectiveOffsets: [String: CGVector] {
        #if DEBUG
            if Self.isSpikeEnabled { return Self.spikeOffsets }
        #endif
        return offsets
    }

    private var columnWidth: CGFloat {
        let columns = max(arrangement.columns, 1)
        let spacing = CGFloat(columns - 1) * KeyboardConstants.Layout.gridHorizontalSpacing
        return max((availableWidth - spacing) / CGFloat(columns), 0)
    }

    var body: some View {
        let cells = GridLayoutSolver.solve(arrangement)
        let totalRows = cells.map { $0.row + $0.rowSpan }.max() ?? 0
        let activeOffsets = effectiveOffsets
        // Same per-line shifts the layout applies to the touch frames; used here
        // to produce the matching *inverse* visible compensation (§5.5).
        let lines: (vertical: [CGFloat], horizontal: [CGFloat]) =
            activeOffsets.isEmpty || columnWidth <= 0
                ? (Array(repeating: 0, count: arrangement.columns + 1), Array(repeating: 0, count: totalRows + 1))
                : KeyboardGridLayout.lineShifts(
                    cells: cells, columns: arrangement.columns, totalRows: totalRows,
                    offsets: activeOffsets, clamp: Self.offsetClamp, columnWidth: columnWidth, rowHeight: metrics.rowHeight
                )
        glassWrapped {
            KeyboardGridLayout(
                cells: cells,
                columns: arrangement.columns,
                rowHeight: metrics.rowHeight,
                horizontalSpacing: KeyboardConstants.Layout.gridHorizontalSpacing,
                verticalSpacing: KeyboardConstants.Layout.gridVerticalSpacing,
                offsets: activeOffsets,
                offsetClamp: Self.offsetClamp
            ) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    cellContent(
                        for: cell, totalRows: totalRows,
                        resizingCompensation: Self.resizingCompensation(for: cell, lines: lines)
                    )
                }
            }
        }
        // Registered here rather than on the root view so it exists wherever a
        // key is rendered — showcase, screenshot and preview hosts included —
        // and so the recorded points land in exactly the bounds the overlay
        // below draws in, with no padding or offset math to keep in sync.
        .coordinateSpace(GestureTrailRecorder.coordinateSpace)
        .overlay {
            GestureTrailOverlay(
                recorder: gestureTrail,
                headWidth: GestureTrailOverlay.headWidth(for: metrics),
                trailColor: theme.gestureTrail
            )
        }
    }

    /// Wraps the key grid in a `GlassEffectContainer` when the active theme
    /// uses glass keys, so all keys share one sampling region on iOS 26 (glass
    /// cannot sample other glass). Themes with color keys (Classic, Gold) and older
    /// systems render the grid unwrapped, unchanged. No spacing: the default
    /// one is larger than the gaps between the keys, so neighbouring keys
    /// would bulge towards each other.
    @ViewBuilder
    private func glassWrapped(@ViewBuilder _ content: () -> some View) -> some View {
        if theme.hasGlassKeys, #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 0) { content() }
        } else {
            content()
        }
    }

    /// Not private so that a test can follow the callbacks through it.
    @ViewBuilder
    func cellContent(
        for cell: SolvedCell, totalRows: Int, resizingCompensation: EdgeInsets = .init()
    ) -> some View {
        if let key = keys[cell.keyId] {
            let gap = KeyboardGridLayout.gapInsets(
                for: cell,
                columns: arrangement.columns,
                totalRows: totalRows,
                horizontalSpacing: KeyboardConstants.Layout.gridHorizontalSpacing,
                verticalSpacing: KeyboardConstants.Layout.gridVerticalSpacing
            )
            KeyView(
                key: key,
                onGesture: onGesture,
                onTouchDown: onTouchDown,
                onSlide: onSlide,
                onLongPress: onLongPress,
                gestureTrail: gestureTrail,
                spanRatio: CGFloat(cell.columnSpan) / CGFloat(cell.rowSpan),
                visualInset: KeyboardGridLayout.keyInsets(
                    for: cell,
                    columns: arrangement.columns,
                    totalRows: totalRows,
                    keyOutset: metrics.keyOutset
                ),
                touchGeometry: KeyTouchGeometry(
                    gapInsets: EdgeInsets(
                        top: gap.top, leading: gap.leading, bottom: gap.bottom, trailing: gap.trailing
                    ),
                    resizingCompensation: resizingCompensation
                ),
                settings: renderSettings,
                metrics: metrics,
                languageLabel: languageLabel,
                isLanguageLabelShown: isLanguageLabelShown
            )
            .id(cell.keyId)
        } else {
            Color.clear
        }
    }

    /// Insets that **cancel** the Key-Target-Resizing line shift, so the drawn
    /// key stays put while its touch frame moves (§5.5). Only the drawing may
    /// use them: a touch target that followed would undo the resizing. The
    /// outer grid lines never shift, so the keyboard's edges need none.
    private static func resizingCompensation(
        for cell: SolvedCell, lines: (vertical: [CGFloat], horizontal: [CGFloat])
    ) -> EdgeInsets {
        EdgeInsets(
            top: -lines.horizontal[cell.row],
            leading: -lines.vertical[cell.column],
            bottom: lines.horizontal[cell.row + cell.rowSpan],
            trailing: lines.vertical[cell.column + cell.columnSpan]
        )
    }

    // MARK: - Resizing Spike (validation hook)

    #if DEBUG
        /// Active when the resizing validation spike is enabled. The whole
        /// **center column** (`topCenter`/`center`/`bottomCenter`) shifts its
        /// hit cells right, into the `…Right` column, while the drawn keys stay
        /// put. A fixed screen point just right of the nominal center|right
        /// boundary is then reassigned from the right key to the center key —
        /// provable by coordinate taps. Set `TOUCH_OFFSET_SPIKE=1` in the launch
        /// environment (UI tests, or the scheme for a device run).
        private static let isSpikeEnabled = ProcessInfo.processInfo.environment["TOUCH_OFFSET_SPIKE"] == "1"

        private static let spikeOffsets: [String: CGVector] = {
            let shift = CGVector(dx: 0.2, dy: 0)
            return [GridSlot.topCenter: shift, GridSlot.center: shift, GridSlot.bottomCenter: shift]
        }()
    #endif

    // MARK: - Span Inspection (Test Hooks)

    /// Returns the `(rows, columns)` grid span for a placement. Pure function
    /// so the spanning behavior can be unit tested without introspecting the
    /// rendered SwiftUI tree.
    static func gridCellSpan(for placement: KeyPlacement) -> (rows: Int, columns: Int) {
        (placement.heightMultiplier, placement.widthMultiplier)
    }
}
