//
//  TelexTypingTests.swift
//  WurstfingerTests
//
//  Integration tests for the Vietnamese Telex input method end-to-end through
//  KeyboardViewModel: typing key gestures on the vi_VN layout should trigger
//  Telex composition (vowel shapes and syllable tones), not just commit the
//  raw letters.
//
//  vi_VN center grid (taps):  a n i / h o r / t e s
//  → topLeft = "a", center = "o", bottomRight = "s", center ↓ = "d".
//

import Foundation
import Testing
@testable import WurstfingerApp

@Suite(.serialized)
struct TelexTypingTests {
    /// Doubling a vowel composes its circumflex (a + a → â).
    @Test func doublingVowelComposesCircumflex() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")

        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false) // a
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false) // a → â

        #expect(target.documentContextBeforeInput == "â")
    }

    /// Doubling "o" composes ô (independent vowel, via the center key).
    @Test func doublingOComposesOCircumflex() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")

        vm.handleGesture(.tap, keyId: GridSlot.center, isReturn: false) // o
        vm.handleGesture(.tap, keyId: GridSlot.center, isReturn: false) // o → ô

        #expect(target.documentContextBeforeInput == "ô")
    }

    /// The "s" key applies the acute tone to the preceding vowel (a + s → á).
    @Test func toneKeyAppliesAcuteAccent() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")

        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false) // a
        vm.handleGesture(.tap, keyId: GridSlot.bottomRight, isReturn: false) // s → á

        #expect(target.documentContextBeforeInput == "á")
    }

    /// Doubling "d" composes the đ consonant (d is the center down-swipe).
    @Test func doublingDComposesDStroke() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")

        vm.handleGesture(.swipeDown, keyId: GridSlot.center, isReturn: false) // d
        vm.handleGesture(.swipeDown, keyId: GridSlot.center, isReturn: false) // d → đ

        #expect(target.documentContextBeforeInput == "đ")
    }

    /// Whole keystroke sequences, not precomposed fixtures: a tone may come
    /// after a final consonant, or before the rest of its syllable is known.
    @Test(arguments: [
        ("Tieengs Vieetj", "Tiếng Việt"), ("dduwowngf", "đường"), ("nuowcs", "nước"),
        ("hoangf", "hoàng"), ("hoafng", "hoàng"), ("hofang", "hoàng"),
        ("hoaf", "hòa"), ("khoer", "khỏe"), ("thuys", "thúy"), ("mair", "mải"), ("ngoais", "ngoái"),
        ("nguyeenx", "nguyễn"), ("quowr", "quở"), ("buowir", "bưởi"),
        ("quas", "quá"), ("quoocs", "quốc"), ("giaf", "già"), ("ginf", "gìn"),
        ("muoosi", "muối"), ("asw", "ắ"), ("TOANS", "TOÁN"),
        ("toanfs", "toán"), ("toansz", "toan"), ("tieengsz", "tiêng"), ("toanss", "toans"),
        ("a s", "a s"), ("an,s", "an,s"), ("an1s", "an1s"), ("an🙂s", "an🙂s"),
    ])
    func typingSyllable(keys: String, expected: String) {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        for key in keys {
            vm.dispatchAction(.commitText(String(key)))
        }
        #expect(target.documentContextBeforeInput == expected)
    }

    @Test func standaloneWGestureCanBeEscaped() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        vm.handleGesture(.swipeUp, keyId: GridSlot.bottomCenter, isReturn: false)
        #expect(target.documentContextBeforeInput == "ư")
        // Hosts can report either nil or empty text at the end of the field.
        target.documentContextAfterInput = ""
        vm.handleGesture(.swipeUp, keyId: GridSlot.bottomCenter, isReturn: false)
        #expect(target.documentContextBeforeInput == "w")
    }

    @Test(arguments: [
        ("twf", "từ"), ("wweb", "web"), ("W", "Ư"), ("Wweb", "Web"), ("WW", "W"), ("wW", "w"),
        ("aw ow uw uow", "ă ơ ư ươ"), ("aww oww uww", "aw ow uw"), ("www", "www"),
        ("WWW", "WWW"), ("wwoww", "wow"),
    ])
    func standaloneWTyping(keys: String, expected: String) {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        for key in keys {
            vm.dispatchAction(.commitText(String(key)))
        }
        #expect(target.documentContextBeforeInput == expected)
    }

    /// `w` types `ư` only where a syllable can still start its vowel.
    @Test(arguments: [
        "new", "news", "view", "review", "crew", "kiwi", "few", "jewel", "meow", "runway", "unwind", "kw", "qwt",
        "5kWh", "NEW", "www.kiwi",
    ])
    func wOutsideAVietnameseNucleusStaysLiteral(word: String) {
        #expect(typed(word) == word)
    }

    @Test(arguments: [
        ("tw", "tư"), ("ngw", "ngư"), ("ddwngf", "đừng"), ("giwx", "giữ"), ("gixw", "giữ"), ("giww", "giw"),
    ])
    func wStartsANucleus(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    /// `w` shapes the whole nucleus, wherever in the syllable it is typed.
    @Test(arguments: [
        ("muaw", "mưa"), ("chuaw", "chưa"), ("CHUAW", "CHƯA"), ("luuw", "lưu"), ("huuw", "hưu"),
        ("nguoiwf", "người"), ("nguoifw", "người"), ("muoiw", "mươi"), ("ruouwj", "rượu"), ("moiws", "mới"),
        ("guiwr", "gửi"), ("giuowngf", "giường"), ("quaw", "quă"), ("quowr", "quở"),
        ("dduwong", "đương"), ("dduwongf", "đường"), ("nguwoif", "người"), ("DDUWONG", "ĐƯƠNG"),
        ("hoangw", "hoăng"), ("truongwf", "trường"), ("truongfw", "trường"), ("trangws", "trắng"), ("banhw", "banhw"),
        ("oow", "ơ"), ("aaw", "ă"), ("Uow", "Ươ"), ("uOw", "ưƠ"), ("aow", "aow"), ("muooiw", "mươi"),
    ])
    func wShapesTheWholeNucleus(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test(arguments: [
        ("thuowr", "thuở"), ("thuwowr", "thuở"), ("huow", "huơ"), ("khuow", "khuơ"), ("THUOWR", "THUỞ"),
        ("thuowng", "thương"), ("thuowngf", "thường"), ("thuowfng", "thường"), ("huowu", "hươu"), ("huowng", "hương"),
        ("khuowu", "khươu"), ("huowi", "hươi"), ("thuongw", "thương"), ("chuow", "chươ"), ("nhuow", "nhươ"),
    ])
    func openUoAfterHKhThHooksOnlyTheO(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    @Test(arguments: [
        ("uoww", "uow"), ("duoww", "duow"), ("UOWW", "UOW"), ("uowws", "uows"), ("thuoww", "thuow"),
        ("muaww", "muaw"), ("luuww", "luuw"), ("honww", "honw"), ("moiww", "moiw"),
    ])
    func repeatedWRestoresTheTypedLetters(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    /// Every onset and coda of the spelling tables carries a tone typed last.
    @Test(arguments: [
        "", "b", "c", "ch", "d", "đ", "g", "gh", "h", "k", "kh", "l", "m", "n", "ng", "ngh", "nh",
        "p", "ph", "q", "r", "s", "t", "th", "tr", "v", "x",
    ])
    func validOnsetAcceptsToneAfterCoda(onset: String) {
        #expect(typed("ans", after: onset) == onset + "án")
    }

    @Test(arguments: ["", "c", "ch", "m", "n", "ng", "nh", "p", "t"])
    func validCodaAcceptsTone(coda: String) {
        #expect(typed("ta" + coda + "s") == "tá" + coda)
    }

    @Test(arguments: [
        ("nghieengs", "nghiếng"), ("trangs", "tráng"),
        ("fans", "fans"), ("blans", "blans"), ("wwans", "wans"), // no Vietnamese onset
        ("cards", "cảds"), ("bangks", "bangks"), ("talks", "talks"), // no Vietnamese coda
    ])
    func toneAfterCodaNeedsAValidSyllable(keys: String, expected: String) {
        #expect(typed(keys) == expected)
    }

    /// The letters before the caret match; only the text behind it moved on.
    @Test func changedTextAfterCaretDoesNotEscapeAnUnrelatedHorn() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        target.documentContextAfterInput = "a"
        vm.dispatchAction(.commitText("w"))
        target.documentContextAfterInput = "b"
        vm.dispatchAction(.commitText("w"))
        #expect(target.documentContextBeforeInput == "uw")
    }

    /// A host that never reports context: the shortcut works in the
    /// empty field, and later keys stay literal.
    @Test(arguments: [
        ("w", "ư"), ("ww", "ưw"), ("www", "ưww"), ("new", "new"), ("a w", "a w"), ("news view", "news view"),
    ])
    func typingWithoutDocumentContext(keys: String, expected: String) {
        let (vm, _) = makeViewModel(languageId: "vi_VN")
        let target = ContextlessTextTarget()
        vm.bindTextInputTarget(target)
        for key in keys {
            vm.dispatchAction(.commitText(String(key)))
        }
        #expect(target.text == expected)
    }

    /// Nothing proves there that the caret still stands behind the `ư`, or
    /// that the host accepted it, so a second `w` must not delete anything.
    @Test func repeatedWWithoutDocumentContextDeletesNothing() {
        let (vm, _) = makeViewModel(languageId: "vi_VN")
        let target = ContextlessTextTarget()
        vm.bindTextInputTarget(target)
        vm.dispatchAction(.commitText("w"))
        target.text = "ab"
        vm.dispatchAction(.commitText("w"))
        #expect(target.text == "abw")
    }

    /// The way to a leading `w` in such a field: delete the `ư`, type it again.
    @Test func retypedWWithoutDocumentContextStaysLiteral() {
        let (vm, _) = makeViewModel(languageId: "vi_VN")
        let target = ContextlessTextTarget()
        vm.bindTextInputTarget(target)
        vm.dispatchAction(.commitText("w"))
        vm.dispatchAction(.deleteBackward)
        vm.dispatchAction(.commitText("w"))
        #expect(target.text == "w")
    }

    @Test func withheldContextIsForgottenInAnotherField() {
        let (vm, _) = makeViewModel(languageId: "vi_VN")
        let target = ContextlessTextTarget()
        target.documentIdentifier = UUID()
        vm.bindTextInputTarget(target)
        vm.dispatchAction(.commitText("n"))
        target.text = ""
        target.documentIdentifier = UUID()
        vm.dispatchAction(.commitText("w"))
        #expect(target.text == "ư")
    }

    /// A chat field emptied by its Send button reports no context, like a
    /// contextless host, but its context was visible after the last key.
    @Test(arguments: ["w", "n"])
    func clearedFieldStartsWithAHornAgain(key: String) {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        vm.dispatchAction(.commitText(key))
        target.documentContextBeforeInput = nil
        vm.dispatchAction(.commitText("w"))
        #expect(target.documentContextBeforeInput == "ư")
    }

    /// Hosts may report no context at the start of a paragraph.
    @Test func emptyContextAfterALineBreakIsNotWithheld() {
        let (vm, _) = makeViewModel(languageId: "vi_VN")
        let target = ContextlessTextTarget()
        vm.bindTextInputTarget(target)
        vm.dispatchAction(.commitText("\n"))
        vm.dispatchAction(.commitText("w"))
        #expect(target.text == "\nư")
    }

    @Test func interveningEditsDisarmStandaloneW() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        vm.dispatchAction(.commitText("w"))
        vm.dispatchAction(.commitText("n"))
        vm.dispatchAction(.deleteBackward)
        vm.dispatchAction(.commitText("w"))
        #expect(target.documentContextBeforeInput == "uw") // ordinary undo on an existing ư
    }

    @Test func caretMoveDoesNotEscapeAnUnrelatedHorn() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        vm.dispatchAction(.commitText("w"))
        target.documentContextBeforeInput = "tư"
        vm.dispatchAction(.commitText("w"))
        #expect(target.documentContextBeforeInput == "tuw")
    }

    @Test func fieldSwitchDoesNotEscapeAnIdenticalHorn() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        target.documentIdentifier = UUID()
        vm.dispatchAction(.commitText("w"))
        target.documentIdentifier = UUID() // new field, same visible text on both sides
        vm.dispatchAction(.commitText("w"))
        #expect(target.documentContextBeforeInput == "uw")
    }

    @Test func selectedTextAndMultiCharacterCommitsKeepLiteralW() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        vm.dispatchAction(.commitText("w"))
        target.selectedText = "selection"
        vm.dispatchAction(.commitText("w"))
        vm.dispatchAction(.commitText("ww"))
        #expect(target.documentContextBeforeInput == "ưwww")
        #expect(!target.events.contains(.deleteBackward))
    }

    @Test func standaloneWDoesNotApplyToOtherLanguages() {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        vm.dispatchAction(.commitText("w"))
        vm.dispatchAction(.commitText("w"))
        #expect(target.documentContextBeforeInput == "ww")
    }

    @Test func toneAtCursorRewritesOnlyChangedSuffix() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        target.documentContextBeforeInput = "🙂 tie\u{302}ng"
        target.documentContextAfterInput = "!"
        vm.dispatchAction(.commitText("s"))
        #expect(target.events == [.deleteBackward, .deleteBackward, .deleteBackward, .insertText("ếng")])
        #expect(target.documentContextBeforeInput == "🙂 tiếng")
        #expect(target.documentContextAfterInput == "!")
    }

    @Test func selectedTextIsReplacedByLiteralToneKey() {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        target.documentContextBeforeInput = "tiêng"
        target.selectedText = "word"
        vm.dispatchAction(.commitText("s"))
        #expect(target.events == [.insertText("s")])
        #expect(target.documentContextBeforeInput == "tiêngs")
    }

    /// A non-Telex language (de_DE) does NOT apply Telex composition — typing
    /// "a" then "a" yields "aa", guarding against the middleware misfiring.
    @Test func telexDoesNotApplyForNonTelexLanguage() {
        let (vm, target) = makeViewModel(languageId: "de_DE")

        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false) // a
        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false) // a

        #expect(target.documentContextBeforeInput == "aa")
    }

    /// Text on the vi_VN layout after typing `keys` behind `context`.
    private func typed(_ keys: String, after context: String? = nil) -> String? {
        let (vm, target) = makeViewModel(languageId: "vi_VN")
        target.documentContextBeforeInput = context
        for key in keys {
            vm.dispatchAction(.commitText(String(key)))
        }
        return target.documentContextBeforeInput
    }
}

/// A host that accepts edits but never reports the text around the caret.
private final class ContextlessTextTarget: TextInputTarget {
    var text = ""
    var documentIdentifier: UUID?
    let documentContextBeforeInput: String? = nil
    let documentContextAfterInput: String? = nil
    let selectedText: String? = nil
    let hasFullAccess = false

    func insertText(_ text: String) {
        self.text += text
    }

    func deleteBackward() {
        _ = text.popLast()
    }

    func adjustTextPosition(byCharacterOffset _: Int) {}
}
