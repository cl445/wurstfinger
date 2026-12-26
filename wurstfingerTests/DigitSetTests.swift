//
//  DigitSetTests.swift
//  WurstfingerTests
//
//  Which digits a layout with native digits types: its own by default, 0–9
//  when the user asks for them or the active field takes numeric input.
//

import Foundation
import Testing
import UIKit
@testable import WurstfingerApp

struct DigitSetTests {
    static let nativeDigits: [(id: String, digits: [String])] = [
        ("ar", NumericLayouts.arabicIndicDigits), ("fa_IR", NumericLayouts.persianDigits),
        ("ur", NumericLayouts.persianDigits), ("hi_IN", NumericLayouts.devanagariDigits),
        ("th_TH", NumericLayouts.thaiDigits),
    ]

    /// Everything the view model types for a digit, by digit value: a tap in
    /// numeric mode, a hold in both modes, and the hold on the space bar.
    private func expectDigits(_ digits: [String], from vm: KeyboardViewModel, _ target: MockTextTarget, _ comment: Comment) {
        let initialMode = vm.activeModeName
        defer { vm.switchToMode(initialMode) }
        let phoneSlots = GridSlot.allSlots.flatMap(\.self)

        for mode in [ModeNames.main, ModeNames.numeric] {
            vm.switchToMode(mode)
            target.events = []
            for slot in phoneSlots {
                vm.handleGesture(.longPress, keyId: slot, isReturn: false)
            }
            vm.handleGesture(.longPress, keyId: UtilitySlot.space, isReturn: false)
            #expect(target.events == (digits[1...] + [digits[0]]).map { .insertText($0) }, comment)
        }
        target.events = []
        for slot in phoneSlots + [GridSlot.zero] {
            vm.handleGesture(.tap, keyId: slot, isReturn: false)
        }
        #expect(target.events == (digits[1...] + [digits[0]]).map { .insertText($0) }, comment)

        let numeric = vm.currentDefinition?.mode(ModeNames.numeric)
        let labels = (phoneSlots + [GridSlot.zero]).map { numeric?.key(for: $0)?.bindings[.tap]?.label }
        #expect(labels == digits[1...] + [digits[0]], comment)
    }

    @Test(arguments: DigitSetTests.nativeDigits)
    func nativeDigitsAreTheDefault(id: String, digits: [String]) {
        let (vm, target) = makeViewModel(languageId: id)
        expectDigits(digits, from: vm, target, "[\(id)]")
    }

    @Test(arguments: DigitSetTests.nativeDigits)
    func settingSwitchesEveryDigitWithoutARestart(id: String, digits: [String]) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.sharedDefaults.set(true, forKey: SettingsKey.areWesternDigitsEnabled.rawValue)
        vm.reloadSettings()
        expectDigits(NumericLayouts.westernDigits, from: vm, target, "[\(id)] setting on")

