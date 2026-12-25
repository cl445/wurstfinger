//
//  LanguageSelectionTests.swift
//  WurstfingerTests
//
//  The language the extension opens with, especially without Full Access,
//  where the shared store refuses its writes.
//

import Foundation
import Testing
@testable import WurstfingerApp

/// Shared defaults as the extension sees them without Full Access: readable,
/// while its own writes vanish. `hostWrite` stands for the host app.
private final class ReadOnlySharedDefaults: InMemoryUserDefaults {
    private(set) var refusedWrites = 0

    override func set(_: Any?, forKey _: String) {
        refusedWrites += 1
    }

    override func removeObject(forKey _: String) {
        refusedWrites += 1
    }

    func hostWrite(_ value: Any?, forKey key: SettingsKey) {
        super.set(value, forKey: key.rawValue)
    }
}

@Suite(.serialized)
struct LanguageSelectionTests {
    private let shared = ReadOnlySharedDefaults()
    private let local = InMemoryUserDefaults()

    init() {
        shared.hostWrite(["de_DE", "en_US", "fr_FR"], forKey: .enabledLanguageIds)
        shared.hostWrite("de_DE", forKey: .selectedLanguageId)
    }

    /// A freshly launched extension process on the same stores.
    private func launch(hasFullAccess: Bool = false) -> (KeyboardViewModel, LanguageSelection, MockTextTarget) {
        let selection = LanguageSelection(sharedDefaults: shared, extensionDefaults: local)
        selection.applyStartupLanguage(hasFullAccess: hasFullAccess)
        let vm = KeyboardViewModel(userDefaults: shared, shouldPersistSettings: false)
        let target = MockTextTarget()
        target.hasFullAccess = hasFullAccess
        vm.languageSelection = selection
        vm.bindTextInputTarget(target)
        vm.loadDefinition(for: selection.languageId)
        return (vm, selection, target)
    }

    private func switchLanguage(_ vm: KeyboardViewModel) {
        vm.handleGesture(.swipeRight, keyId: UtilitySlot.globe, isReturn: false)
    }

    @Test func switchWithoutFullAccessSurvivesARelaunch() {
        let (vm, selection, target) = launch()
        withExtendedLifetime(target) { switchLanguage(vm) }
        #expect(vm.currentDefinition?.id == "en_US")
        #expect(selection.languageId == "en_US")

        let (relaunched, _, _) = launch()
        #expect(relaunched.currentDefinition?.id == "en_US")
    }

    @Test func repeatedSwitchesKeepTheLatestLanguage() {
        let (vm, _, target) = launch()
        withExtendedLifetime(target) {
            switchLanguage(vm)
            switchLanguage(vm)
        }
        let (relaunched, _, _) = launch()
        #expect(relaunched.currentDefinition?.id == "fr_FR")
    }

    @Test func switchWithoutFullAccessLeavesTheSharedStoreAlone() {
        let (vm, _, target) = launch()
        withExtendedLifetime(target) { switchLanguage(vm) }
        #expect(shared.refusedWrites == 0)
    }

    @Test func aSelectionMadeInTheHostAppWins() {
        let (vm, selection, target) = launch()
        withExtendedLifetime(target) { switchLanguage(vm) }

        shared.hostWrite("fr_FR", forKey: .selectedLanguageId)
        #expect(selection.languageId == "fr_FR")

        // Once seen, the overruled record is gone for good.
        selection.discardOutdatedRecord()
        shared.hostWrite("de_DE", forKey: .selectedLanguageId)
        #expect(selection.languageId == "de_DE")
    }

    @Test func aRecordedLanguageDisabledInTheHostAppIsNotShown() {
        let (vm, selection, target) = launch()
        withExtendedLifetime(target) { switchLanguage(vm) }
        shared.hostWrite(["de_DE", "fr_FR"], forKey: .enabledLanguageIds)
        #expect(selection.languageId == "de_DE")
    }

    @Test func aPinnedLanguageWinsOnEveryColdStart() {
        shared.hostWrite("fr_FR", forKey: .pinnedLanguageId)
        let (vm, _, target) = launch()
        #expect(vm.currentDefinition?.id == "fr_FR")
        withExtendedLifetime(target) { switchLanguage(vm) }
        #expect(vm.currentDefinition?.id == "de_DE")

        let (relaunched, _, _) = launch()
        #expect(relaunched.currentDefinition?.id == "fr_FR")
    }

    @Test func withFullAccessTheSwitchGoesToTheSharedStore() {
        let writable = InMemoryUserDefaults()
        writable.set("de_DE", forKey: SettingsKey.selectedLanguageId.rawValue)
        LanguageSettings.saveEnabledLanguageIds(["de_DE", "en_US"], to: writable)
        let selection = LanguageSelection(sharedDefaults: writable, extensionDefaults: local)

        selection.record("en_US", hasFullAccess: true)

        #expect(writable.string(forKey: SettingsKey.selectedLanguageId.rawValue) == "en_US")
        #expect(local.object(forKey: LanguageSelection.recordKey) == nil)
        #expect(selection.languageId == "en_US")
    }

    @Test func grantingFullAccessMovesTheRecordToTheSharedStore() {
        let writable = InMemoryUserDefaults()
        writable.set("de_DE", forKey: SettingsKey.selectedLanguageId.rawValue)
        LanguageSettings.saveEnabledLanguageIds(["de_DE", "en_US"], to: writable)
        let selection = LanguageSelection(sharedDefaults: writable, extensionDefaults: local)
        selection.record("en_US", hasFullAccess: false)

        selection.applyStartupLanguage(hasFullAccess: true)

        #expect(writable.string(forKey: SettingsKey.selectedLanguageId.rawValue) == "en_US")
        #expect(local.object(forKey: LanguageSelection.recordKey) == nil)
    }

    /// The host app may never have written a selection at all.
    @Test func aSwitchSurvivesWithoutAnyHostSelection() {
        shared.hostWrite(nil, forKey: .selectedLanguageId)
        let selection = LanguageSelection(sharedDefaults: shared, extensionDefaults: local)
        selection.record("fr_FR", hasFullAccess: false)
        #expect(selection.languageId == "fr_FR")
        shared.hostWrite("en_US", forKey: .selectedLanguageId)
        #expect(selection.languageId == "en_US")
    }
}
