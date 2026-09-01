//
//  ThemeMiniature.swift
//  wurstfinger
//
//  A miniature of the whole board in one theme, used as the face of a theme
//  card in the gallery and in the template chooser.
//

import SwiftUI

/// Scaled-down still of the keyboard as `theme` paints it: the board, the
/// nine letter keys, the utility column and the space bar, drawn through the
/// same resolved values and surface branches `KeyView` renders.
///
/// It replaces a single-key swatch because a swatch cannot do the job it
/// exists for. At swatch size Classic and Liquid Glass are the same pale
/// rounded square, and every theme that differs only in how it treats utility
/// keys — the reference look's white function labels against colored letters,
/// for one — is indistinguishable. A miniature board shows the letter/utility
/// split, the board color between the keys, the corner radius and the border
/// in one glance, which is what makes the card able to carry the choice
/// without a second, full-size preview on the same screen.
struct ThemeMiniature: View {
    let theme: KeyboardThemeDefinition

    /// Columns and rows of the real board this reproduces: three letter
    /// columns plus the utility column, three letter rows plus the space row.
    static let columns = 4
    static let rows = 4

    /// Letters of the German center block. Hard-coded rather than read from a
    /// `KeyboardDefinition`: this is a picture of a theme, not of a layout,
    /// and it must render identically whatever language is selected.
    private static let letterRows = [["a", "n", "i"], ["h", "d", "r"], ["t", "e", "s"]]

    /// Board padding and key gap as fractions of the board's width, so the
    /// miniature keeps its proportions at every size it is drawn at — the
    /// gallery card and the smaller template row are the same view.
    static let boardInsetFraction: CGFloat = 0.045
    static let keyGapFraction: CGFloat = 0.022

    /// Side of one key at a given board width.
    static func keySide(forBoardWidth width: CGFloat) -> CGFloat {
        let inset = width * boardInsetFraction
        let gap = width * keyGapFraction
        return (width - 2 * inset - CGFloat(columns - 1) * gap) / CGFloat(columns)
    }

    /// Shrink factor from a rendered key to this miniature, so the theme's
    /// point values keep their *proportions* here. Used raw, a 12 pt radius
    /// would turn a 30 pt key into a pill.
    static func keyScale(forBoardWidth width: CGFloat) -> CGFloat {
        keySide(forBoardWidth: width) / KeyboardConstants.KeyDimensions.height
    }

    /// The theme's corner radius at miniature scale.
    static func miniatureRadius(forKeyRadius radius: CGFloat, boardWidth: CGFloat) -> CGFloat {
        radius * keyScale(forBoardWidth: boardWidth)
    }

    /// The theme's border width at miniature scale, but never thinner than a
    /// hairline: scaled down, a 0.5 pt border would vanish and a theme with a
    /// border would look like one without.
    static func miniatureBorderWidth(forKeyBorderWidth width: CGFloat, boardWidth: CGFloat) -> CGFloat {
        max(width * keyScale(forBoardWidth: boardWidth), 0.5)
    }

    var body: some View {
        GeometryReader { proxy in
            board(width: proxy.size.width)
        }
        // The board is square because four columns of square keys are: the
        // aspect ratio is what lets the miniature live in a flexible grid cell
        // and still hand `GeometryReader` a finite height.
        .aspectRatio(1, contentMode: .fit)
        // Decoration beside a label that already names the theme.
        .accessibilityHidden(true)
    }

    @ViewBuilder private func board(width: CGFloat) -> some View {
        let resolved = theme.resolved()
        let inset = width * Self.boardInsetFraction
        let gap = width * Self.keyGapFraction
        let side = Self.keySide(forBoardWidth: width)

        ZStack {
            // The app behind the keyboard, stood in for. A glass board is
            // near-clear by design (#198) and a glass key samples whatever is
            // actually rendered behind it — which, without this, is the
            // settings screen's own white page. That made the glass card the
            // one card the light/dark switch could not move: it stayed light
            // while every other card went dark. This layer follows the
            // overridden `colorScheme`, so glass has an appearance-appropriate
            // surface to pick up, the way it would on a device.
            Color(.systemBackground)
            resolved.boardBackground
            grid(resolved, width: width, side: side, gap: gap)
                .padding(inset)
        }
        .frame(width: width, height: width)
        .clipShape(RoundedRectangle(cornerRadius: width * 0.08))
    }

