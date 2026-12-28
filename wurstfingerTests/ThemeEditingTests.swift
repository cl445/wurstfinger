//
//  ThemeEditingTests.swift
//  WurstfingerTests
//
//  The editing rules the style screen and the theme editor are built on:
//  built-ins can be customized and restored, glass is a reversible per-surface
//  switch, and a duplicate only becomes real when it is saved.
//

import SwiftUI
import Testing
@testable import WurstfingerApp

// MARK: - Card affordances

struct ThemeCardActionTests {
    @Test func aBuiltInOffersRestoreOnlyOnceCustomized() {
        for original in BuiltInThemes.all {
            #expect(StyleSettingsView.cardActions(for: original) == [.edit, .duplicate])
            var customized = original
            customized.cornerRadius += 1
            #expect(StyleSettingsView.cardActions(for: customized) == [.edit, .duplicate, .restore])
        }
    }

    @Test func userThemeOffersEveryAction() {
        var theme = BuiltInThemes.darkGold
        theme.id = UUID().uuidString
        #expect(StyleSettingsView.cardActions(for: theme) == [.edit, .duplicate, .delete])
    }

    /// The menu is built by mapping over `cardActions(for:)`, so a case nobody
    /// hands out is a case with no route to it at all — which is how an action
    /// gets added to the enum and silently never appears.
    @Test func everyActionIsReachableFromSomeCard() {
        var userTheme = BuiltInThemes.classic
        userTheme.id = UUID().uuidString
        var customized = BuiltInThemes.classic
        customized.cornerRadius += 1
        let offered = Set(StyleSettingsView.cardActions(for: customized))
            .union(StyleSettingsView.cardActions(for: userTheme))
        #expect(offered == Set(ThemeCardAction.allCases))
    }
}

// MARK: - Glass switches

/// The editor's two glass toggles write nothing but the surface style, which
/// is what makes them losslessly reversible and lets the editor work without a
/// shadow copy of the palette.
///
/// These exercise `KeyboardThemeDefinition.setGlassKeys(_:)` /
/// `setGlassBoard(_:)` — the functions the editor's bindings call. A test that
/// re-implemented the assignment would pass no matter what the editor did.
struct ThemeGlassToggleTests {
    @Test func togglingGlassKeysKeepsTheKeyColors() {
        var theme = BuiltInThemes.darkGold
        theme.id = UUID().uuidString
        let original = theme

        theme.setGlassKeys(true)
        #expect(theme.keySurface == .glass)
        #expect(theme.keyColor == original.keyColor)
        #expect(theme.keyColorActive == original.keyColorActive)
        #expect(theme.boardColor == original.boardColor)

        theme.setGlassKeys(false)
        #expect(theme == original)
    }

    @Test func togglingGlassBackgroundKeepsTheBoardColor() {
        var theme = BuiltInThemes.darkGold
        theme.id = UUID().uuidString
        theme.setGlassBoard(false)
        let original = theme

        theme.setGlassBoard(true)
        #expect(theme.boardSurface == .glass)
        #expect(theme.boardColor == original.boardColor)
        #expect(theme.keyColor == original.keyColor)
        #expect(theme.keyColorActive == original.keyColorActive)

        theme.setGlassBoard(false)
        #expect(theme == original)
    }

    /// Each switch owns exactly one surface: turning glass on for the keys must
    /// not drag the board along, or the editor's two toggles would fight.
    @Test func eachGlassSwitchTouchesOnlyItsOwnSurface() {
        var theme = BuiltInThemes.darkGold
        theme.id = UUID().uuidString
        theme.setGlassBoard(false)

        theme.setGlassKeys(true)
        #expect(theme.boardSurface == .color)

        theme.setGlassKeys(false)
        theme.setGlassBoard(true)
        #expect(theme.keySurface == .color)
    }

    /// A copy of the glass built-in has to survive the same round trip, since
    /// its colors are the fallbacks the toggle restores.
    @Test func glassBuiltInCopySurvivesTheRoundTrip() {
        var theme = BuiltInThemes.liquidGlass
        theme.id = UUID().uuidString
        let original = theme

        theme.setGlassKeys(false)
        theme.setGlassBoard(false)
        #expect(!theme.resolved().hasGlassKeys)

        theme.setGlassKeys(true)
        theme.setGlassBoard(true)
        #expect(theme == original)
    }