        vm.sharedDefaults.set(false, forKey: SettingsKey.areWesternDigitsEnabled.rawValue)
        vm.reloadSettings()
        expectDigits(digits, from: vm, target, "[\(id)] setting off again")
    }

    @Test(arguments: DigitSetTests.nativeDigits)
    func numericFieldSwitchesEveryDigitUntilItIsLeft(id: String, digits: [String]) {
        let (vm, target) = makeViewModel(languageId: id)

        target.isNumericField = true
        vm.refreshDigits()
        expectDigits(NumericLayouts.westernDigits, from: vm, target, "[\(id)] numeric field")

        target.isNumericField = false
        vm.refreshDigits()
        expectDigits(digits, from: vm, target, "[\(id)] text field again")
    }

    /// A field change arrives while the keyboard is on screen, so it must not
    /// throw the user out of numeric mode, but it does have to re-render.
    @Test func changingTheDigitsKeepsTheModeAndRedraws() {
        let (vm, target) = makeViewModel(languageId: "ar")
        vm.switchToMode(ModeNames.numeric)
        var redraws = 0
        let subscription = vm.objectWillChange.sink { redraws += 1 }
        defer { subscription.cancel() }

        target.isNumericField = true
        vm.refreshDigits()
        #expect(vm.activeModeName == ModeNames.numeric)
        #expect(redraws == 1)

        vm.refreshDigits()
        #expect(redraws == 1, "an unchanged digit set must not redraw the keyboard")
    }

    /// The registry caches one definition per language; the choice is applied to
    /// a copy, so it cannot leak into another field or a language switched back to.
    @Test func digitChoiceSurvivesLanguageSwitchesAndLeavesTheCacheAlone() {
        let (vm, target) = makeViewModel(languageId: "ar")
        vm.sharedDefaults.set(true, forKey: SettingsKey.areWesternDigitsEnabled.rawValue)

        vm.loadDefinition(for: "hi_IN")
        expectDigits(NumericLayouts.westernDigits, from: vm, target, "[hi_IN]")
        vm.loadDefinition(for: "ar")
        expectDigits(NumericLayouts.westernDigits, from: vm, target, "[ar]")

        #expect(KeyboardRegistry.load(id: "ar")?.numericDigits == NumericLayouts.arabicIndicDigits)
        #expect(KeyboardRegistry.load(id: "hi_IN")?.numericDigits == NumericLayouts.devanagariDigits)
    }

    @Test func classicNumpadOrderAppliesToEitherDigitSet() {
        let (vm, target) = makeViewModel(languageId: "ar")
        vm.sharedDefaults.set(NumpadType.classic.rawValue, forKey: SettingsKey.numpadStyle.rawValue)
        vm.loadDefinition(for: "ar")
        vm.handleGesture(.longPress, keyId: GridSlot.topLeft, isReturn: false)

        target.isNumericField = true
        vm.refreshDigits()
        vm.handleGesture(.longPress, keyId: GridSlot.topLeft, isReturn: false)

        #expect(target.events == [.insertText("٧"), .insertText("7")])
    }

    @Test func layoutsWithoutNativeDigitsAreUnaffected() {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        let definition = vm.currentDefinition

        vm.sharedDefaults.set(true, forKey: SettingsKey.areWesternDigitsEnabled.rawValue)
        target.isNumericField = true
        vm.refreshDigits()

        #expect(vm.currentDefinition == definition)
    }

    // MARK: - Field detection

    /// On the main actor, because UIKit registers every input controller in a
    /// shared list that parallel test cases would mutate at the same time.
    @MainActor @Test(arguments: [
        (UIKeyboardType.numberPad, true), (.decimalPad, true), (.numbersAndPunctuation, true),
        (.asciiCapableNumberPad, true), (.phonePad, true), (.default, false), (.asciiCapable, false),
        (.URL, false), (.emailAddress, false), (.namePhonePad, false), (.twitter, false), (.webSearch, false),
    ])
    func fieldIsNumericByItsKeyboardType(keyboardType: UIKeyboardType, isNumeric: Bool) {
        let controller = ProxyStubController()
        controller.proxy.keyboardType = keyboardType
        #expect(DocumentProxyTarget(controller: controller).isNumericField == isNumeric)
    }

    // MARK: - Settings row

    @Test(arguments: [(["de_DE"], false), (["de_DE", "ur"], true), (["th_TH"], true), (["ja_JP", "he_IL"], false)])
    func settingIsOfferedOnlyWithANativeDigitLanguage(enabledIds: [String], isOffered: Bool) {
        let defaults = InMemoryUserDefaults()
        LanguageSettings.saveEnabledLanguageIds(enabledIds, to: defaults)
        #expect(LanguageSettings(userDefaults: defaults).hasLanguageWithNativeDigits == isOffered)
    }
}

/// Input controller whose document proxy is under the test's control.
private final class ProxyStubController: UIInputViewController {
    let proxy = DocumentProxyStub()

    override var textDocumentProxy: UITextDocumentProxy {
        proxy
    }
}

private final class DocumentProxyStub: NSObject, UITextDocumentProxy {
    var keyboardType: UIKeyboardType = .default
    let documentContextBeforeInput: String? = nil
    let documentContextAfterInput: String? = nil
    let selectedText: String? = nil
    let documentInputMode: UITextInputMode? = nil
    let documentIdentifier = UUID()
    let hasText = false

    func adjustTextPosition(byCharacterOffset _: Int) {}
    func setMarkedText(_: String, selectedRange _: NSRange) {}
    func unmarkText() {}
    func insertText(_: String) {}
    func deleteBackward() {}
}
