//
//  KeyboardThemeDefinition.swift
//  Wurstfinger
//
//  The persisted description of a keyboard theme. A theme is data, not a
//  code path: built-ins (Classic, Liquid Glass, Gold) and user themes
//  all render through the same resolver.
//

import Foundation
import SwiftUI

struct KeyboardThemeDefinition: Identifiable, Equatable {
    /// Built-ins use stable string ids ("classic", …); user themes use UUID
    /// strings. Whether a theme is built-in is derived from the id — it is
    /// never trusted from persisted data.
    var id: String
    var name: String

    // MARK: Surfaces

    // Surface style and surface color are independent, and the colors stay in
    // the model even while glass is switched on: **the key color is never the
    // glass tint** (that is the constant `KeyView.glassTint`). Toggling glass
    // off therefore restores the user's own color losslessly, and the editor
    // needs no shadow copy of the palette. Serving one value as both would
    // render wrong in both directions — a Classic copy with glass on would
    // become an opaque tinted pane with no glass in it, and a Liquid Glass copy
    // with glass off would leave nearly invisible keys.

    var boardSurface: BoardSurfaceStyle
    /// Board fill for `boardSurface == .color`; shows through the gaps between
    /// keys. A glass board paints `Self.glassBoardColor` instead.
    var boardColor: ThemeColor
    var keySurface: KeySurfaceStyle
    /// Key fill for `keySurface == .color`.
    var keyColor: ThemeColor
    /// Key fill while pressed. Glass keys have no visible pressed state.
    var keyColorActive: ThemeColor
    /// Fill of the utility keys and the space bar for `keySurface == .color`.
    /// nil = they share `keyColor`, and follow it when it changes.
    var utilityKeyColor: ThemeColor?
    /// Fill of every other utility key, so the column can alternate between two
    /// tones. nil = all of them share `utilityKeyColor`.
    var utilityKeyColorAlternate: ThemeColor?
    /// nil = no border overlay at all (Classic).
    var keyBorder: ThemeColor?
    var keyBorderWidth: Double
    var cornerRadius: Double
    /// Gap between the drawn keys in points, 0 to 10. It changes neither the
    /// keyboard's size nor the touch areas, and a small keyboard draws less, see
    /// `KeyboardLayoutMetrics.maxKeySpacing`.
    var keySpacing = DeviceLayout.defaultKeySpacing

    // MARK: Labels

    var mainLabel: ThemeColor
    var utilityLabel: ThemeColor
    var hintLetter: ThemeColor
    var hintSymbol: ThemeColor
    /// Globe/dismiss icon hints and the language label.
    var hintIconProminent: ThemeColor
    /// Copy/cut/paste icon hints.
    var hintIconSubtle: ThemeColor

    /// Color of the swipe trail. Its alpha is used literally — the draw path
    /// multiplies in the fade-out and nothing else.
    var gestureTrail: ThemeColor

    // MARK: Surface switches

    /// Switches the keys between the glass material and their own color.
    ///
    /// The editor's glass toggle writes through here rather than assigning
    /// `keySurface` inline, so the promise that switching glass on keeps the
    /// palette intact lives in the model and can be tested there. A test that
    /// re-implements the assignment tests Swift, not this rule.
    mutating func setGlassKeys(_ isOn: Bool) {
        keySurface = isOn ? .glass : .color
    }

    /// Switches the board between near-clear glass and its own color. Same
    /// reasoning as `setGlassKeys(_:)`.
    mutating func setGlassBoard(_ isOn: Bool) {
        boardSurface = isOn ? .glass : .color
    }

    /// Border color a theme without one gets when the border is switched on.
    /// Semantic, so it contrasts with light and dark keys alike.
    static let defaultKeyBorder: ThemeColor = .semantic(.primary, opacity: 0.19)

    /// Thinnest border that actually renders, and the editor slider's minimum.
    static let minimumKeyBorderWidth = 0.5

