//
//  KeyboardSettings.swift
//  Wurstfinger
//
//  Extracted from KeyboardViewModel to reduce code duplication
//  and improve separation of concerns.
//

import Combine
import CoreGraphics
import Foundation

// MARK: - Settings Keys

/// Centralized storage for all UserDefaults keys used by the keyboard.
/// Using an enum prevents typos and makes refactoring easier.
/// The rawValues are persisted storage keys. A case name may be brought in
/// line with the glossary, but only together with an explicit rawValue that
/// keeps the string already on disk — renaming a case that relies on the
/// implicit rawValue silently resets that setting on every installed device.
enum SettingsKey: String, CaseIterable {
    case hapticIntensityTap
    case hapticIntensityDrag
    /// Legacy master toggle — only read to migrate an explicit "off" into
    /// intensity 0, then removed.
    case hapticEnabled
    case utilityColumnLeading
    case keyAspectRatio
    /// Gap between the drawn keys in points.
    case keySpacing
    /// Legacy fraction-of-screen-width size. Read once to migrate into
    /// `keyboardWidthPoints`; the stored value is kept for downgrade safety
    /// but no longer consulted afterwards.
    case keyboardScale
    /// Keyboard width wish in points (density- and orientation-independent).
    case keyboardWidthPoints
    case keyboardHorizontalPosition
    case numpadStyle
    /// Types the digits 0–9 on layouts whose script has native digits.
    /// Off by default: those layouts keep typing their own digits.
    case areWesternDigitsEnabled
    case selectedLanguageId
    case enabledLanguageIds
    case pinnedLanguageId
    case autoCapitalizeEnabled
    case expertModeEnabled
    /// Legacy style selection — only read by `ThemeStore.migrateIfNeeded`,
    /// then removed.
    case keyboardStyle
    case selectedThemeLight
    case selectedThemeDark
    /// The theme the extension settled on while none was assigned, see
    /// `ThemeStore.recordUnassignedTheme(defaults:)`.
    case unassignedTheme
    /// Raw archive bytes `ThemeStore` set aside because it could not decode
    /// them, so a save never destroys the only copy.
    case userThemesBackup
    /// Whether the user assigns a separate theme for dark mode. Read by the
    /// resolver (`ThemeStore.theme(lightId:darkId:hasSeparateDarkTheme:for:)`),
    /// not just by the settings screen: with the flag off the dark slot is
    /// ignored rather than overwritten, so turning the toggle off and on again
    /// gives the user their dark assignment back.
    case hasSeparateDarkTheme
    case userThemes
    case keyboardFullAccess
    /// Seconds since 1970 at which the extension last reported that it has
    /// Full Access (see `FullAccessStatus`).
    case keyboardFullAccessConfirmedAt
    case cursorMovementStyle
    /// The three label-visibility flags and the legacy long-press flag below carry
    /// an explicit rawValue: the case name reads as an assertion, while the
    /// string stays the one every installed device already has the setting
    /// written under. The strings are the persisted keys and must not change.
    case areLetterLabelsHidden = "hideLetters"
    case areStandardSymbolLabelsHidden = "hideStandardSymbols"
    case areExtraSymbolLabelsHidden = "hideExtraSymbols"
    /// What holding a letter key types, as a `LongPressType` rawValue. Unset
    /// until the user picks a value; until then the legacy flag below decides.
    case longPressType
    /// Legacy on/off predecessor of `longPressType`: holding a letter key
    /// types its digit. Only read, as the fallback for an installation that
    /// has not touched the newer setting yet.
    case isLongPressDigitEnabled = "longPressNumbersEnabled"
    /// Typing a second consecutive space inserts a period followed by a
    /// space (the iOS "." Shortcut), when the character before the pending
    /// space is a letter or digit.
    case doubleSpacePeriodEnabled
    /// Circling the clipboard key cuts the text around the cursor.
    /// Opt-in: the action is destructive and unaided by undo, so it stays off
    /// until asked for rather than surprising anyone who circles the key.
    case cutAllEnabled
    /// Draws a fading trail under the finger while it swipes.
    /// Opt-in: it is a learning and demonstration aid, and continuous
    /// redrawing costs battery, so experienced users are not made to pay for
    /// it. Off also keeps the keyboard visually identical to before.
    case gestureTrailEnabled
    /// Master toggle for the learned touch-offset correction feature (default off).
    /// See `docs/touch-offset-correction.md` §6.1.
    case isTouchOffsetEnabled
    /// User-declared hand posture (`PostureClass.rawValue`) that selects the
    /// active learning regime. Explicit choice, not auto-detected; default
    /// `oneThumbRight`. See §3.1/§6.3.
    case touchOffsetPosture
    /// Toggle for the learned swipe-sector bias correction (default off).
    /// See `docs/touch-offset-correction.md` §14.
    case isSwipeBiasEnabled
}

