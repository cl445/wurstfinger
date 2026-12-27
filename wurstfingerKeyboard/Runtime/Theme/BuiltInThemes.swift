//
//  BuiltInThemes.swift
//  Wurstfinger
//
//  The compiled-in themes. Their ids are API — persisted selections and
//  future export codes reference them — and must never change.
//

import Foundation

enum BuiltInThemes {
    /// System-color theme matching the pre-engine "classic" style.
    static let classic = KeyboardThemeDefinition(
        id: "classic",
        name: "Classic",
        boardSurface: .color,
        boardColor: .semantic(.systemBackground),
        keySurface: .color,
        keyColor: .semantic(.secondarySystemBackground),
        keyColorActive: .semantic(.tertiarySystemFill),
        keyBorder: nil,
        keyBorderWidth: 0,
        cornerRadius: Double(KeyboardConstants.KeyDimensions.cornerRadius),
        mainLabel: .semantic(.primary),
        utilityLabel: .semantic(.primary),
        hintLetter: .semantic(.primary, opacity: 0.65),
        hintSymbol: .semantic(.secondary, opacity: 0.55),
        hintIconProminent: .semantic(.primary, opacity: 0.5),
        hintIconSubtle: .semantic(.secondary, opacity: 0.45),
        // The pre-engine trail color, now a theme role. Its alpha is used as
        // it stands: `GestureTrailOverlay` multiplies in the fade-out only.
        gestureTrail: .semantic(.primary, opacity: KeyboardConstants.GestureTrail.opacity)
    )

    /// Glass theme matching the pre-engine "liquidGlass" style: native Liquid
    /// Glass keys over a board that is a near-invisible color fill rather than
    /// a material — that is the touch fix from #198 (see
    /// `ResolvedTheme.boardBackground` / `KeyboardThemeDefinition.minimumBoardOpacity`).
    ///
    /// The color fields are real fallbacks, not placeholders: switching either
    /// surface back to `.color` has to yield a usable keyboard, so the board
    /// carries Classic's opaque background (a 2% gray would make the toggle
    /// look dead) and the keys carry Classic's key colors.
    static let liquidGlass = KeyboardThemeDefinition(
        id: "liquid-glass",
        name: "Liquid Glass",
        boardSurface: .glass,
        boardColor: .semantic(.systemBackground),
        keySurface: .glass,
        keyColor: .semantic(.secondarySystemBackground),
        keyColorActive: .semantic(.tertiarySystemFill),
        keyBorder: .semantic(.primary, opacity: 0.1),
        keyBorderWidth: 0.5,
        cornerRadius: Double(KeyboardConstants.KeyDimensions.cornerRadius),
        mainLabel: .semantic(.primary),
        utilityLabel: .semantic(.primary),
        hintLetter: .semantic(.primary, opacity: 0.65),
        hintSymbol: .semantic(.secondary, opacity: 0.55),
        hintIconProminent: .semantic(.primary, opacity: 0.5),
        hintIconSubtle: .semantic(.secondary, opacity: 0.45),
        gestureTrail: .semantic(.primary, opacity: KeyboardConstants.GestureTrail.opacity)
    )

    /// Golden letters on solid keys, over a glass board: white keys in light
    /// mode, slate keys in dark. Id and symbol say "dark" although the theme
    /// has both: stored selections use the id.
    ///
    /// Hint roles carry their prominence as alpha, mirroring Classic's opacity
    /// hierarchy.
    static let darkGold = KeyboardThemeDefinition(
        id: "dark-gold",
        name: "Gold",
        boardSurface: .glass,
        // Painted once the glass board is switched off.
        boardColor: .adaptive(light: "#DFE1E6", dark: "#252A34"),
        keySurface: .color,
        keyColor: .adaptive(light: "#FFFFFF", dark: "#333A48"),
        keyColorActive: .adaptive(light: "#E8DFC4", dark: "#4A5468"),
        // One step from the letter keys toward the board in light mode, away
        // from it in dark. Any lighter in dark and a press stops showing.
        utilityKeyColor: .adaptive(light: "#EDEFF3", dark: "#3D4556"),
        keyBorder: .adaptive(light: "#0000001F", dark: "#FFFFFF1F"),
        keyBorderWidth: 0.5,
        cornerRadius: Double(KeyboardConstants.KeyDimensions.cornerRadius),
        // Two golds, because one cannot serve both: #D1AA05 reaches 5.1:1 on
        // the slate key but 2.2:1 on white, #8A6700 reaches 5.2:1 on white.
        mainLabel: .adaptive(light: "#8A6700", dark: "#D1AA05"),
        utilityLabel: .adaptive(light: "#333A48", dark: "#FFFFFF"),
        hintLetter: .adaptive(light: "#333A48E6", dark: "#FFFFFFE6"),
        hintSymbol: .adaptive(light: "#333A48B3", dark: "#FFFFFFB3"),
        hintIconProminent: .adaptive(light: "#333A4899", dark: "#FFFFFF80"),
        hintIconSubtle: .adaptive(light: "#333A4899", dark: "#FFFFFF73"),
        // Gold at 0xA6 (0.65). Measured per WCAG over the slate key: gold at
        // 0.38 reaches only 1.95:1 and disappears under the finger, 0.65
        // reaches 3.06:1. White at 0.38 would give a comparable 3.09:1 but
        // collides with the already-white `utilityLabel` / `hintLetter` roles.
        gestureTrail: .adaptive(light: "#8A6700A6", dark: "#D1AA05A6")
    )

