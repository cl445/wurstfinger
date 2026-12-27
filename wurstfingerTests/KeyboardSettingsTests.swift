//
//  KeyboardSettingsTests.swift
//  wurstfingerTests
//
//  Tests for HapticSettings and LayoutSettings classes
//

import Foundation
import Testing
@testable import WurstfingerApp

struct HapticSettingsTests {
    // Helper to create isolated UserDefaults for testing
    private func makeTestDefaults() -> UserDefaults {
        InMemoryUserDefaults()
    }

    // MARK: - Initialization Tests

    @Test func initWithDefaultValues() {
        let defaults = makeTestDefaults()
        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        #expect(settings.tapIntensity == HapticSettings.defaultTapIntensity)
        #expect(settings.dragIntensity == HapticSettings.defaultDragIntensity)
    }

    @Test func initLoadsPersistedValues() {
        let defaults = makeTestDefaults()

        // Pre-populate UserDefaults
        defaults.set(0.3, forKey: SettingsKey.hapticIntensityTap.rawValue)
        defaults.set(0.9, forKey: SettingsKey.hapticIntensityDrag.rawValue)

        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        #expect(abs(settings.tapIntensity - 0.3) < 0.01)
        #expect(abs(settings.dragIntensity - 0.9) < 0.01)
    }

    // MARK: - Legacy Master Toggle Migration

    @Test func legacyDisabledToggleMigratesToOffLevels() {
        let defaults = makeTestDefaults()
        defaults.set(false, forKey: SettingsKey.hapticEnabled.rawValue)
        defaults.set(0.5, forKey: SettingsKey.hapticIntensityTap.rawValue)
        defaults.set(0.9, forKey: SettingsKey.hapticIntensityDrag.rawValue)

        let settings = HapticSettings(defaults: defaults, shouldPersist: true)

        #expect(settings.tapIntensity == 0)
        #expect(settings.dragIntensity == 0)
        #expect(defaults.double(forKey: SettingsKey.hapticIntensityTap.rawValue) == 0)
        #expect(defaults.object(forKey: SettingsKey.hapticEnabled.rawValue) == nil)
    }

    @Test func legacyEnabledToggleKeepsIntensities() {
        let defaults = makeTestDefaults()
        defaults.set(true, forKey: SettingsKey.hapticEnabled.rawValue)
        defaults.set(0.5, forKey: SettingsKey.hapticIntensityTap.rawValue)

        let settings = HapticSettings(defaults: defaults, shouldPersist: true)

        #expect(abs(settings.tapIntensity - 0.5) < 0.01)
        #expect(defaults.object(forKey: SettingsKey.hapticEnabled.rawValue) == nil)
    }

    @Test func migrationDoesNotPersistWhenPersistenceDisabled() {
        let defaults = makeTestDefaults()
        defaults.set(false, forKey: SettingsKey.hapticEnabled.rawValue)

        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        #expect(settings.tapIntensity == 0)
        #expect(defaults.object(forKey: SettingsKey.hapticEnabled.rawValue) != nil)
    }

    // MARK: - Clamping Tests

    @Test func intensityClampedToValidRange() {
        let defaults = makeTestDefaults()
        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        settings.tapIntensity = 1.5 // above max
        #expect(settings.tapIntensity == 1.0)

        settings.tapIntensity = -0.5 // below min
        #expect(settings.tapIntensity == 0.0)

        settings.tapIntensity = 0.5 // valid
        #expect(settings.tapIntensity == 0.5)
    }

    // MARK: - Persistence Tests

    @Test func changesPersistToUserDefaults() {
        let defaults = makeTestDefaults()
        let settings = HapticSettings(defaults: defaults, shouldPersist: true)

        settings.tapIntensity = 0.7

        // Verify persisted
        let savedIntensity = defaults.double(forKey: SettingsKey.hapticIntensityTap.rawValue)

        #expect(abs(savedIntensity - 0.7) < 0.01)
    }

    @Test func changesNotPersistedWhenDisabled() {
        let defaults = makeTestDefaults()
        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        settings.tapIntensity = 0.8

        // Should not be persisted
        let savedIntensity = defaults.object(forKey: SettingsKey.hapticIntensityTap.rawValue)
        #expect(savedIntensity == nil)
    }