    /// `BuiltInThemes` promises that switching either surface back to `.color`
    /// yields a *usable* keyboard, so the color fields are real fallbacks and
    /// not placeholders. Measured absolutely, in both appearances: comparing a
    /// built-in's colors to themselves would hold for an invisible palette too.
    ///
    /// Measured floor of the shipped palettes: opaque keys and boards
    /// throughout, key-vs-board 1.12:1 (Classic/Liquid Glass light), 1.23:1
    /// (dark) and 1.26:1 (Gold dark). A key edge is a shape cue, not text, so
    /// the bar is "visibly separate", far below a WCAG text ratio — but well
    /// above the 1.0 an invisible or board-colored key produces.
    @Test(arguments: [ColorScheme.light, .dark])
    func everyBuiltInStaysUsableWithBothSurfacesSetToColor(appearance: ColorScheme) throws {
        for builtIn in BuiltInThemes.all {
            var theme = builtIn
            theme.id = UUID().uuidString
            theme.setGlassKeys(false)
            theme.setGlassBoard(false)

            let key = try #require(ThemeContrast.components(of: theme.keyColor, in: appearance))
            let board = try #require(ThemeContrast.components(of: theme.boardColor, in: appearance))
            #expect(key.alpha >= 0.9, "\(builtIn.id) has near-transparent keys without glass")
            #expect(board.alpha >= 0.9, "\(builtIn.id) has a near-transparent board without glass")
            let ratio = ThemeContrast.ratio(of: key, over: board)
            #expect(ratio >= 1.1, "\(builtIn.id) keys disappear into their board (\(ratio):1)")
        }
    }
}

// MARK: - Duplicate → edit → save

struct ThemeEditingFlowTests {
    private func isolatedDefaults() throws -> UserDefaults {
        let name = "theme-editing-flow-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    /// Cancelling the editor must leave no orphaned "… Copy": the gallery's
    /// Duplicate action only opens an edit session, and nothing writes until
    /// Save. Exercises the gallery's own seam, not `ThemeStore.duplicate` — the
    /// latter takes no defaults and so could not fail this assertion.
    @Test func duplicatingOpensAnUnsavedEditSession() throws {
        let defaults = try isolatedDefaults()

        let session = StyleSettingsView.editSession(duplicating: BuiltInThemes.darkGold, defaults: defaults)

        #expect(session.isNewTheme)
        #expect(!session.theme.isBuiltIn)
        #expect(session.theme.keyColor == BuiltInThemes.darkGold.keyColor)
        // Nothing persisted, and not even an empty archive written.
        #expect(defaults.data(forKey: SettingsKey.userThemes.rawValue) == nil)
        #expect(ThemeStore.userThemes(defaults: defaults).isEmpty)
        #expect(ThemeStore.theme(id: session.theme.id, defaults: defaults) == nil)
    }

    /// The copy is named against what is already stored, so duplicating the
    /// same theme twice cannot produce two rows with one name.
    @Test func duplicatingTwiceYieldsDistinctNames() throws {
        let defaults = try isolatedDefaults()

        let first = StyleSettingsView.editSession(duplicating: BuiltInThemes.darkGold, defaults: defaults)
        ThemeStore.saveTheme(first.theme, defaults: defaults)
        let second = StyleSettingsView.editSession(duplicating: BuiltInThemes.darkGold, defaults: defaults)

        #expect(first.theme.name != second.theme.name)
        #expect(first.theme.id != second.theme.id)
    }

    @Test func savedNewThemeIsPersisted() throws {
        let defaults = try isolatedDefaults()
        let copy = ThemeStore.duplicate(BuiltInThemes.darkGold, existing: ThemeStore.userThemes(defaults: defaults))

        ThemeStore.saveTheme(copy, defaults: defaults)

        #expect(ThemeStore.userThemes(defaults: defaults).map(\.id) == [copy.id])
    }

    @Test func savingANewThemeSelectsIt() {
        let slots = StyleSettingsView.slots(
            afterSaving: "user-new",
            isNewTheme: true,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: false,
            previewAppearance: .light
        )
        #expect(slots.light == "user-new")
        // Saving follows the same rule as selecting: with the slots joined the
        // dark one is not written, so a stored dark assignment survives.
        #expect(slots.dark == BuiltInThemes.darkGold.id)
    }

    @Test func savingAnEditLeavesTheSelectionAlone() {
        let slots = StyleSettingsView.slots(
            afterSaving: "user-edited",
            isNewTheme: false,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: true,
            previewAppearance: .light
        )
        #expect(slots.light == BuiltInThemes.classic.id)
        #expect(slots.dark == BuiltInThemes.darkGold.id)
    }

    /// A new theme lands in the slot the gallery is editing, not in both, once
    /// the two slots are allowed to diverge.
    @Test func savingANewThemeWhileEditingDarkTouchesOnlyTheDarkSlot() {
        let slots = StyleSettingsView.slots(
            afterSaving: "user-new",
            isNewTheme: true,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: true,
            previewAppearance: .dark
        )
        #expect(slots.light == BuiltInThemes.classic.id)
        #expect(slots.dark == "user-new")
    }

    /// The mirror of the case above, and the one the light branch is actually
    /// exercised by: with Light=Classic, Dark=Gold and the segment on
    /// Light, saving must not drag the dark assignment along.
    @Test func savingANewThemeWhileEditingLightTouchesOnlyTheLightSlot() {
        let slots = StyleSettingsView.slots(
            afterSaving: "user-new",
            isNewTheme: true,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: true,
            previewAppearance: .light
        )
        #expect(slots.light == "user-new")
        #expect(slots.dark == BuiltInThemes.darkGold.id)
    }

    @Test func selectingWhileEditingLightTouchesOnlyTheLightSlot() {
        let slots = StyleSettingsView.slots(
            selecting: BuiltInThemes.liquidGlass.id,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: true,
            previewAppearance: .light
        )
        #expect(slots.light == BuiltInThemes.liquidGlass.id)
        #expect(slots.dark == BuiltInThemes.darkGold.id)
    }

    @Test func selectingWhileEditingDarkTouchesOnlyTheDarkSlot() {
        let slots = StyleSettingsView.slots(
            selecting: BuiltInThemes.liquidGlass.id,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: true,
            previewAppearance: .dark
        )
        #expect(slots.light == BuiltInThemes.classic.id)
        #expect(slots.dark == BuiltInThemes.liquidGlass.id)
    }

    /// While the slots share one selection, selecting writes the light slot
    /// only. Mirroring into the dark slot renders identically — the resolver
    /// ignores it in that state — but it destroys a stored dark assignment on a
    /// tap, which is the loss the toggle itself was already stopped from doing.
    @Test func selectingWhileTheSlotsShareOneSelectionLeavesTheDarkSlotAlone() {
        let slots = StyleSettingsView.slots(
            selecting: BuiltInThemes.liquidGlass.id,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: false,
            previewAppearance: .light
        )
        #expect(slots.light == BuiltInThemes.liquidGlass.id)
        #expect(slots.dark == BuiltInThemes.darkGold.id)
    }
}

// MARK: - The separate-dark-slot flag

/// The flag is semantic, not a shortcut for "both slots hold the same id":
/// while it is off the resolver ignores the dark slot, which is what lets the
/// dark assignment survive the toggle being switched off and on again.
struct SeparateDarkThemeTests {
    private func isolatedDefaults() throws -> UserDefaults {
        let name = "separate-dark-slot-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func darkSlotIsIgnoredWhileTheFlagIsOff() {
        let resolved = ThemeStore.theme(
            lightId: BuiltInThemes.classic.id,
            darkId: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: false,
            for: .dark
        )
        #expect(resolved.id == BuiltInThemes.classic.id)
    }