    /// Switches the key border on or off.
    ///
    /// Unlike the two glass switches this one is a *coupled* write, which is
    /// why it lives here rather than inline in the editor's binding: turning
    /// the border on has to bring a width with it. `KeyView.filled` draws no
    /// border at all at width 0, so a Classic copy (no border, width 0) would
    /// switch the border on and see nothing change — and the width slider would
    /// be handed a stored 0 that sits below its own range.
    ///
    /// A width the user already picked is kept, and so is a color the theme
    /// already carries, so switching on never overwrites either. Switching off
    /// clears the color — nil is what "no border" means — so a caller that
    /// wants the round trip to be lossless passes the old one back in as
    /// `previousColor`. That color may be a pair picked for light and dark
    /// separately; `mergedIn` reduces it to one color, for a theme whose other
    /// colors have been merged since.
    mutating func setKeyBorder(
        _ isOn: Bool,
        previousColor: ThemeColor? = nil,
        mergedIn colorScheme: ColorScheme? = nil
    ) {
        guard isOn else {
            keyBorder = nil
            return
        }
        keyBorder = keyBorder ?? previousColor?.merged(ifIn: colorScheme) ?? Self.defaultKeyBorder
        if keyBorderWidth == 0 {
            keyBorderWidth = Self.minimumKeyBorderWidth
        }
    }

    /// Gives the utility keys a color of their own, or lets them share the
    /// other keys' color again. Switching off takes the second color with it:
    /// without a first one there is nothing to alternate with.
    ///
    /// Starts from the color the keys already show, or from `previousColor`,
    /// which `mergedIn` reduces to one color like in `setKeyBorder`.
    mutating func setUtilityKeyColor(
        _ isOn: Bool,
        previousColor: ThemeColor? = nil,
        mergedIn colorScheme: ColorScheme? = nil
    ) {
        guard isOn else {
            utilityKeyColor = nil
            utilityKeyColorAlternate = nil
            return
        }
        let shownKeyColor = keyColor.resolvedColor() == nil ? BuiltInThemes.classic.keyColor : keyColor
        utilityKeyColor = utilityKeyColor ?? previousColor?.merged(ifIn: colorScheme) ?? shownKeyColor
    }

    /// Lets every other utility key take a second color, or not. Has no effect
    /// while the utility keys have no color of their own.
    mutating func setUtilityKeyColorAlternate(
        _ isOn: Bool,
        previousColor: ThemeColor? = nil,
        mergedIn colorScheme: ColorScheme? = nil
    ) {
        guard isOn, let utilityKeyColor else {
            utilityKeyColorAlternate = nil
            return
        }
        utilityKeyColorAlternate = utilityKeyColorAlternate
            ?? previousColor?.merged(ifIn: colorScheme) ?? utilityKeyColor
    }
}

extension KeyboardThemeDefinition {
    /// Whether anything behind the board can show through it. Only then does
    /// the system backdrop behind the keyboard have a visible effect.
    var isBoardTranslucent: Bool {
        boardSurface == .glass || !boardColor.isOpaque
    }

    /// The theme with every color pinned to what it renders in `colorScheme`.
    ///
    /// For the editor's preview: a sheet renders system colors at the elevated
    /// level, so in dark mode a live `systemBackground` comes out lighter there
    /// than in the real keyboard and in the color wells.
    func frozen(in colorScheme: ColorScheme) -> KeyboardThemeDefinition {
        mappingColors { $0.frozen(in: colorScheme) }
    }

    /// Whether any color was picked for light and dark separately. Semantic
    /// colors do not count: they follow the appearance on their own.
    var hasSeparateAppearanceColors: Bool {
        var isSeparate = false
        _ = mappingColors { color in
            if case .adaptive = color { isSeparate = true }
            return color
        }
        return isSeparate
    }