    /// Yellow letters on black keys beside utility keys in two grays: the
    /// MessagEase-inspired look. One palette for light and dark mode, because
    /// the black keys are what makes it recognizable.
    static let blackYellow = KeyboardThemeDefinition(
        id: "black-yellow",
        name: "Black & Yellow",
        boardSurface: .color,
        // Lighter than the keys, so the gaps read as thin grid lines.
        boardColor: .fixed(hex: "#3A3A3C"),
        keySurface: .color,
        keyColor: .fixed(hex: "#000000"),
        keyColorActive: .fixed(hex: "#637529"),
        utilityKeyColor: .fixed(hex: "#9A9DA1"),
        utilityKeyColorAlternate: .fixed(hex: "#C8CBCD"),
        keyBorder: nil,
        keyBorderWidth: 0,
        cornerRadius: 2,
        keySpacing: 1,
        mainLabel: .fixed(hex: "#FFF828"),
        utilityLabel: .fixed(hex: "#2C2C2E"),
        hintLetter: .fixed(hex: "#FFFFFFE6"),
        hintSymbol: .fixed(hex: "#5C9BE6"),
        // These two are only drawn on the light utility keys.
        hintIconProminent: .fixed(hex: "#2C2C2E"),
        hintIconSubtle: .fixed(hex: "#2C2C2E"),
        gestureTrail: .fixed(hex: "#00FF0080")
    )

    /// What a new install starts with, and what a selection naming no existing
    /// theme falls back to. A color that cannot be read falls back to Classic
    /// instead, see `KeyboardThemeDefinition.resolved()`.
    static let defaultTheme = darkGold

    static let all: [KeyboardThemeDefinition] = [darkGold, blackYellow, classic, liquidGlass]

    static let ids: Set<String> = Set(all.map(\.id))

    static func theme(id: String) -> KeyboardThemeDefinition? {
        all.first { $0.id == id }
    }
}

extension KeyboardThemeDefinition {
    /// Whether this theme is compiled in, or a customized version of one that
    /// is. Derived from the id. Built-ins can be customized but not renamed or
    /// deleted.
    var isBuiltIn: Bool {
        BuiltInThemes.ids.contains(id)
    }

    /// Whether this is a built-in the user has changed. A border width without
    /// a border does not count: switching the border on sets one, and it stays
    /// behind when the border is switched off again.
    var isCustomized: Bool {
        guard let original = BuiltInThemes.theme(id: id) else { return false }
        var compared = self
        if keyBorder == nil, original.keyBorder == nil {
            compared.keyBorderWidth = original.keyBorderWidth
        }
        return compared != original
    }

    /// Localized display name for built-ins; user themes show their stored
    /// name verbatim.
    var displayName: String {
        switch id {
        case BuiltInThemes.classic.id: String(localized: "Classic")
        case BuiltInThemes.liquidGlass.id: String(localized: "Liquid Glass")
        case BuiltInThemes.darkGold.id: String(localized: "Gold")
        case BuiltInThemes.blackYellow.id: String(localized: "Black & Yellow")
        default: name
        }
    }

    /// Short description shown in the theme list (built-ins only).
    var displayDescription: String? {
        switch id {
        case BuiltInThemes.classic.id: String(localized: "Traditional opaque keys")
        case BuiltInThemes.liquidGlass.id: String(localized: "Transparent glass effect (iOS 26+)")
        case BuiltInThemes.darkGold.id: String(localized: "Golden letters")
        case BuiltInThemes.blackYellow.id: String(localized: "Yellow letters, gray function keys")
        default: nil
        }
    }
}