    @Test func darkSlotAppliesWhileTheFlagIsOn() {
        let resolved = ThemeStore.theme(
            lightId: BuiltInThemes.classic.id,
            darkId: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: true,
            for: .dark
        )
        #expect(resolved.id == BuiltInThemes.darkGold.id)
    }

    /// The regression: turning the toggle off used to overwrite the dark slot
    /// with the light id, so the user's dark theme was gone for good.
    @Test func darkAssignmentSurvivesARoundTripThroughTheToggle() throws {
        let defaults = try isolatedDefaults()
        defaults.set(BuiltInThemes.classic.id, forKey: SettingsKey.selectedThemeLight.rawValue)
        defaults.set(BuiltInThemes.darkGold.id, forKey: SettingsKey.selectedThemeDark.rawValue)
        defaults.set(true, forKey: SettingsKey.hasSeparateDarkTheme.rawValue)

        // Off: the keyboard renders the light slot in both appearances…
        defaults.set(false, forKey: SettingsKey.hasSeparateDarkTheme.rawValue)
        #expect(ThemeStore.selectedTheme(for: .dark, defaults: defaults).id == BuiltInThemes.classic.id)
        #expect(ThemeStore.selectedTheme(for: .light, defaults: defaults).id == BuiltInThemes.classic.id)

        // …and back on, the dark assignment is still there.
        defaults.set(true, forKey: SettingsKey.hasSeparateDarkTheme.rawValue)
        #expect(ThemeStore.selectedTheme(for: .dark, defaults: defaults).id == BuiltInThemes.darkGold.id)
        #expect(ThemeStore.selectedTheme(for: .light, defaults: defaults).id == BuiltInThemes.classic.id)
    }

    /// An unresolvable light slot still falls back to the default with the flag
    /// off — the guard must not skip the fallback along with the dark slot.
    @Test func deletedLightThemeFallsBackToTheDefaultWithTheFlagOff() {
        let resolved = ThemeStore.theme(
            lightId: "deleted-user-theme",
            darkId: BuiltInThemes.liquidGlass.id,
            hasSeparateDarkTheme: false,
            for: .light
        )
        #expect(resolved.id == BuiltInThemes.defaultTheme.id)
    }