    /// The theme with every separately picked pair reduced to its value in
    /// `colorScheme`, so one color serves both appearances again.
    func mergingAppearanceColors(in colorScheme: ColorScheme) -> KeyboardThemeDefinition {
        mappingColors { $0.merged(in: colorScheme) }
    }

    /// The theme with every switched-off color set to what switching it on
    /// would start from: the previous color passed in, or else the one
    /// `setUtilityKeyColor` and `setUtilityKeyColorAlternate` take.
    ///
    /// The `original` for `restoringAppearanceColors(of:mergedIn:)`, so that a
    /// color switched on after the merge gets both sides back as well.
    func fillingSwitchedOffColors(
        keyBorder previousKeyBorder: ThemeColor?,
        utilityKeyColor previousUtilityKeyColor: ThemeColor?,
        utilityKeyColorAlternate previousUtilityKeyColorAlternate: ThemeColor?
    ) -> KeyboardThemeDefinition {
        var filled = self
        filled.keyBorder = keyBorder ?? previousKeyBorder
        filled.utilityKeyColor = utilityKeyColor ?? previousUtilityKeyColor ?? keyColor
        filled.utilityKeyColorAlternate = utilityKeyColorAlternate
            ?? previousUtilityKeyColorAlternate ?? filled.utilityKeyColor
        return filled
    }

    /// Undoes `mergingAppearanceColors(in:)` for every color that was not
    /// changed since: `original` is the theme the merge started from.
    func restoringAppearanceColors(
        of original: KeyboardThemeDefinition,
        mergedIn colorScheme: ColorScheme
    ) -> KeyboardThemeDefinition {
        let merged = original.mergingAppearanceColors(in: colorScheme)
        var restored = self
        for role in Self.colorRoles where self[keyPath: role] == merged[keyPath: role] {
            restored[keyPath: role] = original[keyPath: role]
        }
        for role in Self.optionalColorRoles where self[keyPath: role] == merged[keyPath: role] {
            restored[keyPath: role] = original[keyPath: role]
        }
        return restored
    }

    /// Every color role except the optional ones.
    private static var colorRoles: [WritableKeyPath<KeyboardThemeDefinition, ThemeColor>] {
        [
            \.boardColor, \.keyColor, \.keyColorActive,
            \.mainLabel, \.utilityLabel,
            \.hintLetter, \.hintSymbol, \.hintIconProminent, \.hintIconSubtle,
            \.gestureTrail,
        ]
    }

    /// The color roles a theme may leave out.
    private static var optionalColorRoles: [WritableKeyPath<KeyboardThemeDefinition, ThemeColor?>] {
        [\.keyBorder, \.utilityKeyColor, \.utilityKeyColorAlternate]
    }

    private func mappingColors(_ transform: (ThemeColor) -> ThemeColor) -> KeyboardThemeDefinition {
        var mapped = self
        for role in Self.colorRoles {
            mapped[keyPath: role] = transform(self[keyPath: role])
        }
        for role in Self.optionalColorRoles {
            mapped[keyPath: role] = self[keyPath: role].map(transform)
        }
        return mapped
    }
}

extension ThemeColor {
    /// A separately picked pair reduced to its value in `colorScheme`; any
    /// other color unchanged.
    fileprivate func merged(in colorScheme: ColorScheme) -> ThemeColor {
        guard case .adaptive = self else { return self }
        return frozen(in: colorScheme)
    }

    /// Undoes `merged(in:)` unless the color was changed since: `original` is
    /// the color the merge started from.
    func restored(to original: ThemeColor?, mergedIn colorScheme: ColorScheme) -> ThemeColor {
        guard let original, self == original.merged(in: colorScheme) else { return self }
        return original
    }

    /// `merged(in:)` for an optional appearance; nil leaves the color as it is.
    fileprivate func merged(ifIn colorScheme: ColorScheme?) -> ThemeColor {
        colorScheme.map(merged(in:)) ?? self
    }
}

