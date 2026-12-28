//
//  ResolvedTheme.swift
//  Wurstfinger
//
//  The flat, render-ready form of a theme. Resolved once per keyboard root,
//  injected via Environment, and Equatable so SwiftUI can skip re-renders.
//

import SwiftUI

struct ResolvedTheme: Equatable {
    let boardBackground: Color
    let keyColor: Color
    let keyColorActive: Color
    let utilityKeyColor: Color
    let utilityKeyColorAlternate: Color
    /// nil = no border overlay in the view tree.
    let keyBorder: Color?
    let keyBorderWidth: CGFloat
    let cornerRadius: CGFloat
    let keySpacing: CGFloat
    let mainLabel: Color
    let utilityLabel: Color
    let hintLetter: Color
    let hintSymbol: Color
    let hintIconProminent: Color
    let hintIconSubtle: Color
    let gestureTrail: Color

    /// Whether the keys render as the bar/glass material, so the grid wraps
    /// them in a `GlassEffectContainer` on iOS 26 (glass cannot sample other
    /// glass) and each key applies the effect instead of a fill. Stored rather
    /// than derived from a resolved `keySurface`: that field would have no
    /// reader other than its own getter.
    let hasGlassKeys: Bool

    /// Whether the board is glass. Its fill exists only to keep the gaps
    /// between the keys touchable, so it is painted behind the key grid alone:
    /// carried to the keyboard's edges it would end in a visible step against
    /// the system's globe and dictation strip.
    let hasGlassBoard: Bool

    /// The unpressed fill of the key with this id. By id rather than by row:
    /// the tones alternate down the utility column, and the same assignment
    /// gives each row of the wide arrangement one tone.
    func keyColor(forKeyId keyId: String) -> Color {
        switch keyId {
        case UtilitySlot.globe, UtilitySlot.delete, UtilitySlot.space: utilityKeyColor
        case UtilitySlot.symbols, UtilitySlot.return: utilityKeyColorAlternate
        default: keyColor
        }
    }
}

extension KeyboardThemeDefinition {
    /// Minimum board alpha that still receives touches. A keyboard
    /// extension's input view only delivers touches on rendered surfaces, so
    /// a fully transparent board would drop taps between keys (#198).
    static let minimumBoardOpacity = 0.02

    /// The fill a glass board paints behind the key grid: nearly clear so the
    /// backdrop comes through, but still rendered (#198). It follows the
    /// appearance — white in light mode, black in dark — because a mid gray
    /// lightens the dark system backdrop enough to show.
    static let glassBoardColor: ThemeColor = .semantic(.systemBackground, opacity: minimumBoardOpacity)

    /// Resolves the definition into renderable values. Unparsable hex colors
    /// fall back to the Classic value of the same role, so a broken user
    /// theme degrades gracefully instead of rendering invisibly.
    func resolved() -> ResolvedTheme {
        let fallback = BuiltInThemes.classic
        let board: ThemeColor = boardSurface == .glass
            ? Self.glassBoardColor
            : boardColor.withMinimumOpacity(Self.minimumBoardOpacity)
        let key = keyColor.resolvedColor(fallback: fallback.keyColor)
        let utilityKey = utilityKeyColor?.resolvedColor() ?? key
        return ResolvedTheme(
            boardBackground: board.resolvedColor(fallback: fallback.boardColor),
            keyColor: key,
            keyColorActive: keyColorActive.resolvedColor(fallback: fallback.keyColorActive),
            utilityKeyColor: utilityKey,
            utilityKeyColorAlternate: utilityKeyColorAlternate?.resolvedColor() ?? utilityKey,
            keyBorder: keyBorder.flatMap { $0.resolvedColor() },
            keyBorderWidth: CGFloat(keyBorderWidth),
            cornerRadius: CGFloat(cornerRadius),
            keySpacing: CGFloat(keySpacing),
            mainLabel: mainLabel.resolvedColor(fallback: fallback.mainLabel),
            utilityLabel: utilityLabel.resolvedColor(fallback: fallback.utilityLabel),
            hintLetter: hintLetter.resolvedColor(fallback: fallback.hintLetter),
            hintSymbol: hintSymbol.resolvedColor(fallback: fallback.hintSymbol),
            hintIconProminent: hintIconProminent.resolvedColor(fallback: fallback.hintIconProminent),
            hintIconSubtle: hintIconSubtle.resolvedColor(fallback: fallback.hintIconSubtle),
            gestureTrail: gestureTrail.resolvedColor(fallback: fallback.gestureTrail),
            hasGlassKeys: keySurface == .glass,
            hasGlassBoard: boardSurface == .glass
        )
    }
}

extension ThemeColor {
    /// Resolves, falling back to another theme color (whose own resolution
    /// is expected to be infallible — built-ins only use valid values).
    fileprivate func resolvedColor(fallback: ThemeColor) -> Color {
        resolvedColor() ?? fallback.resolvedColor() ?? .primary
    }
}