    /// The invariant the light/dark segment rests on now that it is shown
    /// unconditionally: while the slots share one selection, *looking* at a
    /// theme in the dark must not change where the next tap writes. Without
    /// this, previewing dark would silently retarget the dark slot and the
    /// user's light theme would stop changing.
    @Test func previewingDarkWhileTheSlotsShareOneSelectionStillWritesTheLightSlot() {
        let slots = StyleSettingsView.slots(
            selecting: BuiltInThemes.liquidGlass.id,
            light: BuiltInThemes.classic.id,
            dark: BuiltInThemes.darkGold.id,
            hasSeparateDarkTheme: false,
            previewAppearance: .dark
        )
        #expect(slots.light == BuiltInThemes.liquidGlass.id)
        #expect(slots.dark == BuiltInThemes.darkGold.id)
    }

    /// Which row wears the checkmark, and which theme the preview and the
    /// editor open on.
    @Test func theActiveThemeIsTheEditedSlot() {
        let light = BuiltInThemes.classic.id
        let dark = BuiltInThemes.darkGold.id
        func active(_ hasSeparateDarkTheme: Bool, _ previewAppearance: ColorScheme) -> String {
            StyleSettingsView.activeThemeId(
                light: light,
                dark: dark,
                hasSeparateDarkTheme: hasSeparateDarkTheme,
                previewAppearance: previewAppearance,
                themes: BuiltInThemes.all
            )
        }
        #expect(active(true, .dark) == dark)
        #expect(active(true, .light) == light)
        // Joined, the dark slot is not what renders — showing it selected would
        // point at a theme the keyboard is not using.
        #expect(active(false, .dark) == light)
        #expect(active(false, .light) == light)
    }

    /// An assigned theme that is not in the list, because its stored entry no
    /// longer decodes, renders as the other slot's theme. The checkmark has to
    /// be on that one instead of on no card at all.
    @Test(arguments: [ColorScheme.light, .dark])
    func aMissingThemeShowsTheOtherSlotAsActive(appearance: ColorScheme) {
        let surviving = BuiltInThemes.darkGold.id
        let active = StyleSettingsView.activeThemeId(
            light: appearance == .light ? "missing" : surviving,
            dark: appearance == .dark ? "missing" : surviving,
            hasSeparateDarkTheme: true,
            previewAppearance: appearance,
            themes: BuiltInThemes.all
        )
        #expect(active == surviving)
    }
}

// MARK: - Miniature scaling

struct ThemeMiniatureTests {
    /// The keys come from a lookup that fails silently to an empty board, and
    /// a theme's hint colors are only visible on its card if hints of every
    /// kind are drawn: letters, symbols, and both icon weights.
    @Test func miniatureShowsHintsOfEveryColorRole() {
        #expect(GridSlot.allSlots.joined().allSatisfy { ThemeMiniature.keys[$0]?.bindings[.tap]?.label.isEmpty == false })

        let hints = ThemeMiniature.keys.keys.flatMap { ThemeMiniature.hintBindings(at: $0) }.map(\.binding)
        #expect(hints.contains { $0.label.first?.isLetter == true })
        #expect(hints.contains { $0.label.first?.isLetter == false })
        #expect(hints.contains { $0.action == .advanceToNextInputMode })
        #expect(hints.contains { $0.action == .copy })
        // Drawn only with several languages selected, so never on a card.
        #expect(!hints.contains { $0.action == .switchToNextLanguage })
    }

    /// Two copies that differ only in radius or border must not render as the
    /// same rounded rectangle on their cards.
    @Test func miniatureScalesRadiusAndBorderToItsKey() {
        let width: CGFloat = 160
        let keySide = ThemeMiniature.keySide(forBoardWidth: width)
        #expect(ThemeMiniature.miniatureRadius(forKeyRadius: 0, boardWidth: width) == 0)
        #expect(
            ThemeMiniature.miniatureRadius(forKeyRadius: 24, boardWidth: width)
                > ThemeMiniature.miniatureRadius(forKeyRadius: 8, boardWidth: width)
        )
        // 24 pt is the slider maximum; scaled it must stay under half the key,
        // or every rounded theme collapses into the same pill.
        #expect(ThemeMiniature.miniatureRadius(forKeyRadius: 24, boardWidth: width) < keySide / 2)
        // A hairline border stays visible instead of scaling into nothing.
        #expect(ThemeMiniature.miniatureBorderWidth(forKeyBorderWidth: 0.5, boardWidth: width) >= 0.5)
        #expect(
            ThemeMiniature.miniatureBorderWidth(forKeyBorderWidth: 4, boardWidth: width)
                > ThemeMiniature.miniatureBorderWidth(forKeyBorderWidth: 0.5, boardWidth: width)
        )
    }

    /// The keys plus the gaps plus the board inset have to add up to the width
    /// the card hands in, or the miniature either overflows its card or leaves
    /// a stripe of board along one edge. The gap follows the theme's spacing.
    @Test(arguments: [CGFloat(0), 1, 5, 10])
    func keysAndGapsFillTheBoardExactly(keySpacing: CGFloat) {
        for width in stride(from: CGFloat(56), through: 320, by: 8) {
            let drawn = ThemeMiniature.drawnGrid(forBoardWidth: width, keySpacing: keySpacing)
            let used = 2 * drawn.inset + CGFloat(ThemeMiniature.columns) * drawn.side
                + CGFloat(ThemeMiniature.columns - 1) * drawn.gap
            #expect(abs(used - width) < 0.001, "at \(width) pt the row spans \(used) pt")
            #expect(drawn.side > 0)
            #expect(drawn.inset > 0)
            #expect(abs(drawn.gap - width * ThemeMiniature.keyGapFraction * keySpacing / 5) < 0.001)
        }
    }
}

