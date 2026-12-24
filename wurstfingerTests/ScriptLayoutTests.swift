//
//  ScriptLayoutTests.swift
//  WurstfingerTests
//
//  Script-specific characters of the non-Latin layouts, driven end-to-end
//  through the pipeline (makeViewModel + handleGesture) so the binding, the
//  resolver chain and the circle-gesture fallback are all covered.
//

import Foundation
import Testing
@testable import WurstfingerApp

private func inserts(_ target: MockTextTarget) -> [String] {
    target.events.compactMap { if case let .insertText(t) = $0 { t } else { nil } }
}

// MARK: - Thai

struct ThaiLayoutTests {
    /// The reference's center returns live on the circle gesture. ฬ ฒ ฑ ฏ have
    /// no other position in the layout.
    @Test func circleGestureTypesTheReferenceCenterReturns() {
        let (vm, target) = makeViewModel(languageId: "th_TH")

        vm.handleGesture(.circularClockwise, keyId: GridSlot.topLeft, isReturn: false)
        vm.handleGesture(.circularClockwise, keyId: GridSlot.bottomLeft, isReturn: false)
        vm.handleGesture(.circularClockwise, keyId: GridSlot.bottomCenter, isReturn: false)
        vm.handleGesture(.circularClockwise, keyId: GridSlot.bottomRight, isReturn: false)

        #expect(inserts(target) == ["ฬ", "ฒ", "ฑ", "ฏ"])
    }

    /// Both directions carry the same binding — otherwise the wrong-direction
    /// circle falls into the uppercase fallback, which is the identity here.
    @Test func bothCircleDirectionsProduceTheSameConsonant() {
        let (vm, target) = makeViewModel(languageId: "th_TH")

        vm.handleGesture(.circularCounterclockwise, keyId: GridSlot.topLeft, isReturn: false)

        #expect(inserts(target) == ["ฬ"])
    }

    @Test func bahtSignRidesTheThoThahanReturnSwipe() {
        let (vm, target) = makeViewModel(languageId: "th_TH")

        vm.handleGesture(.swipeLeft, keyId: GridSlot.midRight, isReturn: false)
        vm.handleGesture(.swipeLeft, keyId: GridSlot.midRight, isReturn: true)

        #expect(inserts(target) == ["ท", "฿"])
    }
}

// MARK: - Japanese kana

struct KanaLayoutTests {
    @Test func hiraganaTypesIdeographicCommaAndFullStop() {
        let (vm, target) = makeViewModel(languageId: "ja_JP")

        vm.handleGesture(.swipeDown, keyId: GridSlot.bottomCenter, isReturn: false)
        vm.handleGesture(.swipeDownLeft, keyId: GridSlot.bottomCenter, isReturn: false)

        #expect(inserts(target) == ["。", "、"])
    }

    /// The Latin marks that 、 and 。 displace stay one return swipe away.
    @Test func hiraganaKeepsLatinPunctuationOnTheReturnSwipe() {
        let (vm, target) = makeViewModel(languageId: "ja_JP")

        vm.handleGesture(.swipeDown, keyId: GridSlot.bottomCenter, isReturn: true)
        vm.handleGesture(.swipeDownLeft, keyId: GridSlot.bottomCenter, isReturn: true)

        #expect(inserts(target) == [".", ","])
    }

    @Test func katakanaTypesIdeographicCommaAndFullStop() {
        let (vm, target) = makeViewModel(languageId: "ja_JP_katakana")

        vm.handleGesture(.swipeDown, keyId: GridSlot.bottomCenter, isReturn: false)
        vm.handleGesture(.swipeDownLeft, keyId: GridSlot.bottomCenter, isReturn: false)

        #expect(inserts(target) == ["。", "、"])
    }