    // MARK: - Reload Tests

    @Test func reloadUpdatesFromUserDefaults() {
        let defaults = makeTestDefaults()
        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        // Externally change UserDefaults
        defaults.set(0.2, forKey: SettingsKey.hapticIntensityTap.rawValue)

        settings.reload()

        #expect(abs(settings.tapIntensity - 0.2) < 0.01)
    }

    @Test func reloadLeavesTheStoreUntouched() {
        let defaults = makeTestDefaults()
        let settings = HapticSettings(defaults: defaults, shouldPersist: true)
        settings.tapIntensity = 0.3
        settings.dragIntensity = 0.3

        // One value out of range, one missing: the reload changes both
        // properties, and writing either back would show up in the store.
        defaults.set(5.0, forKey: SettingsKey.hapticIntensityTap.rawValue)
        defaults.removeObject(forKey: SettingsKey.hapticIntensityDrag.rawValue)
        settings.reload()

        #expect(settings.tapIntensity == 1)
        #expect(settings.dragIntensity == HapticSettings.defaultDragIntensity)
        #expect(defaults.object(forKey: SettingsKey.hapticIntensityTap.rawValue) as? Double == 5)
        #expect(defaults.object(forKey: SettingsKey.hapticIntensityDrag.rawValue) == nil)

        settings.tapIntensity = 0.4
        #expect(defaults.object(forKey: SettingsKey.hapticIntensityTap.rawValue) as? Double == 0.4)
    }

    // MARK: - Non-numeric Defaults Safety Tests

    @Test func nonNumericDefaultsFallBackToDefaults() {
        let defaults = makeTestDefaults()

        // Store non-numeric values that could corrupt settings
        defaults.set("not_a_number", forKey: SettingsKey.hapticIntensityTap.rawValue)

        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        // Should fall back to defaults, not use 0.0
        #expect(settings.tapIntensity == HapticSettings.defaultTapIntensity)
    }

    @Test func missingDefaultsFallBackCorrectly() {
        let defaults = makeTestDefaults()
        // Don't set any values — all should be defaults
        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        #expect(settings.tapIntensity == HapticSettings.defaultTapIntensity)
        #expect(settings.dragIntensity == HapticSettings.defaultDragIntensity)
    }

    // MARK: - Intensity For Event Tests

    @Test func intensityForEventReturnsCorrectValue() {
        let defaults = makeTestDefaults()
        let settings = HapticSettings(defaults: defaults, shouldPersist: false)

        settings.tapIntensity = 0.3
        settings.dragIntensity = 0.9

        #expect(settings.intensity(for: .tap) == 0.3)
        #expect(settings.intensity(for: .drag) == 0.9)
    }
}

struct LayoutSettingsTests {
    private func makeTestDefaults() -> UserDefaults {
        InMemoryUserDefaults()
    }

    // MARK: - Initialization Tests