// MARK: - Haptic Settings

/// Encapsulates all haptic-related settings with built-in persistence.
/// Eliminates duplicate didSet handlers by using a unified approach.
final class HapticSettings: ObservableObject {
    /// Default intensity values (0.0 - 1.0). Both map to a discrete
    /// `HapticIntensityLevel`; level `.off` (intensity 0) disables the
    /// respective feedback, so there is no separate master switch.
    /// Defaults mirror the iOS system keyboard's subtle feel: a soft tap
    /// per keystroke, detent ticks for drags.
    static let defaultTapIntensity: CGFloat = HapticIntensityLevel.soft.storedIntensity
    static let defaultDragIntensity: CGFloat = HapticIntensityLevel.tick.storedIntensity

    private let defaults: UserDefaults
    private let shouldPersist: Bool
    /// True while `reload()` assigns values that come from the store.
    private var isReloading = false

    @Published var tapIntensity: CGFloat {
        didSet {
            let clamped = Self.clamp(tapIntensity)
            if clamped != tapIntensity {
                tapIntensity = clamped
                return
            }
            persistIfNeeded(Double(clamped), forKey: .hapticIntensityTap)
        }
    }

    @Published var dragIntensity: CGFloat {
        didSet {
            let clamped = Self.clamp(dragIntensity)
            if clamped != dragIntensity {
                dragIntensity = clamped
                return
            }
            persistIfNeeded(Double(clamped), forKey: .hapticIntensityDrag)
        }
    }

    init(defaults: UserDefaults = SharedDefaults.store, shouldPersist: Bool = true) {
        self.defaults = defaults
        self.shouldPersist = shouldPersist

        // Load values with clamping
        tapIntensity = Self.loadIntensity(from: defaults, key: .hapticIntensityTap, default: Self.defaultTapIntensity)
        dragIntensity = Self.loadIntensity(from: defaults, key: .hapticIntensityDrag, default: Self.defaultDragIntensity)

        // Migrate the removed master toggle: an explicit "off" becomes level
        // `.off` on both sliders, so users who had haptics disabled stay
        // silent after the update.
        if defaults.object(forKey: SettingsKey.hapticEnabled.rawValue) as? Bool == false {
            tapIntensity = 0
            dragIntensity = 0
            if shouldPersist {
                defaults.set(0.0, forKey: SettingsKey.hapticIntensityTap.rawValue)
                defaults.set(0.0, forKey: SettingsKey.hapticIntensityDrag.rawValue)
            }
        }
        if shouldPersist {
            defaults.removeObject(forKey: SettingsKey.hapticEnabled.rawValue)
        }
    }

    /// Reload settings from UserDefaults (e.g., after changes from host app).
    /// Never writes to the store: the app may save a newer value meanwhile.
    func reload() {
        isReloading = true
        defer { isReloading = false }

        let newTap = Self.loadIntensity(from: defaults, key: .hapticIntensityTap, default: Self.defaultTapIntensity)
        if abs(tapIntensity - newTap) > 0.0001 { tapIntensity = newTap }

        let newDrag = Self.loadIntensity(from: defaults, key: .hapticIntensityDrag, default: Self.defaultDragIntensity)
        if abs(dragIntensity - newDrag) > 0.0001 { dragIntensity = newDrag }
    }

    /// Returns the intensity for a given haptic event type
    func intensity(for event: KeyboardHapticEvent) -> CGFloat {
        switch event {
        case .tap, .stateChange: tapIntensity
        case .drag: dragIntensity
        }
    }

    // MARK: - Private Helpers

    private static func loadIntensity(from defaults: UserDefaults, key: SettingsKey, default defaultValue: CGFloat) -> CGFloat {
        guard let stored = defaults.object(forKey: key.rawValue) as? NSNumber else {
            return defaultValue
        }
        return clamp(CGFloat(stored.doubleValue))
    }

    private static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), 1)
    }

    private func persistIfNeeded(_ value: some Any, forKey key: SettingsKey) {
        guard shouldPersist, !isReloading else { return }
        defaults.set(value, forKey: key.rawValue)
    }
}

// MARK: - Layout Settings

/// Encapsulates keyboard layout settings (position, scale, aspect ratio).
final class LayoutSettings: ObservableObject {
    private let defaults: UserDefaults
    private let shouldPersist: Bool
    /// True while `reload()` assigns values that come from the store.
    private var isReloading = false

    @Published var utilityColumnLeading: Bool {
        didSet { persistIfNeeded(utilityColumnLeading, forKey: .utilityColumnLeading) }
    }