    /// Small kana sit on the return swipe of their full-size counterpart; ぃ is
    /// the い key's circle output.
    @Test func hiraganaReturnSwipesTypeSmallKana() {
        let (vm, target) = makeViewModel(languageId: "ja_JP")

        vm.handleGesture(.swipeDown, keyId: GridSlot.topLeft, isReturn: true)
        vm.handleGesture(.swipeUp, keyId: GridSlot.center, isReturn: true)
        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.midRight, isReturn: true)
        vm.handleGesture(.swipeRight, keyId: GridSlot.bottomLeft, isReturn: true)
        vm.handleGesture(.swipeUp, keyId: GridSlot.bottomRight, isReturn: true)
        vm.handleGesture(.swipeLeft, keyId: GridSlot.bottomRight, isReturn: true)
        vm.handleGesture(.swipeDownLeft, keyId: GridSlot.bottomRight, isReturn: true)
        vm.handleGesture(.circularClockwise, keyId: GridSlot.topRight, isReturn: false)

        #expect(inserts(target) == ["ゃ", "ぁ", "ゅ", "ぅ", "ぇ", "ょ", "ぉ", "ぃ"])
    }

    @Test func katakanaSmallKanaAreDerivedFromHiragana() {
        let (vm, target) = makeViewModel(languageId: "ja_JP_katakana")

        vm.handleGesture(.swipeDown, keyId: GridSlot.topLeft, isReturn: true)
        vm.handleGesture(.swipeUp, keyId: GridSlot.center, isReturn: true)
        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.midRight, isReturn: true)
        vm.handleGesture(.swipeRight, keyId: GridSlot.bottomLeft, isReturn: true)
        vm.handleGesture(.swipeUp, keyId: GridSlot.bottomRight, isReturn: true)
        vm.handleGesture(.swipeLeft, keyId: GridSlot.bottomRight, isReturn: true)
        vm.handleGesture(.swipeDownLeft, keyId: GridSlot.bottomRight, isReturn: true)
        vm.handleGesture(.circularClockwise, keyId: GridSlot.topRight, isReturn: false)
        // ヮ has no hiragana counterpart on this key, so it is layered on.
        vm.handleGesture(.swipeDown, keyId: GridSlot.midLeft, isReturn: true)

        #expect(inserts(target) == ["ャ", "ァ", "ュ", "ゥ", "ェ", "ョ", "ォ", "ィ", "ヮ"])
    }

    @Test(arguments: ["ja_JP", "ja_JP_katakana"])
    func cornerBracketsSitOnTheTopCornerKeys(id: String) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.handleGesture(.swipeUp, keyId: GridSlot.topLeft, isReturn: false)
        vm.handleGesture(.swipeUp, keyId: GridSlot.topRight, isReturn: false)

        #expect(inserts(target) == ["「", "」"])
    }

    @Test(arguments: ["ja_JP", "ja_JP_katakana"])
    func kanaSeparatorKeepsTheColonOnItsReturnSwipe(id: String) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.handleGesture(.swipeDownRight, keyId: GridSlot.bottomCenter, isReturn: false)
        vm.handleGesture(.swipeDownRight, keyId: GridSlot.bottomCenter, isReturn: true)

        #expect(inserts(target) == ["・", ":"])
    }

    /// The voiced iteration mark is the reference's return output on ゝ,
    /// like the small kana on their full-size counterparts.
    @Test func hiraganaIterationMarkVoicesOnTheReturnSwipe() {
        let (vm, target) = makeViewModel(languageId: "ja_JP")

        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.bottomLeft, isReturn: false)
        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.bottomLeft, isReturn: true)

        #expect(inserts(target) == ["ゝ", "ゞ"])
    }

    @Test func katakanaIterationMarkIsDerivedFromHiragana() {
        let (vm, target) = makeViewModel(languageId: "ja_JP_katakana")

        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.bottomLeft, isReturn: false)
        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.bottomLeft, isReturn: true)

        #expect(inserts(target) == ["ヽ", "ヾ"])
    }

    /// The ゛ key voices the iteration mark like a consonant, so both kana
    /// combine tables must carry the entry the global table already has.
    @Test(arguments: [("ja_JP", "ゝ", "ゞ"), ("ja_JP_katakana", "ヽ", "ヾ")])
    func dakutenKeyVoicesTheIterationMark(id: String, plain: String, voiced: String) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.dispatchAction(.commitText(plain))
        vm.dispatchAction(.commitText("゛"))

        #expect(target.documentContextBeforeInput == voiced)
    }

    /// The ellipsis that 。 displaced from the full stop's return swipe stays
    /// reachable in numeric mode, which inherits the Latin punctuation
    /// bindings unchanged.
    @Test(arguments: ["ja_JP", "ja_JP_katakana"])
    func ellipsisStaysOnTheNumericModeReturnSwipe(id: String) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        vm.handleGesture(.swipeDown, keyId: GridSlot.bottomCenter, isReturn: true)

        #expect(inserts(target) == ["…"])
    }
}

