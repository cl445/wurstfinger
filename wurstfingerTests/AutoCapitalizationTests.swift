//
//  AutoCapitalizationTests.swift
//  wurstfingerTests
//
//  Tests for auto-capitalization logic.
//

import Foundation
import Testing
import UIKit
@testable import WurstfingerApp

struct AutoCapitalizationTests {
    // MARK: - shouldCapitalize tests (pure logic, no ViewModel)

    @Test func capitalizeAtStartOfTextField() {
        #expect(AutoCapitalization.shouldCapitalize(context: nil))
        #expect(AutoCapitalization.shouldCapitalize(context: ""))
    }

    @Test func capitalizeAfterPeriod() {
        #expect(AutoCapitalization.shouldCapitalize(context: "Hello. "))
        #expect(AutoCapitalization.shouldCapitalize(context: "Hello.  "))
        #expect(AutoCapitalization.shouldCapitalize(context: "Hello.\n"))
    }

    @Test func capitalizeAfterExclamationMark() {
        #expect(AutoCapitalization.shouldCapitalize(context: "Hello! "))
        #expect(AutoCapitalization.shouldCapitalize(context: "Wow!\n"))
    }

    @Test func capitalizeAfterQuestionMark() {
        #expect(AutoCapitalization.shouldCapitalize(context: "How are you? "))
        #expect(AutoCapitalization.shouldCapitalize(context: "What?\n"))
    }

    @Test func capitalizeAfterEllipsis() {
        #expect(AutoCapitalization.shouldCapitalize(context: "Well… "))
        #expect(AutoCapitalization.shouldCapitalize(context: "Hmm…\n"))
    }

    @Test func capitalizeAfterCJKPunctuation() {
        #expect(AutoCapitalization.shouldCapitalize(context: "你好。"))
        #expect(AutoCapitalization.shouldCapitalize(context: "什么！"))
        #expect(AutoCapitalization.shouldCapitalize(context: "吗？"))
    }

    @Test func capitalizeWithOnlyWhitespace() {
        #expect(AutoCapitalization.shouldCapitalize(context: "   "))
        #expect(AutoCapitalization.shouldCapitalize(context: "\n\n"))
        #expect(AutoCapitalization.shouldCapitalize(context: " \n "))
    }

    @Test func noCapitalizeAfterComma() {
        #expect(!AutoCapitalization.shouldCapitalize(context: "Hello, "))
    }

    @Test func noCapitalizeAfterColon() {
        #expect(!AutoCapitalization.shouldCapitalize(context: "Note: "))
    }

    @Test func noCapitalizeAfterSemicolon() {
        #expect(!AutoCapitalization.shouldCapitalize(context: "First; "))
    }

    @Test func noCapitalizeMidWord() {
        #expect(!AutoCapitalization.shouldCapitalize(context: "Hello"))
        #expect(!AutoCapitalization.shouldCapitalize(context: "Hello "))
    }

    @Test func noCapitalizeAfterNumber() {
        #expect(!AutoCapitalization.shouldCapitalize(context: "123 "))
    }

    @Test func noCapitalizeAfterWesternEnderWithoutTrailingSpace() {
        // The ender must actually be followed by whitespace; abbreviations and
        // decimals (no trailing space) must not capitalize the next letter.
        #expect(!AutoCapitalization.shouldCapitalize(context: "e."))
        #expect(!AutoCapitalization.shouldCapitalize(context: "e.g"))
        #expect(!AutoCapitalization.shouldCapitalize(context: "Mr."))
        #expect(!AutoCapitalization.shouldCapitalize(context: "3.14"))
    }

    @Test func capitalizeAfterCjkEnderWithoutSpace() {
        // CJK has no inter-sentence spaces, so the ender alone triggers.
        #expect(AutoCapitalization.shouldCapitalize(context: "你好。"))
        #expect(AutoCapitalization.shouldCapitalize(context: "什么！"))
        #expect(AutoCapitalization.shouldCapitalize(context: "吗？"))
    }

    // MARK: - Closing quotes and brackets after the sentence end

    @Test(arguments: [
        "He said \"Stop.\" ", "She asked: “Why now?” ", "Er rief „Halt!“ ", "Il dit «Stop.» ", "Il dit « Stop. » ",
        "Hän sanoi »Seis.» ", "'Don't stop.' ", "(Really?) ", "(See the note below.) ", "[Did it work?]\n",
        "He said \"(See the note.)\" ", "他说：“好。” ", "他说：“好。”",
    ])
    func capitalizeAfterSentenceEndInsideClosingMarks(context: String) {
        #expect(AutoCapitalization.shouldCapitalize(context: context))
    }