/// Tolerant, stable persistence: explicit keys, and every field except
/// id/name and the optional roles falls back to its Classic value — for a
/// customized built-in, to its own original value — so a
/// theme written by another app version — with additional fields, unknown enum
/// cases, or a role it stores differently — still decodes.
/// `keyBorder` and the two utility key colors are optional — an absent or
/// unreadable value means "no border" and "same as the other keys", which are
/// Classic's values for those roles.
extension KeyboardThemeDefinition: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, name
        case boardSurface, boardColor
        case keySurface, keyColor, keyColorActive
        case utilityKeyColor, utilityKeyColorAlternate
        case keyBorder, keyBorderWidth, cornerRadius, keySpacing
        case mainLabel, utilityLabel
        case hintLetter, hintSymbol, hintIconProminent, hintIconSubtle
        case gestureTrail
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = LegacySurfaces(decoder: decoder)
        // Only id and name may fail the decode. Everything else reads through
        // `decodeIfReadable`, which degrades a malformed value the same way a
        // missing one degrades: `ThemeStore.Archive.FailableTheme` turns any
        // throw in here into the loss of the whole theme, and the next
        // save/delete rewrites the archive from that lossy read — so one
        // unreadable field would cost the user every color in the theme,
        // permanently.
        id = try container.decode(String.self, forKey: .id)
        // A customized built-in falls back to its own original: a required role
        // added after it was stored then takes the look that theme ships with.
        // The optional roles stay nil, because absent also means switched off.
        let fallback = BuiltInThemes.theme(id: id) ?? BuiltInThemes.classic
        name = try container.decode(String.self, forKey: .name)
        boardSurface = container.decodeIfReadable(BoardSurfaceStyle.self, forKey: .boardSurface)
            ?? legacy.boardSurface ?? fallback.boardSurface
        boardColor = container.decodeIfReadable(ThemeColor.self, forKey: .boardColor)
            ?? legacy.boardColor ?? fallback.boardColor
        keySurface = container.decodeIfReadable(KeySurfaceStyle.self, forKey: .keySurface)
            ?? legacy.keySurface ?? fallback.keySurface
        keyColor = container.decodeIfReadable(ThemeColor.self, forKey: .keyColor)
            ?? legacy.keyColor ?? fallback.keyColor
        keyColorActive = container.decodeIfReadable(ThemeColor.self, forKey: .keyColorActive)
            ?? legacy.keyColorActive ?? fallback.keyColorActive
        // A color that does not resolve counts as absent. Otherwise the editor
        // would show it as switched on and offer a second color to go with it.
        utilityKeyColor = container.decodeIfReadable(ThemeColor.self, forKey: .utilityKeyColor)
            .flatMap { $0.resolvedColor() == nil ? nil : $0 }
        // Without a first color there is nothing to alternate with, and the
        // editor would show a second color it offers no switch for.
        utilityKeyColorAlternate = utilityKeyColor == nil
            ? nil
            : container.decodeIfReadable(ThemeColor.self, forKey: .utilityKeyColorAlternate)
        keyBorder = container.decodeIfReadable(ThemeColor.self, forKey: .keyBorder)
        let storedBorderWidth = container.decodeIfReadable(Double.self, forKey: .keyBorderWidth)
            ?? fallback.keyBorderWidth
        // A theme that names a border colour but stores a width of zero (or
        // less) would show an enabled, permanently invisible border in the
        // editor: `KeyView.filled` only strokes for a positive width, and
        // `setKeyBorder(_:)` only repairs an exact zero.
        keyBorderWidth = keyBorder == nil
            ? storedBorderWidth
            : max(storedBorderWidth, Self.minimumKeyBorderWidth)
        cornerRadius = container.decodeIfReadable(Double.self, forKey: .cornerRadius) ?? fallback.cornerRadius
        let storedKeySpacing = container.decodeIfReadable(Double.self, forKey: .keySpacing) ?? fallback.keySpacing
        keySpacing = min(max(storedKeySpacing, 0), Double(KeyboardConstants.Layout.maxKeySpacing))
        mainLabel = container.decodeIfReadable(ThemeColor.self, forKey: .mainLabel) ?? fallback.mainLabel
        utilityLabel = container.decodeIfReadable(ThemeColor.self, forKey: .utilityLabel) ?? fallback.utilityLabel
        hintLetter = container.decodeIfReadable(ThemeColor.self, forKey: .hintLetter) ?? fallback.hintLetter
        hintSymbol = container.decodeIfReadable(ThemeColor.self, forKey: .hintSymbol) ?? fallback.hintSymbol
        hintIconProminent = container.decodeIfReadable(ThemeColor.self, forKey: .hintIconProminent)
            ?? fallback.hintIconProminent
        hintIconSubtle = container.decodeIfReadable(ThemeColor.self, forKey: .hintIconSubtle)
            ?? fallback.hintIconSubtle
        gestureTrail = container.decodeIfReadable(ThemeColor.self, forKey: .gestureTrail) ?? fallback.gestureTrail
    }
}