    @Test func initWithDefaultValues() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        #expect(settings.utilityColumnLeading == false)
        // The width default is a device-class constant, deliberately not
        // derived from (orientation-dependent) screen bounds.
        #expect(settings.keyboardWidth == DeviceLayout.defaultKeyboardWidth)
    }

    @Test func initLoadsPersistedValues() {
        let defaults = makeTestDefaults()

        defaults.set(true, forKey: SettingsKey.utilityColumnLeading.rawValue)
        defaults.set(1.3, forKey: SettingsKey.keyAspectRatio.rawValue)
        defaults.set(300.0, forKey: SettingsKey.keyboardWidthPoints.rawValue)
        defaults.set(0.25, forKey: SettingsKey.keyboardHorizontalPosition.rawValue)

        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        #expect(settings.utilityColumnLeading == true)
        #expect(abs(settings.keyAspectRatio - 1.3) < 0.01)
        #expect(abs(settings.keyboardWidth - 300.0) < 0.01)
        #expect(abs(settings.keyboardHorizontalPosition - 0.25) < 0.01)
    }

    // MARK: - Clamping Tests

    @Test func aspectRatioClampedToValidRange() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        settings.keyAspectRatio = 2.0 // above max (1.62)
        #expect(settings.keyAspectRatio == 1.62)

        settings.keyAspectRatio = 0.5 // below min (1.0)
        #expect(settings.keyAspectRatio == 1.0)
    }

    @Test func keySpacingIsLoadedClampedAndPersisted() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: true)
        #expect(settings.keySpacing == DeviceLayout.defaultKeySpacing)

        settings.keySpacing = 40
        #expect(settings.keySpacing == 10)
        settings.keySpacing = -3
        #expect(settings.keySpacing == 0)
        #expect(defaults.object(forKey: "keySpacing") as? Double == 0)

        defaults.set(8.0, forKey: "keySpacing")
        settings.reload()
        #expect(settings.keySpacing == 8)
        #expect(settings.resolveMetrics(columns: 4, availableWidth: 390, screenHeight: 0).keySpacing == 8)

        defaults.set(Double.nan, forKey: "keySpacing")
        settings.reload()
        #expect(settings.keySpacing == DeviceLayout.defaultKeySpacing)
    }

    @Test func widthClampedToValidRange() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        settings.keyboardWidth = 10000 // above max (600)
        #expect(settings.keyboardWidth == 600)

        settings.keyboardWidth = 10 // below min (90)
        #expect(settings.keyboardWidth == 90)
    }

    @Test func widthClampedOnLoad() {
        let defaults = makeTestDefaults()
        defaults.set(10000.0, forKey: SettingsKey.keyboardWidthPoints.rawValue)

        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        #expect(settings.keyboardWidth == 600)
    }

    @Test func positionClampedToValidRange() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        settings.keyboardHorizontalPosition = 1.5 // above max (1.0)
        #expect(settings.keyboardHorizontalPosition == 1.0)

        settings.keyboardHorizontalPosition = -0.5 // below min (0.0)
        #expect(settings.keyboardHorizontalPosition == 0.0)
    }

    // MARK: - Persistence Tests

    @Test func changesPersistToUserDefaults() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: true)

        settings.utilityColumnLeading = true
        settings.keyAspectRatio = 1.4

        let savedLeading = defaults.bool(forKey: SettingsKey.utilityColumnLeading.rawValue)
        let savedRatio = defaults.double(forKey: SettingsKey.keyAspectRatio.rawValue)

        #expect(savedLeading == true)
        #expect(abs(savedRatio - 1.4) < 0.01)
    }

    // MARK: - Reload Tests

    @Test func reloadUpdatesFromUserDefaults() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        defaults.set(true, forKey: SettingsKey.utilityColumnLeading.rawValue)
        defaults.set(1.5, forKey: SettingsKey.keyAspectRatio.rawValue)

        settings.reload()

        #expect(settings.utilityColumnLeading == true)
        #expect(abs(settings.keyAspectRatio - 1.5) < 0.01)
    }

    @Test func reloadLeavesTheStoreUntouched() {
        let defaults = makeTestDefaults()
        let settings = LayoutSettings(defaults: defaults, shouldPersist: true)
        settings.utilityColumnLeading = true
        settings.keyAspectRatio = 1.4
        settings.keySpacing = 7
        settings.keyboardWidth = 300
        settings.keyboardHorizontalPosition = 0.2

        // Out-of-range or missing values: the reload changes every property,
        // and writing any of them back would show up in the store.
        defaults.removeObject(forKey: SettingsKey.utilityColumnLeading.rawValue)
        defaults.set(9.0, forKey: SettingsKey.keyAspectRatio.rawValue)
        defaults.set(40.0, forKey: SettingsKey.keySpacing.rawValue)
        defaults.set(5000.0, forKey: SettingsKey.keyboardWidthPoints.rawValue)
        defaults.set(3.0, forKey: SettingsKey.keyboardHorizontalPosition.rawValue)
        settings.reload()

        #expect(settings.utilityColumnLeading == false)
        #expect(settings.keyAspectRatio == 1.62)
        #expect(settings.keySpacing == 10)
        #expect(settings.keyboardWidth == 600)
        #expect(settings.keyboardHorizontalPosition == 1)
        #expect(defaults.object(forKey: SettingsKey.utilityColumnLeading.rawValue) == nil)
        #expect(defaults.object(forKey: SettingsKey.keyAspectRatio.rawValue) as? Double == 9)
        #expect(defaults.object(forKey: SettingsKey.keySpacing.rawValue) as? Double == 40)
        #expect(defaults.object(forKey: SettingsKey.keyboardWidthPoints.rawValue) as? Double == 5000)
        #expect(defaults.object(forKey: SettingsKey.keyboardHorizontalPosition.rawValue) as? Double == 3)

        settings.keySpacing = 6
        #expect(defaults.object(forKey: SettingsKey.keySpacing.rawValue) as? Double == 6)
    }
}