    /// An abbreviation or ellipsis in front of a closing mark is not a sentence
    /// end, and neither is a closing mark without a sentence ender.
    @Test(arguments: [
        "Fruit (e.g.) ", "Obst (z. B.) ", "Äpfel (usw.) ", "in winter (Jan.) ", "the \"etc.\" ", "the \"U.S.\" ",
        "He said \"Well…\" ", "He said \"Well...\" ", "(…) ", "(...) ", "1.) ", "He said \"stop\" ", "Hello (again) ",
        "He said \"Stop.\"", "Nice :) ", "() ", ") ",
    ])
    func noCapitalizeAfterClosingMarksWithoutSentenceEnd(context: String) {
        #expect(!AutoCapitalization.shouldCapitalize(context: context))
    }

    // MARK: - Greek question mark

    @Test(arguments: ["Τι κάνεις; ", "Τι κάνεις\u{37E} ", "Ρώτησε «Τι κάνεις;» "])
    func semicolonEndsASentenceInGreekOnly(context: String) {
        for (languageId, isCapitalized) in [("el_GR", true), ("de_DE", false), ("ru_RU", false)] {
            let (vm, target) = makeViewModel(languageId: languageId)
            vm.sharedDefaults.set(true, forKey: SettingsKey.autoCapitalizeEnabled.rawValue)
            target.documentContextBeforeInput = context
            #expect(vm.evaluateAutoCapitalization() == isCapitalized, "[\(languageId)] \(context)")
        }
    }

    // MARK: - shouldCapitalizeImmediately tests (pure logic)

    @Test func immediateCapitalizeAfterSpanishOpeningQuestion() {
        #expect(AutoCapitalization.shouldCapitalizeImmediately(after: "¿"))
    }

    @Test func immediateCapitalizeAfterSpanishOpeningExclamation() {
        #expect(AutoCapitalization.shouldCapitalizeImmediately(after: "¡"))
    }