    /// Key aspect ratio (width/height). Range: 1.0 (square) to 1.62 (golden ratio)
    @Published var keyAspectRatio: Double {
        didSet {
            let clamped = Self.clampAspectRatio(keyAspectRatio)
            if clamped != keyAspectRatio {
                keyAspectRatio = clamped
                return
            }
            persistIfNeeded(clamped, forKey: .keyAspectRatio)
        }
    }

    /// Wish for the gap between the drawn keys in points. Range: 0 to 10. A
    /// small keyboard renders less, see `KeyboardLayoutMetrics.maxKeySpacing`.
    @Published var keySpacing: Double {
        didSet {
            let clamped = Self.clampKeySpacing(keySpacing)
            if clamped != keySpacing {
                keySpacing = clamped
                return
            }
            persistIfNeeded(clamped, forKey: .keySpacing)
        }
    }

    /// Keyboard width wish in points. Range: 90 to 600.
    ///
    /// This is the *wish*: what the user asked for, independent of device
    /// and orientation. The rendered *result* may be smaller (fit-clamped by
    /// `KeyboardLayoutMetrics.resolve`), but the clamp is never written back.
    @Published var keyboardWidth: Double {
        didSet {
            let clamped = Self.clampWidth(keyboardWidth)
            if clamped != keyboardWidth {
                keyboardWidth = clamped
                return
            }
            persistIfNeeded(clamped, forKey: .keyboardWidthPoints)
        }
    }

    /// Horizontal position (0.0 = left, 0.5 = center, 1.0 = right)
    @Published var keyboardHorizontalPosition: Double {
        didSet {
            let clamped = Self.clampPosition(keyboardHorizontalPosition)
            if clamped != keyboardHorizontalPosition {
                keyboardHorizontalPosition = clamped
                return
            }
            persistIfNeeded(clamped, forKey: .keyboardHorizontalPosition)
        }
    }

    init(defaults: UserDefaults = SharedDefaults.store, shouldPersist: Bool = true) {
        self.defaults = defaults
        self.shouldPersist = shouldPersist

        utilityColumnLeading = defaults.object(forKey: SettingsKey.utilityColumnLeading.rawValue) as? Bool ?? false

        let savedRatio = defaults.object(forKey: SettingsKey.keyAspectRatio.rawValue) as? Double
            ?? DeviceLayout.defaultKeyAspectRatio
        keyAspectRatio = Self.clampAspectRatio(savedRatio)

        keySpacing = Self.loadKeySpacing(from: defaults)

        keyboardWidth = Self.loadWishWidth(from: defaults, shouldPersist: shouldPersist)

        let savedPosition = defaults.object(forKey: SettingsKey.keyboardHorizontalPosition.rawValue) as? Double
            ?? DeviceLayout.defaultKeyboardPosition
        keyboardHorizontalPosition = Self.clampPosition(savedPosition)
    }

    /// Reload settings from UserDefaults. Writes nothing back, since the app may
    /// save a newer value meanwhile. The one exception is the one-time legacy
    /// width migration in `loadWishWidth`.
    func reload() {
        isReloading = true
        defer { isReloading = false }

        let newUtility = defaults.object(forKey: SettingsKey.utilityColumnLeading.rawValue) as? Bool ?? false
        if utilityColumnLeading != newUtility { utilityColumnLeading = newUtility }

        let savedRatio = defaults.object(forKey: SettingsKey.keyAspectRatio.rawValue) as? Double
            ?? DeviceLayout.defaultKeyAspectRatio
        let newRatio = Self.clampAspectRatio(savedRatio)
        if keyAspectRatio != newRatio { keyAspectRatio = newRatio }

        let newSpacing = Self.loadKeySpacing(from: defaults)
        if keySpacing != newSpacing { keySpacing = newSpacing }

        let newWidth = Self.loadWishWidth(from: defaults, shouldPersist: shouldPersist)
        if keyboardWidth != newWidth { keyboardWidth = newWidth }

        let savedPosition = defaults.object(forKey: SettingsKey.keyboardHorizontalPosition.rawValue) as? Double
            ?? DeviceLayout.defaultKeyboardPosition
        let newPosition = Self.clampPosition(savedPosition)
        if keyboardHorizontalPosition != newPosition { keyboardHorizontalPosition = newPosition }
    }

    // MARK: - Layout Metrics

    /// Resolves the persisted wish (width, aspect ratio, key spacing) into concrete
    /// metrics for a render context. Pure: fit-clamps shrink the result but
    /// never write back to the store.
    func resolveMetrics(
        columns: Int,
        rows: Int = KeyboardConstants.KeyDimensions.totalRows,
        availableWidth: CGFloat,
        screenHeight: CGFloat
    ) -> KeyboardLayoutMetrics {
        KeyboardLayoutMetrics.resolve(
            wishWidth: keyboardWidth,
            aspectRatio: keyAspectRatio,
            columns: columns,
            rows: rows,
            availableWidth: availableWidth,
            screenHeight: screenHeight,
            keySpacing: keySpacing
        )
    }