    private func grid(_ resolved: ResolvedTheme, width: CGFloat, side: CGFloat, gap: CGFloat) -> some View {
        Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(Array(Self.letterRows.enumerated()), id: \.offset) { index, letters in
                GridRow {
                    ForEach(letters, id: \.self) { letter in
                        key(resolved, width: width, side: side) {
                            glyph(letter, color: resolved.mainLabel, side: side)
                        }
                    }
                    key(resolved, width: width, side: side) {
                        utilityGlyph(at: index, resolved: resolved, side: side)
                    }
                }
            }
            GridRow {
                // `Color.clear`, not `EmptyView`: a glass key takes its size
                // from the view the effect is applied to, and an empty one
                // collapses the spanning cell to nothing — which pulled the
                // return key out of the utility column on every glass theme.
                key(resolved, width: width, side: side) {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .gridCellColumns(Self.columns - 1)
                key(resolved, width: width, side: side) {
                    icon("return", color: resolved.utilityLabel, side: side)
                }
            }
        }
    }

    /// Globe, the numeric-layer label and delete, in the order the real
    /// utility column carries them.
    @ViewBuilder private func utilityGlyph(at row: Int, resolved: ResolvedTheme, side: CGFloat) -> some View {
        switch row {
        case 0: icon("globe", color: resolved.hintIconProminent, side: side)
        case 1: glyph("123", color: resolved.utilityLabel, side: side, weight: .medium)
        default: icon("delete.left", color: resolved.utilityLabel, side: side)
        }
    }

    // MARK: - Keys

    /// One key, drawn through the same three branches `KeyView` renders:
    /// native Liquid Glass on iOS 26 (no border — the effect replaces the
    /// background layer), the `.bar` material with the border below it, a
    /// plain fill with the border for a color key.
    @ViewBuilder private func key(
        _ resolved: ResolvedTheme,
        width: CGFloat,
        side: CGFloat,
        @ViewBuilder label: () -> some View
    ) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: Self.miniatureRadius(forKeyRadius: resolved.cornerRadius, boardWidth: width)
        )
        Group {
            if resolved.hasGlassKeys, #available(iOS 26.0, *) {
                label().glassEffect(.regular.tint(KeyView.glassTint), in: shape)
            } else if resolved.hasGlassKeys {
                filled(shape, with: .bar, resolved: resolved, width: width).overlay(label())
            } else {
                filled(shape, with: resolved.keyColor, resolved: resolved, width: width).overlay(label())
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: side)
    }

    /// Mirrors `KeyView.filled`: no border in the tree at all for a theme
    /// without one.
    @ViewBuilder private func filled(
        _ shape: RoundedRectangle,
        with fill: some ShapeStyle,
        resolved: ResolvedTheme,
        width: CGFloat
    ) -> some View {
        if let border = resolved.keyBorder, resolved.keyBorderWidth > 0 {
            shape.fill(fill)
                .overlay(shape.strokeBorder(
                    border,
                    lineWidth: Self.miniatureBorderWidth(forKeyBorderWidth: resolved.keyBorderWidth, boardWidth: width)
                ))
        } else {
            shape.fill(fill)
        }
    }

    // MARK: - Labels

    /// Fraction of a key the letter glyphs are drawn at. Sized from the key
    /// rather than from the ambient font: the miniature is a picture, and it
    /// has to keep its proportions when the card grows with Dynamic Type.
    private static let glyphFraction: CGFloat = 0.42

    private func glyph(
        _ text: String,
        color: Color,
        side: CGFloat,
        weight: Font.Weight = .semibold
    ) -> some View {
        Text(verbatim: text)
            .font(.system(size: side * Self.glyphFraction, weight: weight, design: .rounded))
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func icon(_ systemImage: String, color: Color, side: CGFloat) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: side * Self.glyphFraction))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    HStack(spacing: 12) {
        ForEach(BuiltInThemes.all) { theme in
            ThemeMiniature(theme: theme)
        }
    }
    .padding()
}