// MARK: - Key border

/// The border toggle is the editor's one *coupled* write: switching it on has
/// to bring a width with it. It lives on the model so the coupling is testable
/// — inline in the binding, deleting it broke nothing.
struct KeyBorderToggleTests {
    @Test func turningTheBorderOnGivesAThemeWithoutOneAVisibleWidth() {
        var theme = BuiltInThemes.classic
        theme.id = UUID().uuidString
        #expect(theme.keyBorder == nil)
        #expect(theme.keyBorderWidth == 0)

        theme.setKeyBorder(true)
        #expect(theme.keyBorder != nil)
        // `KeyView.filled` draws no border at width 0, and the width slider's
        // range starts here — a stored 0 sits outside it.
        #expect(theme.keyBorderWidth >= KeyboardThemeDefinition.minimumKeyBorderWidth)
    }

    @Test func turningTheBorderOffRemovesIt() {
        var theme = BuiltInThemes.darkGold
        theme.id = UUID().uuidString

        theme.setKeyBorder(false)
        #expect(theme.keyBorder == nil)
        // Only the border is switched off; nothing else in the theme moves.
        #expect(theme.keyColor == BuiltInThemes.darkGold.keyColor)
        #expect(theme.keyBorderWidth == BuiltInThemes.darkGold.keyBorderWidth)
    }

    @Test func turningTheBorderBackOnRestoresThePreviousColor() {
        var theme = BuiltInThemes.darkGold
        let original = theme.keyBorder
        theme.setKeyBorder(false)
        theme.setKeyBorder(true, previousColor: original)
        #expect(theme.keyBorder == original)
    }

    /// Merged while the border was off, the theme must not get a separately
    /// picked pair back through the remembered border color.
    @Test func aRestoredBorderFollowsTheMergeOfTheOtherColors() {
        let pair = ThemeColor.fixed(hex: "#FF0000").replacing(.blue, in: .dark)
        var theme = BuiltInThemes.liquidGlass
        theme.setKeyBorder(false)
        theme.setKeyBorder(true, previousColor: pair, mergedIn: .light)
        #expect(!theme.hasSeparateAppearanceColors)
        #expect(theme.keyBorder == pair.frozen(in: .light))

        theme.setKeyBorder(false)
        theme.setKeyBorder(true, previousColor: pair)
        #expect(theme.keyBorder == pair)
    }

    /// The default has to show on the keys it lands on, in both appearances.
    @Test(arguments: [ColorScheme.light, .dark])
    func theDefaultBorderFollowsTheAppearance(appearance: ColorScheme) throws {
        let border = try #require(KeyboardThemeDefinition.defaultKeyBorder.resolvedColor(in: appearance))
        var white: CGFloat = 0
        #expect(UIColor(border).getWhite(&white, alpha: nil))
        #expect(appearance == .dark ? white > 0.9 : white < 0.1)
    }

    @Test func turningTheBorderOnKeepsTheColorAndWidthTheThemeAlreadyHas() {
        var theme = BuiltInThemes.darkGold
        theme.id = UUID().uuidString
        theme.keyBorderWidth = 3

        theme.setKeyBorder(true)
        #expect(theme.keyBorder == BuiltInThemes.darkGold.keyBorder)
        // The width only gets a floor when there is none to keep.
        #expect(theme.keyBorderWidth == 3)
    }
}

// MARK: - Utility key colors

struct UtilityKeyColorToggleTests {
    @Test func theOwnColorStartsAsTheColorTheKeysShow() {
        var theme = BuiltInThemes.darkGold
        theme.setUtilityKeyColor(true)
        #expect(theme.utilityKeyColor == theme.keyColor)
        #expect(theme.resolved().keyColor(forKeyId: UtilitySlot.globe) == theme.resolved().keyColor)
    }

