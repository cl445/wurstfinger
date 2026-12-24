//
//  PreviewIsolationTests.swift
//  wurstfingerTests
//
//  A view model created with `shouldPersistSettings: false` renders the
//  settings previews. The real keyboard reads the same store, so trying a
//  gesture on a preview must change the preview only.
//

import Foundation
import Testing
@testable import WurstfingerApp

@MainActor
@Suite(.serialized)
struct PreviewIsolationTests {
    private func makePreviewViewModel(_ defaults: UserDefaults) throws -> (KeyboardViewModel, KeyDefinition) {
        LanguageSettings.saveEnabledLanguageIds(["de_DE", "en_US"], to: defaults)
        defaults.set("de_DE", forKey: SettingsKey.selectedLanguageId.rawValue)
        let vm = KeyboardViewModel(userDefaults: defaults, shouldPersistSettings: false)
        vm.loadDefinition(for: "de_DE")
        let spaceKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.space))
        return (vm, spaceKey)
    }

    @Test func labelTogglesOnAPreviewStayOutOfTheStore() throws {
        let defaults = InMemoryUserDefaults()
        let (vm, spaceKey) = try makePreviewViewModel(defaults)

        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: false))
        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: true))

        for key in [SettingsKey.areExtraSymbolLabelsHidden, .areLetterLabelsHidden, .areStandardSymbolLabelsHidden] {
            #expect(defaults.object(forKey: key.rawValue) == nil)
            #expect(vm.isLabelHidden(key), "the preview itself must follow the gesture")
        }

        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: false))
        #expect(!vm.isLabelHidden(.areExtraSymbolLabelsHidden))
    }

    @Test func languageSwitchOnAPreviewStaysOutOfTheStore() throws {
        let defaults = InMemoryUserDefaults()
        let (vm, _) = try makePreviewViewModel(defaults)

        vm.switchToNextLanguage()

        #expect(vm.currentDefinition?.id == "en_US")
        #expect(defaults.string(forKey: SettingsKey.selectedLanguageId.rawValue) == "de_DE")
    }

    /// The label-visibility screen shows a preview next to the switches that
    /// edit the stored flags. Once a switch moves, the preview has to show the
    /// stored value again — also after the switch is moved back.
    @Test func changingTheStoredFlagEndsThePreviewOverride() throws {
        let defaults = InMemoryUserDefaults()
        let (vm, spaceKey) = try makePreviewViewModel(defaults)
        let key = SettingsKey.areExtraSymbolLabelsHidden
        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: false))
        #expect(vm.isLabelHidden(key))

        for stored in [true, false] {
            defaults.set(stored, forKey: key.rawValue)
            NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: defaults)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            #expect(vm.isLabelHidden(key) == stored)
        }
    }
}