    @Test func noImmediateCapitalizeAfterRegularPunctuation() {
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: "."))
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: "!"))
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: "?"))
    }

    @Test func noImmediateCapitalizeAfterLetter() {
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: "a"))
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: "Z"))
    }

    @Test func noImmediateCapitalizeAfterMultipleCharacters() {
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: "¿¿"))
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: "ab"))
    }

    @Test func noImmediateCapitalizeAfterEmptyString() {
        #expect(!AutoCapitalization.shouldCapitalizeImmediately(after: ""))
    }

    // MARK: - sentenceEnders and sentenceOpeners (pure constants)

    @Test func sentenceEndersContainsExpectedCharacters() {
        let expected: Set<Character> = [".", "!", "?", "…", "。", "！", "？", "।", "۔"]
        #expect(AutoCapitalization.sentenceEnders == expected)
    }

    @Test func sentenceOpenersContainsExpectedCharacters() {
        let expected: Set<Character> = ["¿", "¡"]
        #expect(AutoCapitalization.sentenceOpeners == expected)
    }

    // MARK: - sentenceTerminator

    @Test("Sentence terminator per language", arguments: [
        ("de_DE", ". "), ("en_US", ". "), ("ar", ". "), ("fa_IR", ". "),
        ("hi_IN", "। "), ("ja_JP", "。"), ("ur", "۔ "),
    ])
    func sentenceTerminatorForLocale(_ identifier: String, _ expected: String) {
        #expect(AutoCapitalization.sentenceTerminator(for: Locale(identifier: identifier)) == expected)
    }

    @Test func everySentenceTerminatorEndsASentence() throws {
        // The double-space shortcut commits these, and auto-capitalization
        // after the commit only engages if the mark is a known sentence ender.
        for (language, terminator) in AutoCapitalization.sentenceTerminators {
            let mark = try #require(terminator.first)
            #expect(AutoCapitalization.sentenceEnders.contains(mark), "\(language): \(terminator)")
        }
        let defaultMark = try #require(AutoCapitalization.defaultSentenceTerminator.first)
        #expect(AutoCapitalization.sentenceEnders.contains(defaultMark))
    }

    @Test func katakanaLayoutResolvesToTheJapaneseTerminator() throws {
        // The katakana *id* is not a locale; its definition carries "ja_JP".
        let definition = try #require(KeyboardRegistry.load(id: "ja_JP_katakana"))
        #expect(AutoCapitalization.sentenceTerminator(for: definition.locale) == "。")
    }

    // MARK: - Integration tests (pipeline API)

    @Test func shiftedModeAutoTransitionsToMainAfterLetter() {
        let (vm, target) = makeViewModel(languageId: "de_DE")

        // Switch to shifted
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.shifted)

        // Type a letter -- should auto-transition back to main and produce uppercase
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)
        #expect(vm.activeModeName == ModeNames.main)
        #expect(target.events.contains(.insertText("A")))
    }

    @Test func capsLockDoesNotAutoTransitionAfterLetter() {
        let (vm, target) = makeViewModel(languageId: "de_DE")

        // Activate capsLock via double-tap shift
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.capsLock)

        // Type a letter -- should stay in capsLock
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)
        #expect(vm.activeModeName == ModeNames.capsLock)
        #expect(target.events.contains(.insertText("A")))
    }

    @Test func switchToNumericMode() {
        let (vm, _) = makeViewModel(languageId: "de_DE")

        // Tap symbols key
        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        #expect(vm.activeModeName == ModeNames.numeric)
    }

    @Test func doubleTapShiftActivatesCapsLock() {
        let (vm, _) = makeViewModel(languageId: "de_DE")

        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.shifted)

        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.capsLock)
    }

    // MARK: - Engagement outside the pipeline (textDidChange / appearance)

    /// View model with the user's auto-capitalize setting enabled, as wired
    /// by `KeyboardViewController` in production.
    private func makeAutoCapViewModel() -> (KeyboardViewModel, MockTextTarget) {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        vm.sharedDefaults.set(true, forKey: SettingsKey.autoCapitalizeEnabled.rawValue)
        return (vm, target)
    }

    @Test func refreshEngagesShiftInEmptyField() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = nil

        // Simulates textDidChange / keyboard appearance in an empty field.
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func refreshEngagesShiftAfterSentenceEnderAndSpace() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hello. "

        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func refreshReleasesStaleShiftWhenCaretMovesMidSentence() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = nil
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)

        // Caret relocated into the middle of a word (host-side change).
        target.documentContextBeforeInput = "Hello wor"
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.main)
    }

    @Test func refreshDoesNothingWhenUserSettingDisabled() {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = nil

        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.main)
    }

    @Test func refreshIsIdempotentWhenAlreadyShifted() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = ""

        vm.refreshAutoCapitalization()
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func refreshDoesNotReleaseManuallyTappedShift() {
        let (vm, target) = makeAutoCapViewModel()
        // Mid-sentence context: auto-capitalization evaluates to false.
        target.documentContextBeforeInput = "Hello wor"

        // User taps shift to type a proper noun mid-sentence…
        vm.switchToMode(ModeNames.shifted)
        // …then the host fires textDidChange (e.g. caret bookkeeping).
        vm.refreshAutoCapitalization()

        #expect(
            vm.activeModeName == ModeNames.shifted,
            "A manual shift must survive out-of-pipeline refreshes"
        )
    }

    // MARK: - Engagement through the pipeline (key actions)

    @Test func middlewareEngagesShiftAfterSentenceEnderFromMain() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hello"

        vm.dispatchAction(.commitText(". "))
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func capsLockSurvivesSentenceEnder() {
        let (vm, target) = makeAutoCapViewModel()

        // Activate capsLock via double-tap shift.
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.capsLock)

        // Typing "HELLO. " must not demote capsLock to shifted.
        vm.dispatchAction(.commitText("HELLO. "))
        #expect(vm.activeModeName == ModeNames.capsLock)
        #expect(target.events.contains(.insertText("HELLO. ")))
    }

    @Test func capsLockNotDemotedByRefresh() {
        let (vm, target) = makeAutoCapViewModel()

        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.capsLock)

        // Neither an engage (empty field) nor a release (mid-word) context
        // may change the user's explicit capsLock.
        target.documentContextBeforeInput = nil
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.capsLock)

        target.documentContextBeforeInput = "Hello wor"
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.capsLock)
    }

    @Test func numericModeStaysOnSentenceEnder() {
        let (vm, target) = makeAutoCapViewModel()

        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        #expect(vm.activeModeName == ModeNames.numeric)

        // Typing ". " in numeric mode must not teleport to shifted.
        vm.dispatchAction(.commitText(". "))
        #expect(vm.activeModeName == ModeNames.numeric)

        // A host-side refresh must not either.
        target.documentContextBeforeInput = "Hello. "
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.numeric)
    }

    // MARK: - One-shot shift semantics (manual vs. auto-engaged)

    // Policy (matching iOS system keyboards): a manually tapped shift is
    // consumed ONLY by letters. Delete, symbols, paste, and cut must not
    // drop it — even while the auto-capitalization setting is on. Only an
    // auto-engaged shift may be released when the context stops calling
    // for capitalization.

    @Test func manualShiftSurvivesDeleteThroughPipeline() {
        let (vm, target) = makeAutoCapViewModel()
        // Mid-sentence context: auto-capitalization evaluates to false.
        target.documentContextBeforeInput = "Hello wor"

        // User taps shift manually, then deletes a typo.
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.shifted)
        vm.handleGesture(.tap, keyId: UtilitySlot.delete, isReturn: false)

        #expect(
            vm.activeModeName == ModeNames.shifted,
            "Delete must not drop a manually engaged shift"
        )
    }

    @Test func manualShiftSurvivesSymbolThroughPipeline() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hello wor"

        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.shifted)
        // "-" on topLeft swipeRight is a symbol binding (unchanged in shifted).
        vm.handleGesture(.swipeRight, keyId: GridSlot.topLeft, isReturn: false)

        #expect(target.events.contains(.insertText("-")))
        #expect(
            vm.activeModeName == ModeNames.shifted,
            "A symbol must not consume a manually engaged shift"
        )
    }

    @Test func manualShiftSurvivesPasteThroughPipeline() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hello wor"

        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.shifted)
        vm.dispatchAction(.paste)

        #expect(
            vm.activeModeName == ModeNames.shifted,
            "Paste must not drop a manually engaged shift"
        )
    }

    @Test func manualShiftIsConsumedByLetter() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hello "

        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.shifted)
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)

        #expect(target.events.contains(.insertText("A")))
        #expect(
            vm.activeModeName == ModeNames.main,
            "A letter must consume the one-shot shift"
        )
    }

    @Test func autoEngagedShiftIsStillReleasedByDelete() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hello"

        // Sentence ender auto-engages shift…
        vm.dispatchAction(.commitText(". "))
        #expect(vm.activeModeName == ModeNames.shifted)

        // …deleting back into the sentence must release it again.
        vm.dispatchAction(.deleteBackward)
        #expect(
            vm.activeModeName == ModeNames.main,
            "An auto-engaged shift must be released when the context no longer calls for it"
        )
    }

    // MARK: - Spanish inverted punctuation (¿ / ¡)

    @Test func invertedQuestionMarkEngagesShiftThroughPipeline() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hola "

        // ¿ is the return swipe of "?" (topRight swipeLeft).
        vm.handleGesture(.swipeLeft, keyId: GridSlot.topRight, isReturn: true)

        #expect(target.events.contains(.insertText("¿")))
        #expect(
            vm.activeModeName == ModeNames.shifted,
            "¿ must capitalize the immediately following letter"
        )
    }

    @Test func invertedExclamationMarkEngagesShiftThroughPipeline() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "Hola "

        vm.dispatchAction(.commitText("¡"))
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func invertedPunctuationEngagesShiftViaRefresh() {
        let (vm, target) = makeAutoCapViewModel()
        // Caret lands right after an opener (host-side change).
        target.documentContextBeforeInput = "¿"

        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func invertedPunctuationDoesNothingWhenSettingDisabled() {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = "Hola "

        vm.dispatchAction(.commitText("¿"))
        #expect(vm.activeModeName == ModeNames.main)
    }

    // MARK: - Definition-level enablement

    @Test func definitionWithoutAutoCapitalizeDisablesEngagement() throws {
        let (vm, target) = makeAutoCapViewModel()
        let base = try #require(vm.currentDefinition)
        vm.currentDefinition = KeyboardDefinition(
            title: base.title,
            id: base.id,
            localeIdentifier: base.localeIdentifier,
            modes: base.modes,
            defaultMode: base.defaultMode,
            settings: KeyboardDefinitionSettings(
                autoCapitalize: false,
                composeRuleOverrides: base.settings.composeRuleOverrides,
                inputMethod: base.settings.inputMethod
            ),
            numericBackToAlphaLabel: base.numericBackToAlphaLabel
        )

        // User setting is on, but the definition opts out entirely.
        target.documentContextBeforeInput = nil
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.main)

        vm.dispatchAction(.commitText("Hello. "))
        #expect(vm.activeModeName == ModeNames.main)
    }

    // MARK: - Capitalization the host field asks for

    @Test func fieldWithoutAutocapitalizationNeverEngagesShift() {
        let (vm, target) = makeAutoCapViewModel()
        target.autocapitalizationType = UITextAutocapitalizationType.none
        target.documentContextBeforeInput = nil

        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.main)
        vm.dispatchAction(.commitText("john. "))
        #expect(vm.activeModeName == ModeNames.main)
    }

    @Test(arguments: [UITextAutocapitalizationType?.none, .some(.sentences)])
    func sentenceFieldsAndSilentFieldsCapitalizeSentences(type: UITextAutocapitalizationType?) {
        let (vm, target) = makeAutoCapViewModel()
        target.autocapitalizationType = type

        target.documentContextBeforeInput = ""
        #expect(vm.evaluateAutoCapitalization() == true)
        target.documentContextBeforeInput = "Hello "
        #expect(vm.evaluateAutoCapitalization() == false)
        target.documentContextBeforeInput = "Hello. "
        #expect(vm.evaluateAutoCapitalization() == true)
    }

    @Test func wordFieldsCapitalizeEveryWord() {
        let (vm, target) = makeAutoCapViewModel()
        target.autocapitalizationType = .words
        target.documentContextBeforeInput = nil

        vm.refreshAutoCapitalization()
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)
        #expect(vm.activeModeName == ModeNames.main)
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)
        vm.handleSlide(CommonKeys.spacebar(), phase: .tap)
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)
        #expect(target.documentContextBeforeInput == "Aa A")
    }

    @Test func allCharacterFieldsKeepShiftEngaged() {
        let (vm, target) = makeAutoCapViewModel()
        target.autocapitalizationType = .allCharacters
        target.documentContextBeforeInput = nil

        vm.refreshAutoCapitalization()
        for _ in 0 ..< 3 {
            vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)
        }
        #expect(target.documentContextBeforeInput == "AAA")
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test(arguments: [UITextAutocapitalizationType.none, .words, .allCharacters])
    func fieldTypeDoesNothingWhileTheUserSettingIsOff(type: UITextAutocapitalizationType) {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.autocapitalizationType = type
        #expect(vm.evaluateAutoCapitalization() == nil)
    }

    @Test func shiftFollowsTheFieldTypeWhenTheFieldChanges() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = nil
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)

        // The user moves on to a login field, then back.
        target.autocapitalizationType = UITextAutocapitalizationType.none
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.main)
        target.autocapitalizationType = .sentences
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func manualShiftSurvivesAFieldWithoutAutocapitalization() {
        let (vm, target) = makeAutoCapViewModel()
        target.autocapitalizationType = UITextAutocapitalizationType.none
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        vm.refreshAutoCapitalization()
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    // MARK: - Engagement after a mode or language switch

    @Test func returningFromDigitsEngagesShiftAfterASentenceEnd() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "See you at 5"

        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        vm.dispatchAction(.commitText("."))
        vm.dispatchAction(.space)
        #expect(vm.activeModeName == ModeNames.numeric)
        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        #expect(vm.activeModeName == ModeNames.shifted)
    }

    @Test func returningFromDigitsMidSentenceStaysLowercase() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = "See you at 5 "

        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        #expect(vm.activeModeName == ModeNames.main)
    }

    /// Where a capital is due, the user may still ask for lowercase or caps
    /// lock; neither choice may be undone by the switch that makes it.
    @Test func switchingAmongLetterModesKeepsTheChosenCase() {
        let (vm, target) = makeAutoCapViewModel()
        target.documentContextBeforeInput = nil
        vm.refreshAutoCapitalization()

        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.capsLock)
        vm.handleGesture(.swipeDown, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.main)
        vm.handleGesture(.swipeUp, keyId: GridSlot.midRight, isReturn: false)
        vm.handleGesture(.swipeDown, keyId: GridSlot.midRight, isReturn: false)
        #expect(vm.activeModeName == ModeNames.main)
    }

    @Test(arguments: [("", ModeNames.shifted), ("Hallo wel", ModeNames.main)])
    func languageSwitchEngagesShiftWhereTheContextCallsForIt(context: String, expectedMode: String) {
        let defaults = InMemoryUserDefaults()
        LanguageSettings.saveEnabledLanguageIds(["de_DE", "en_US"], to: defaults)
        defaults.set(true, forKey: SettingsKey.autoCapitalizeEnabled.rawValue)
        let vm = KeyboardViewModel(userDefaults: defaults, shouldPersistSettings: false)
        let target = MockTextTarget()
        target.documentContextBeforeInput = context
        vm.bindTextInputTarget(target)
        vm.loadDefinition(for: "de_DE")
        vm.refreshAutoCapitalization()

        vm.handleGesture(.swipeRight, keyId: UtilitySlot.globe, isReturn: false)

        #expect(vm.currentDefinition?.id == "en_US")
        #expect(vm.activeModeName == expectedMode)
    }
}