    /// An unreadable key color renders as Classic's. Copied as it is, it would
    /// take a second color picked later down with it on the next decode.
    @Test func theOwnColorNeverStartsUnreadable() throws {
        var theme = BuiltInThemes.classic
        theme.keyColor = .fixed(hex: "garbage")
        theme.setUtilityKeyColor(true)
        #expect(theme.utilityKeyColor == BuiltInThemes.classic.keyColor)

        theme.setUtilityKeyColorAlternate(true, previousColor: .fixed(hex: "#8A8D91"))
        let decoded = try JSONDecoder().decode(KeyboardThemeDefinition.self, from: JSONEncoder().encode(theme))
        #expect(decoded.utilityKeyColorAlternate == .fixed(hex: "#8A8D91"))
    }

    @Test func switchingTheOwnColorOffTakesTheSecondWithIt() {
        var theme = BuiltInThemes.darkGold
        theme.setUtilityKeyColor(true)
        theme.setUtilityKeyColorAlternate(true)
        #expect(theme.utilityKeyColorAlternate == theme.utilityKeyColor)

        theme.setUtilityKeyColor(false)
        #expect(theme == BuiltInThemes.darkGold)
    }

    @Test func thereIsNoSecondColorWithoutAFirst() {
        var theme = BuiltInThemes.darkGold
        theme.setUtilityKeyColorAlternate(true)
        #expect(theme.utilityKeyColorAlternate == nil)
    }

    @Test func switchingBackOnRestoresThePreviousColors() {
        let pair = ThemeColor.adaptive(light: "#FFFFFF", dark: "#000000")
        var theme = BuiltInThemes.classic
        theme.setUtilityKeyColor(true, previousColor: pair)
        theme.setUtilityKeyColorAlternate(true, previousColor: pair)
        #expect(theme.utilityKeyColor == pair)
        #expect(theme.utilityKeyColorAlternate == pair)

        theme.setUtilityKeyColor(false)
        theme.setUtilityKeyColor(true, previousColor: pair, mergedIn: .dark)
        theme.setUtilityKeyColorAlternate(true, previousColor: pair, mergedIn: .light)
        #expect(theme.utilityKeyColor == .fixed(hex: "#000000"))
        #expect(theme.utilityKeyColorAlternate == .fixed(hex: "#FFFFFF"))
    }
}

// MARK: - Color wells

/// The editor's wells seed from the appearance the theme is *destined for*,
/// because the setter freezes the pick as a fixed hex.
struct ThemeColorAppearanceTests {
    @Test func semanticColorsResolveDifferentlyPerAppearance() throws {
        let light = try #require(ThemeColor.semantic(.systemBackground).resolvedColor(in: .light))
        let dark = try #require(ThemeColor.semantic(.systemBackground).resolvedColor(in: .dark))
        #expect(HexColor.string(from: light) != HexColor.string(from: dark))
    }

    /// `.systemBackground` alone proves little: it is a bridged UIKit color to
    /// begin with, so it survives `UIColor(_:)` by construction. The roles the
    /// wells actually read are SwiftUI-native semantic colors carrying an
    /// opacity, where the bridge is documented best-effort and could flatten to
    /// the ambient trait — and if it did, a dark slot would be seeded, and then
    /// frozen, with light-mode values.
    @Test func semanticColorsWithOpacityStillResolvePerAppearance() throws {
        // The three the built-ins actually use: hint letter, hint symbol, trail.
        let roles: [ThemeColor] = [
            .semantic(.primary, opacity: 0.65),
            .semantic(.secondary, opacity: 0.55),
            .semantic(.primary, opacity: KeyboardConstants.GestureTrail.opacity),
        ]
        for color in roles {
            let light = try #require(ThemeContrast.components(of: color, in: .light))
            let dark = try #require(ThemeContrast.components(of: color, in: .dark))
            #expect(light.rgb != dark.rgb, "\(color) flattened to one value across appearances")
            // The opacity has to survive the bridge too, or an inverted but
            // opaque value would pass the inequality above.
            #expect(light.alpha < 1)
            #expect(abs(light.alpha - dark.alpha) < 0.01)
        }
    }

    /// One absolute pin, so a bridge that flattened *both* sides to the same
    /// ambient value could not pass by merely differing.
    @Test func primaryResolvesNearBlackInLightAndNearWhiteInDark() throws {
        let color = ThemeColor.semantic(.primary)
        let light = try #require(ThemeContrast.components(of: color, in: .light))
        let dark = try #require(ThemeContrast.components(of: color, in: .dark))
        #expect(ThemeContrast.luminance(of: light, over: light.rgb) < 0.05)
        #expect(ThemeContrast.luminance(of: dark, over: dark.rgb) > 0.9)
    }

    @Test func fixedColorsAreAppearanceIndependent() throws {
        let color = ThemeColor.fixed(hex: "#D1AA05")
        let light = try #require(color.resolvedColor(in: .light))
        let dark = try #require(color.resolvedColor(in: .dark))
        #expect(HexColor.string(from: light) == "#D1AA05")
        #expect(HexColor.string(from: dark) == "#D1AA05")
    }