// MARK: - Arabic script

struct ArabicScriptLayoutTests {
    static let ids = ["ar", "fa_IR", "ur"]

    /// Slot and gesture of every mark `ScriptPunctuation.arabicScript` places.
    static let punctuationPositions: [(slot: String, gesture: GestureType)] = [
        (GridSlot.topRight, .swipeLeft),
        (GridSlot.bottomCenter, .swipeDownLeft),
        (GridSlot.bottomRight, .swipeDownLeft),
        (GridSlot.bottomLeft, .swipeRight),
    ]

    @Test(arguments: ArabicScriptLayoutTests.ids)
    func layoutsUseArabicPunctuation(id: String) {
        let (vm, target) = makeViewModel(languageId: id)

        for position in Self.punctuationPositions {
            vm.handleGesture(position.gesture, keyId: position.slot, isReturn: false)
        }

        #expect(inserts(target) == ["؟", "،", "؛", "٭"], "[\(id)] Latin punctuation in right-to-left text")
    }

    @Test(arguments: ArabicScriptLayoutTests.ids)
    func displacedLatinPunctuationStaysOnTheReturnSwipe(id: String) {
        let (vm, target) = makeViewModel(languageId: id)

        for position in Self.punctuationPositions {
            vm.handleGesture(position.gesture, keyId: position.slot, isReturn: true)
        }

        #expect(inserts(target) == ["?", ",", ";", "*"], "[\(id)] displaced Latin mark is unreachable")
    }

    /// The dagger that ٭ displaced from the asterisk's return swipe (the
    /// reference keeps ٭ → † in the letter modes) stays reachable in numeric
    /// mode, which inherits the Latin punctuation bindings unchanged.
    @Test(arguments: ArabicScriptLayoutTests.ids)
    func daggerStaysOnTheNumericModeReturnSwipe(id: String) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        vm.handleGesture(.swipeRight, keyId: GridSlot.bottomLeft, isReturn: true)