extension KeyedDecodingContainer {
    /// The value for `key`, or nil when the key is absent **or its value is
    /// unreadable**. `decodeIfPresent` only tolerates the first of those; in
    /// the theme model both have to degrade the same way, because a throw
    /// discards the whole theme (see `KeyboardThemeDefinition.init(from:)`).
    fileprivate func decodeIfReadable<Value: Decodable>(_ type: Value.Type, forKey key: Key) -> Value? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }
}

// MARK: - Pre-Rework Surface Keys

/// The surfaces as unreleased dev builds (M2/M3) persisted them: one
/// `ThemeFill` union per surface under `boardBackground` / `keyFill` /
/// `keyFillActive`, encoded as `{"type": "color", "color": …}` or
/// `{"type": "material"}`.
///
/// Read as a last-resort fallback before Classic. Ignoring these keys is not a
/// clean degradation: the label roles decode fine, so an old copy of Gold
/// would come back as gold labels on Classic's near-white key — about 2.2:1 —
/// and the next save would persist that. Deliberately absent from
/// `KeyboardThemeDefinition.CodingKeys`, so nothing ever writes the shape back.
/// Delete once no dev install predates the surface rework.
private struct LegacySurfaces {
    private enum CodingKeys: String, CodingKey {
        case boardBackground, keyFill, keyFillActive
    }

    private enum FillKeys: String, CodingKey {
        case type, color
    }

    /// One legacy fill: the color it carried, if any, and whether it asked for
    /// the material — which the rework turned into the `glass` surface style.
    private struct Fill {
        var isMaterial: Bool
        var color: ThemeColor?
    }

    private var board: Fill?
    private var key: Fill?
    private var keyActive: Fill?

    init(decoder: Decoder) {
        guard let container = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        board = Self.fill(in: container, forKey: .boardBackground)
        key = Self.fill(in: container, forKey: .keyFill)
        keyActive = Self.fill(in: container, forKey: .keyFillActive)
    }

    var boardSurface: BoardSurfaceStyle? {
        board.map { $0.isMaterial ? .glass : .color }
    }

    var boardColor: ThemeColor? {
        board?.color
    }

    var keySurface: KeySurfaceStyle? {
        key.map { $0.isMaterial ? .glass : .color }
    }

    var keyColor: ThemeColor? {
        key?.color
    }

    var keyColorActive: ThemeColor? {
        keyActive?.color
    }

    private static func fill(in container: KeyedDecodingContainer<CodingKeys>, forKey key: CodingKeys) -> Fill? {
        guard let fill = try? container.nestedContainer(keyedBy: FillKeys.self, forKey: key) else { return nil }
        return Fill(
            isMaterial: fill.decodeIfReadable(String.self, forKey: .type) == "material",
            color: fill.decodeIfReadable(ThemeColor.self, forKey: .color)
        )
    }
}