    // MARK: - Migration

    /// Performs the one-time legacy `keyboardScale` → `keyboardWidthPoints`
    /// migration without constructing a settings instance. The host app calls
    /// this at launch **before** registering defaults (a registered width
    /// would make the key appear present and mask a pending migration); the
    /// extension migrates in `init`/`reload`.
    static func migrateLegacyScaleIfNeeded(in defaults: UserDefaults) {
        _ = loadWishWidth(from: defaults, shouldPersist: true)
    }

    /// Loads the wish width, migrating a legacy `keyboardScale` exactly once.
    ///
    /// - A stored `keyboardWidthPoints` always wins (clamped on load).
    /// - Otherwise a user-persisted legacy scale (fraction of screen width)
    ///   is converted against the orientation-stable shortest screen side —
    ///   on iPhone this preserves the rendered width existing users see —
    ///   and persisted once. The legacy key stays in the store for downgrade
    ///   safety; it is simply no longer read afterwards.
    /// - With neither present, the device-class default applies and is NOT
    ///   persisted (fallback only, like the other layout defaults).
    private static func loadWishWidth(from defaults: UserDefaults, shouldPersist: Bool) -> Double {
        if let stored = defaults.object(forKey: SettingsKey.keyboardWidthPoints.rawValue) as? Double {
            return clampWidth(stored)
        }
        if let legacyScale = defaults.object(forKey: SettingsKey.keyboardScale.rawValue) as? Double {
            let bounds = DeviceLayout.screenBounds
            let shortestSide = min(bounds.width, bounds.height)
            let clampedScale = min(1.0, max(0.25, legacyScale))
            let width = clampWidth(clampedScale * shortestSide)
            if shouldPersist {
                defaults.set(width, forKey: SettingsKey.keyboardWidthPoints.rawValue)
            }
            return width
        }
        return DeviceLayout.defaultKeyboardWidth
    }

    // MARK: - Private Helpers

    /// Aspect ratio range: 1.0 (square) to 1.62 (golden ratio)
    private static func clampAspectRatio(_ value: Double) -> Double {
        min(1.62, max(1.0, value))
    }

    private static func loadKeySpacing(from defaults: UserDefaults) -> Double {
        let saved = defaults.object(forKey: SettingsKey.keySpacing.rawValue) as? Double
        return clampKeySpacing(saved ?? DeviceLayout.defaultKeySpacing)
    }

    /// A stored value that is not a number falls back to the default instead of
    /// reaching the geometry.
    private static func clampKeySpacing(_ value: Double) -> Double {
        guard value.isFinite else { return DeviceLayout.defaultKeySpacing }
        return min(KeyboardConstants.Layout.maxKeySpacing, max(0, value))
    }

    /// Wish-width range in points: 90 (below the old 0.25×iPhone-mini
    /// minimum) to 600 (beyond any full iPhone width, room for iPad tuning).
    private static func clampWidth(_ value: Double) -> Double {
        min(600, max(90, value))
    }

    /// Position range: 0.0 (left) to 1.0 (right)
    private static func clampPosition(_ value: Double) -> Double {
        min(1.0, max(0.0, value))
    }

    private func persistIfNeeded(_ value: some Any, forKey key: SettingsKey) {
        guard shouldPersist, !isReloading else { return }
        defaults.set(value, forKey: key.rawValue)
    }
}

// MARK: - Numpad Type

enum NumpadType: String, CaseIterable {
    case phone // 1-2-3 / 4-5-6 / 7-8-9 (default, like phone keypad)
    case classic // 7-8-9 / 4-5-6 / 1-2-3 (like calculator)
}

// MARK: - Cursor Movement Type

/// Space bar cursor movement type
enum CursorMovementType: String, CaseIterable {
    case continuous // Joystick-style: drag distance controls cursor position
    case discrete // MessagEase-style: one swipe = one character, return-swipe = one word
}

// MARK: - Long Press

/// What holding a letter key types.
enum LongPressType: String, CaseIterable {
    case off // Holding does nothing extra: the release types the letter
    case digit // The digit the key carries in numeric mode
    case uppercase // The center letter as a capital

    /// Resolves the effective type from what is on disk. An explicit choice
    /// wins; without one, the legacy flag carries an existing user's setting
    /// over without a migration that both processes would have to coordinate.
    static func effective(stored: LongPressType?, isLegacyDigitEnabled: Bool) -> LongPressType {
        stored ?? (isLegacyDigitEnabled ? .digit : .off)
    }
}