    @Test func adaptiveColorsTakeTheirSideOfThePair() throws {
        let color = ThemeColor.adaptive(light: "#000000", dark: "#FFFFFF")
        let light = try #require(color.resolvedColor(in: .light))
        let dark = try #require(color.resolvedColor(in: .dark))
        #expect(HexColor.string(from: light) == "#000000")
        #expect(HexColor.string(from: dark) == "#FFFFFF")
    }
}

// MARK: - Editing One Appearance

struct ThemeColorReplacementTests {
    @Test(arguments: [ThemeColor.semantic(.primary), .adaptive(light: "#000000", dark: "#FFFFFF")])
    func aPickChangesOnlyTheEditedAppearance(original: ThemeColor) {
        let pick = HexColor.color(from: .init(rgb: 0xFFF3B0, alpha: 1))
        #expect(original.replacing(pick, in: .light) == .adaptive(light: "#FFF3B0", dark: "#FFFFFF"))
        #expect(original.replacing(pick, in: .dark) == .adaptive(light: "#000000", dark: "#FFF3B0"))
    }

    @Test func aFixedColorSplitsIntoTwoSides() {
        let pick = HexColor.color(from: .init(rgb: 0xFFF3B0, alpha: 1))
        let gold = ThemeColor.fixed(hex: "#D1AA05")
        #expect(gold.replacing(pick, in: .light) == .adaptive(light: "#FFF3B0", dark: "#D1AA05"))
        #expect(gold.replacing(pick, in: .dark) == .adaptive(light: "#D1AA05", dark: "#FFF3B0"))
    }

    @Test func pickingTheOtherSidesColorMakesItOneColorAgain() {
        let pick = HexColor.color(from: .init(rgb: 0xFFF3B0, alpha: 1))
        let pair = ThemeColor.adaptive(light: "#000000", dark: "#FFF3B0")
        #expect(pair.replacing(pick, in: .light) == .fixed(hex: "#FFF3B0"))
    }

    @Test func onlyPickedPairsCountAsSeparateColors() {
        #expect(!BuiltInThemes.classic.hasSeparateAppearanceColors)
        #expect(!BuiltInThemes.liquidGlass.hasSeparateAppearanceColors)
        #expect(BuiltInThemes.darkGold.hasSeparateAppearanceColors)
        var theme = BuiltInThemes.classic
        theme.keyBorder = .adaptive(light: "#000000", dark: "#FFFFFF")
        #expect(theme.hasSeparateAppearanceColors)
    }

    /// Switching the separation off and on again must not cost the colors of
    /// the appearance that was not on screen, nor undo a pick made meanwhile.
    @Test func mergingAndRestoringKeepsBothSidesAndLaterPicks() {
        var original = BuiltInThemes.classic
        original.keyColor = .adaptive(light: "#111111", dark: "#222222")
        original.mainLabel = .adaptive(light: "#333333", dark: "#444444")
        original.keyBorder = .adaptive(light: "#555555", dark: "#666666")

        var merged = original.mergingAppearanceColors(in: .dark)
        #expect(merged.keyColor == .fixed(hex: "#222222"))
        #expect(merged.keyBorder == .fixed(hex: "#666666"))
        #expect(merged.boardColor == original.boardColor)
        #expect(!merged.hasSeparateAppearanceColors)
        #expect(merged.restoringAppearanceColors(of: original, mergedIn: .dark) == original)

        merged.keyColor = .fixed(hex: "#777777")
        let restored = merged.restoringAppearanceColors(of: original, mergedIn: .dark)
        #expect(restored.keyColor == .fixed(hex: "#777777"))
        #expect(restored.mainLabel == original.mainLabel)
    }

    /// The editor keeps a switched-off color aside. It gets its other side back
    /// as well, while the role itself stays off.
    @Test func aColorSwitchedOffWhileMergedGetsBothSidesBack() {
        let pair = ThemeColor.adaptive(light: "#FFFFFF", dark: "#000000")
        var original = BuiltInThemes.classic
        original.utilityKeyColor = pair
        original.utilityKeyColorAlternate = pair

        var merged = original.mergingAppearanceColors(in: .dark)
        let switchedOff = merged.utilityKeyColor
        merged.setUtilityKeyColor(false)
        #expect(switchedOff?.restored(to: pair, mergedIn: .dark) == pair)

        let restored = merged.restoringAppearanceColors(of: original, mergedIn: .dark)
        #expect(restored.utilityKeyColor == nil)
        #expect(restored.utilityKeyColorAlternate == nil)
    }