// MARK: - Legacy Scale Migration Tests

struct LayoutSettingsMigrationTests {
    private var shortestScreenSide: Double {
        Double(min(DeviceLayout.screenBounds.width, DeviceLayout.screenBounds.height))
    }

    @Test func legacyScaleMigratesToWidthAndPersistsOnce() {
        let defaults = InMemoryUserDefaults()
        defaults.set(0.5, forKey: SettingsKey.keyboardScale.rawValue)

        let settings = LayoutSettings(defaults: defaults, shouldPersist: true)

        // Converted against the orientation-stable shortest screen side, so
        // the rendered portrait width existing users see is preserved.
        let expected = 0.5 * shortestScreenSide
        #expect(abs(settings.keyboardWidth - expected) < 0.01)
        let persisted = defaults.object(forKey: SettingsKey.keyboardWidthPoints.rawValue) as? Double
        #expect(persisted != nil)
        #expect(abs((persisted ?? 0) - expected) < 0.01)
        // Downgrade safety: the legacy key stays in the store.
        #expect(defaults.object(forKey: SettingsKey.keyboardScale.rawValue) as? Double == 0.5)
    }

    @Test func migrationIsIdempotentOnSecondLoad() {
        let defaults = InMemoryUserDefaults()
        defaults.set(0.5, forKey: SettingsKey.keyboardScale.rawValue)

        let first = LayoutSettings(defaults: defaults, shouldPersist: true)
        let migratedWidth = first.keyboardWidth

        // A later legacy-scale change must be ignored: the persisted width
        // is now the single source of truth.
        defaults.set(0.9, forKey: SettingsKey.keyboardScale.rawValue)
        let second = LayoutSettings(defaults: defaults, shouldPersist: true)

        #expect(second.keyboardWidth == migratedWidth)
    }

    @Test func freshInstallUsesDeviceDefaultWithoutPersisting() {
        let defaults = InMemoryUserDefaults()

        let settings = LayoutSettings(defaults: defaults, shouldPersist: true)

        #expect(settings.keyboardWidth == DeviceLayout.defaultKeyboardWidth)
        // The default is a fallback, never written (consistent with the
        // registered-defaults behavior of the other layout settings).
        #expect(defaults.object(forKey: SettingsKey.keyboardWidthPoints.rawValue) == nil)
    }

    @Test func existingWidthWinsOverLegacyScale() {
        let defaults = InMemoryUserDefaults()
        defaults.set(0.5, forKey: SettingsKey.keyboardScale.rawValue)
        defaults.set(333.0, forKey: SettingsKey.keyboardWidthPoints.rawValue)

        let settings = LayoutSettings(defaults: defaults, shouldPersist: true)

        #expect(settings.keyboardWidth == 333.0)
    }

    @Test func nonPersistingInstanceMigratesWithoutWriting() {
        let defaults = InMemoryUserDefaults()
        defaults.set(0.5, forKey: SettingsKey.keyboardScale.rawValue)

        let settings = LayoutSettings(defaults: defaults, shouldPersist: false)

        let expected = 0.5 * shortestScreenSide
        #expect(abs(settings.keyboardWidth - expected) < 0.01)
        #expect(defaults.object(forKey: SettingsKey.keyboardWidthPoints.rawValue) == nil)
    }