        #expect(inserts(target) == ["†"], "[\(id)] † lost with the letter-mode asterisk")
    }

    /// The three layouts share one punctuation table, so they cannot drift.
    @Test func punctuationPositionsCannotDriftApart() throws {
        let modes = try Self.ids.map { id in
            try #require(KeyboardRegistry.load(id: id)?.mode(ModeNames.main), "no main mode for \(id)")
        }

        for position in Self.punctuationPositions {
            let bindings = modes.map { $0.key(for: position.slot)?.bindings[position.gesture] }
            let reference = try #require(
                bindings.first ?? nil,
                "\(position.slot) \(position.gesture) is unbound in \(Self.ids[0])"
            )
            #expect(
                bindings.allSatisfy { $0?.action == reference.action },
                "\(position.slot) \(position.gesture) differs between the Arabic-script layouts"
            )
            #expect(
                bindings.allSatisfy { $0?.returnAction == reference.returnAction },
                "\(position.slot) \(position.gesture) return differs between the Arabic-script layouts"
            )
        }
    }

    /// ہ is one of the most frequent Urdu letters and takes the tap; ھ and the
    /// Arabic ه each keep one gesture on the same key.
    @Test func urduTypesAllThreeHehsOnOneKey() {
        let (vm, target) = makeViewModel(languageId: "ur")

        vm.handleGesture(.tap, keyId: GridSlot.topLeft, isReturn: false)
        vm.handleGesture(.swipeUpRight, keyId: GridSlot.topLeft, isReturn: false)
        vm.handleGesture(.circularClockwise, keyId: GridSlot.topLeft, isReturn: false)
        vm.handleGesture(.circularCounterclockwise, keyId: GridSlot.topLeft, isReturn: false)

        #expect(inserts(target) == ["ہ", "ھ", "ه", "ه"])
    }

    /// Only Urdu ends a sentence with ۔; Arabic and Persian write the Western
    /// full stop.
    @Test(arguments: [("ur", ["۔", "."]), ("ar", [".", "…"]), ("fa_IR", [".", "…"])])
    func fullStopFollowsTheLanguage(id: String, expected: [String]) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.handleGesture(.swipeDown, keyId: GridSlot.bottomCenter, isReturn: false)
        vm.handleGesture(.swipeDown, keyId: GridSlot.bottomCenter, isReturn: true)

        #expect(inserts(target) == expected)
    }

    @Test func urduEllipsisStaysOnTheNumericModeReturnSwipe() {
        let (vm, target) = makeViewModel(languageId: "ur")

        vm.handleGesture(.tap, keyId: UtilitySlot.symbols, isReturn: false)
        vm.handleGesture(.swipeDown, keyId: GridSlot.bottomCenter, isReturn: true)

        #expect(inserts(target) == ["…"])
    }

    /// Standard Persian and Urdu orthography needs the half-space inside words.
    @Test(arguments: ["fa_IR", "ur"])
    func persianAndUrduTatweelReturnTypesZeroWidthNonJoiner(id: String) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.handleGesture(.swipeRight, keyId: GridSlot.topLeft, isReturn: false)
        vm.handleGesture(.swipeRight, keyId: GridSlot.topLeft, isReturn: true)

        #expect(inserts(target) == ["ـ", "\u{200C}"])
    }
}

// MARK: - Hindi

struct HindiLayoutTests {
    @Test func rupeeSignIsTypable() {
        let (vm, target) = makeViewModel(languageId: "hi_IN")

        vm.handleGesture(.swipeLeft, keyId: GridSlot.bottomCenter, isReturn: false)

        #expect(inserts(target) == ["₹"])
    }
}

// MARK: - Hebrew

struct HebrewPunctuationTests {
    @Test func gereshAndGershayimAreTypable() {
        let (vm, target) = makeViewModel(languageId: "he_IL")

        vm.handleGesture(.swipeUpRight, keyId: GridSlot.bottomCenter, isReturn: false)
        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.bottomCenter, isReturn: false)

        #expect(inserts(target) == ["׳", "״"])
    }

    @Test func latinQuotesStayOnTheReturnSwipe() {
        let (vm, target) = makeViewModel(languageId: "he_IL")

        vm.handleGesture(.swipeUpRight, keyId: GridSlot.bottomCenter, isReturn: true)
        vm.handleGesture(.swipeUpLeft, keyId: GridSlot.bottomCenter, isReturn: true)

        #expect(inserts(target) == ["'", "\""])
    }
}

// MARK: - Local currency and Catalan

struct LocalSymbolTests {
    @Test(arguments: [
        ("ru_RU", GestureType.swipeUp, "₽"), ("uk_UA", .swipeUp, "₴"), ("he_IL", .swipeUp, "₪"),
        ("ca_ES", .swipeUpRight, "·"),
    ])
    func symbolSitsOnTheTopLeftKey(id: String, gesture: GestureType, symbol: String) {
        let (vm, target) = makeViewModel(languageId: id)

        vm.handleGesture(gesture, keyId: GridSlot.topLeft, isReturn: false)

        #expect(inserts(target) == [symbol])
    }

    /// The middle dot sits between two l, so it must not consume a one-shot shift
    /// or break up a caps-lock word (COL·LEGI).
    @Test func middleDotKeepsCapsLock() {
        let (vm, target) = makeViewModel(languageId: "ca_ES")
        vm.switchToMode(ModeNames.capsLock)

        vm.handleGesture(.swipeUpRight, keyId: GridSlot.topLeft, isReturn: false)

        #expect(inserts(target) == ["·"])
        #expect(vm.activeModeName == ModeNames.capsLock)
    }
}