    /// Switched on for the first time while merged, the utility key colors
    /// start as the merged key color and follow it back to both sides.
    @Test func colorsFirstSwitchedOnWhileMergedGetBothSides() {
        let pair = ThemeColor.adaptive(light: "#FFFFFF", dark: "#000000")
        var theme = BuiltInThemes.classic
        theme.keyColor = pair
        let original = theme.fillingSwitchedOffColors(
            keyBorder: nil, utilityKeyColor: nil, utilityKeyColorAlternate: nil
        )

        var merged = theme.mergingAppearanceColors(in: .light)
        merged.setUtilityKeyColor(true, mergedIn: .light)
        merged.setUtilityKeyColorAlternate(true, mergedIn: .light)
        #expect(merged.utilityKeyColor == .fixed(hex: "#FFFFFF"))

        let restored = merged.restoringAppearanceColors(of: original, mergedIn: .light)
        #expect(restored.utilityKeyColor == pair)
        #expect(restored.utilityKeyColorAlternate == pair)
        #expect(restored.keyBorder == nil)
    }

    /// Switched off before the merge and back on during it, a color comes back
    /// with both sides of the pair it had.
    @Test func colorsSwitchedBackOnWhileMergedGetBothSidesBack() {
        let border = ThemeColor.adaptive(light: "#111111", dark: "#222222")
        let first = ThemeColor.adaptive(light: "#333333", dark: "#444444")
        let second = ThemeColor.adaptive(light: "#555555", dark: "#666666")
        let theme = BuiltInThemes.classic
        let original = theme.fillingSwitchedOffColors(
            keyBorder: border, utilityKeyColor: first, utilityKeyColorAlternate: second
        )

        var merged = theme.mergingAppearanceColors(in: .dark)
        merged.setKeyBorder(true, previousColor: border, mergedIn: .dark)
        merged.setUtilityKeyColor(true, previousColor: first, mergedIn: .dark)
        merged.setUtilityKeyColorAlternate(true, previousColor: second, mergedIn: .dark)

        let restored = merged.restoringAppearanceColors(of: original, mergedIn: .dark)
        #expect(restored.keyBorder == border)
        #expect(restored.utilityKeyColor == first)
        #expect(restored.utilityKeyColorAlternate == second)
    }

    @Test func aColorPickedWhileMergedStaysAsPicked() {
        let pair = ThemeColor.adaptive(light: "#FFFFFF", dark: "#000000")
        let picked = ThemeColor.fixed(hex: "#777777")
        #expect(picked.restored(to: pair, mergedIn: .dark) == picked)
        #expect(picked.restored(to: nil, mergedIn: .dark) == picked)
    }

    @Test func freezingPinsEveryRoleToOneAppearance() {
        let theme = BuiltInThemes.liquidGlass
        let frozen = theme.frozen(in: .dark)
        #expect(frozen.boardColor == .fixed(hex: "#000000"))
        #expect(frozen.mainLabel == .fixed(hex: "#FFFFFF"))
        #expect(frozen.keySurface == .glass)
        #expect(frozen.frozen(in: .light) == frozen)
    }
}

struct EditingAppearanceTests {
    private func appearance(
        for id: String,
        dark: String?,
        isSeparate: Bool = true,
        preview: ColorScheme? = nil
    ) -> ColorScheme? {
        var mine = BuiltInThemes.darkGold
        mine.id = "mine"
        return StyleSettingsView.editingAppearance(
            for: id,
            light: "classic",
            dark: dark,
            hasSeparateDarkTheme: isSeparate,
            previewAppearance: preview,
            themes: BuiltInThemes.all + [mine]
        )
    }

    @Test func aThemeUsedInOneAppearanceOpensInIt() {
        #expect(appearance(for: "mine", dark: "mine", preview: .light) == .dark)
        #expect(appearance(for: "classic", dark: "mine", preview: .dark) == .light)
    }

    @Test func anythingAmbiguousFollowsTheGallery() {
        #expect(appearance(for: "classic", dark: nil, preview: .dark) == .dark)
        #expect(appearance(for: "unused", dark: "mine") == nil)
        #expect(appearance(for: "mine", dark: "mine", isSeparate: false, preview: .light) == .light)
    }
}

struct SelectedThemesDescriptionTests {
    private func description(dark: String?, isSeparate: Bool) -> String {
        var theme = BuiltInThemes.classic
        theme.id = "mine"
        theme.name = "Renamed"
        return SettingsView.selectedThemesDescription(
            lightId: "mine",
            darkId: dark,
            hasSeparateDarkTheme: isSeparate,
            userThemes: [theme]
        )
    }

    @Test func bothNamesShowOnlyWhenTheyDiffer() {
        let darkGold = BuiltInThemes.darkGold
        #expect(description(dark: darkGold.id, isSeparate: true) == "Renamed · \(darkGold.displayName)")
        #expect(description(dark: darkGold.id, isSeparate: false) == "Renamed")
        #expect(description(dark: nil, isSeparate: true) == "Renamed")
        // A theme that is gone: the keyboard renders the light one instead.
        #expect(description(dark: "gone", isSeparate: true) == "Renamed")
    }
}