    @Test func standaloneMigrationHelperPersistsTheWidth() {
        let defaults = InMemoryUserDefaults()
        defaults.set(0.5, forKey: SettingsKey.keyboardScale.rawValue)

        // The host app runs this at launch before registering defaults.
        LayoutSettings.migrateLegacyScaleIfNeeded(in: defaults)

        let persisted = defaults.object(forKey: SettingsKey.keyboardWidthPoints.rawValue) as? Double
        #expect(persisted != nil)
        #expect(abs((persisted ?? 0) - 0.5 * shortestScreenSide) < 0.01)
    }
}

// MARK: - SettingsKey Tests

struct SettingsKeyTests {
    @Test func settingsKeysHaveCorrectRawValues() {
        #expect(SettingsKey.hapticIntensityTap.rawValue == "hapticIntensityTap")
        #expect(SettingsKey.hapticEnabled.rawValue == "hapticEnabled")
        #expect(SettingsKey.utilityColumnLeading.rawValue == "utilityColumnLeading")
        #expect(SettingsKey.keyAspectRatio.rawValue == "keyAspectRatio")
        #expect(SettingsKey.keyboardScale.rawValue == "keyboardScale")
        #expect(SettingsKey.keyboardWidthPoints.rawValue == "keyboardWidthPoints")
        #expect(SettingsKey.numpadStyle.rawValue == "numpadStyle")
        #expect(SettingsKey.areWesternDigitsEnabled.rawValue == "areWesternDigitsEnabled")
    }

    /// The four label- and long-press flags carry an explicit rawValue
    /// pinning the string their setting is stored under on disk. The literals
    /// below are deliberately spelled out instead of read from `SettingsKey`:
    /// comparing a case against its own rawValue would still pass without the
    /// pin, and dropping a pin is exactly what would reset these settings on
    /// every installed device.
    @Test func labelFlagsReadTheirPinnedStorageKeys() {
        let defaults = InMemoryUserDefaults()
        defaults.set(true, forKey: "hideLetters")
        defaults.set(true, forKey: "hideStandardSymbols")
        defaults.set(true, forKey: "hideExtraSymbols")
        defaults.set(true, forKey: "longPressNumbersEnabled")

        // Reads the four values the way `DataDrivenKeyboardRootView` does:
        // by the rawValue of the case.
        let settings = KeyRenderSettings(
            areLetterLabelsHidden: defaults.bool(forKey: SettingsKey.areLetterLabelsHidden.rawValue),
            areStandardSymbolLabelsHidden: defaults.bool(forKey: SettingsKey.areStandardSymbolLabelsHidden.rawValue),
            areExtraSymbolLabelsHidden: defaults.bool(forKey: SettingsKey.areExtraSymbolLabelsHidden.rawValue),
            longPressType: .effective(
                stored: nil,
                isLegacyDigitEnabled: defaults.bool(forKey: SettingsKey.isLongPressDigitEnabled.rawValue)
            )
        )

        // All four default to false, so reading true proves the stored value
        // was found under its pinned key rather than falling back.
        #expect(settings.areLetterLabelsHidden)
        #expect(settings.areStandardSymbolLabelsHidden)
        #expect(settings.areExtraSymbolLabelsHidden)
        #expect(settings.longPressType == .digit)
    }

    /// An explicit choice beats the legacy flag in both directions; most
    /// importantly, "off" must stay off for someone who once had digits on.
    @Test func explicitLongPressTypeOverridesTheLegacyFlag() {
        for type in LongPressType.allCases {
            #expect(LongPressType.effective(stored: type, isLegacyDigitEnabled: true) == type)
            #expect(LongPressType.effective(stored: type, isLegacyDigitEnabled: false) == type)
        }
        #expect(LongPressType.effective(stored: nil, isLegacyDigitEnabled: true) == .digit)
        #expect(LongPressType.effective(stored: nil, isLegacyDigitEnabled: false) == .off)
    }

    /// The rawValues are what is written to disk.
    @Test func longPressTypeStorageIsPinned() {
        #expect(SettingsKey.longPressType.rawValue == "longPressType")
        #expect(LongPressType.allCases.map(\.rawValue) == ["off", "digit", "uppercase"])
    }
}
