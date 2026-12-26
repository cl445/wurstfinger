//
//  DeleteSlideRestoreTests.swift
//  WurstfingerTests
//
//  Sliding back on the delete key restores what the slide deleted.
//

import Foundation
import Testing
@testable import WurstfingerApp

@Suite(.serialized)
struct DeleteSlideRestoreTests {
    private func slide(
        _ steps: [CGFloat], before: String?, after: String? = nil, languageId: String = "de_DE",
        lift: Bool = true
    ) throws -> (KeyboardViewModel, MockTextTarget) {
        let (vm, target) = makeViewModel(languageId: languageId)
        target.documentContextBeforeInput = before
        target.documentContextAfterInput = after
        try slide(steps, on: vm, lift: lift)
        return (vm, target)
    }

    private func slide(_ steps: [CGFloat], on vm: KeyboardViewModel, lift: Bool = true) throws {
        let key = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.delete))
        vm.handleSlide(key, phase: .began)
        for count in steps {
            vm.handleSlide(key, phase: .changed(deltaX: count * KeyboardConstants.DeleteGestures.dragStep))
        }
        if lift { vm.handleSlide(key, phase: .ended) }
    }

    @Test func slidingBackRestoresOneCharacterPerStep() throws {
        #expect(try slide([-3], before: "hello").1.documentContextBeforeInput == "he")
        #expect(try slide([-3, 1], before: "hello").1.documentContextBeforeInput == "hel")
        #expect(try slide([-3, 1, 1], before: "hello").1.documentContextBeforeInput == "hell")
        #expect(try slide([-3, 3], before: "hello").1.documentContextBeforeInput == "hello")
    }

    @Test func deletingAgainAfterRestoringKeepsTheOrder() throws {
        let (_, target) = try slide([-3, 2, -1, -1, 3], before: "hello")
        #expect(target.documentContextBeforeInput == "hello")
    }

    @Test func slidingPastTheStartOfTheFieldStillRestores() throws {
        #expect(try slide([-7, 2], before: "hello").1.documentContextBeforeInput == "he")
    }

    @Test func aRestoredSlideNeverDeletesForward() throws {
        let (_, target) = try slide([-2, 6], before: "hello", after: " world")
        #expect(target.documentContextBeforeInput == "hello")
        #expect(target.documentContextAfterInput == " world")
        // Travel with nothing left to restore is not owed on the way back.
        let (_, again) = try slide([-2, 6, -1], before: "hello")
        #expect(again.documentContextBeforeInput == "hell")
    }

    @Test func aSlideStartingRightDeletesForwardAsBefore() throws {
        let (_, target) = try slide([2, -1, 1], before: "hello", after: "world")
        #expect(target.documentContextBeforeInput == "hell")
        #expect(target.documentContextAfterInput == "ld")
    }

    @Test(arguments: [true, false])
    func liftingTheFingerForgetsTheDeletedText(isCancelled: Bool) throws {
        let (vm, target) = try slide([-2], before: "hello", lift: false)
        #expect(vm.deletedTextBuffer?.isEmpty == false)
        let key = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.delete))
        vm.handleSlide(key, phase: isCancelled ? .cancelled : .ended)
        #expect(vm.deletedTextBuffer == nil)
        try slide([2], on: vm)
        #expect(target.documentContextBeforeInput == "hel")
    }

    @Test(arguments: ["a👍🏽b", "a👨‍👩‍👧b", "cafe\u{301}s", "one\ntwo"])
    func wholeCharactersAndLineBreaksComeBack(text: String) throws {
        let count = CGFloat(text.count)
        let (_, target) = try slide([-count, count], before: text)
        #expect(target.documentContextBeforeInput == text)
    }

    @Test func restoredTextIsNotComposed() throws {
        // Typed through the pipeline, the w would turn the u into ư.
        let (_, target) = try slide([-1, 1], before: "uw", languageId: "vi_VN")
        #expect(target.documentContextBeforeInput == "uw")
    }

    @Test func aDeletedSelectionIsNotRestored() throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = "hello "
        target.selectedText = "world"
        try slide([-1, 2], on: vm)
        #expect(target.events == [.deleteBackward])
    }
}

/// The buffer against hosts whose context lags or differs from the plain case.
struct DeletedTextBufferTests {
    private func buffer(deleting contexts: [String?]) -> DeletedTextBuffer {
        var buffer = DeletedTextBuffer()
        for context in contexts {
            buffer.recordDeletion(context: context, selectedText: nil)
        }
        return buffer
    }

    @Test func aLaggingContextDelaysTheRestoration() {
        // The host reports "hello" for both deletions and catches up later.
        var buffer = buffer(deleting: ["hello", "hello"])
        #expect(buffer.takeRestorableText(context: "hello") == nil)
        #expect(buffer.takeRestorableText(context: "hell") == nil)
        #expect(buffer.takeRestorableText(context: "hel") == "l")
        // Still the state from before the restoration.
        #expect(buffer.takeRestorableText(context: "hel") == nil)
        #expect(buffer.takeRestorableText(context: "hell") == "o")
        #expect(buffer.isEmpty)
    }

    @Test func repeatedLettersAreNotRestoredTwice() {
        var buffer = buffer(deleting: ["aaaa", "aaa"])
        #expect(buffer.takeRestorableText(context: "aa") == "a")
        #expect(buffer.takeRestorableText(context: "aa") == nil)
        #expect(buffer.takeRestorableText(context: "aaa") == "a")
    }

    @Test func aHostWithoutContextRestoresNothing() {
        var buffer = buffer(deleting: [nil, nil])
        #expect(buffer.isEmpty)
        #expect(buffer.takeRestorableText(context: nil) == nil)
    }

    @Test func aHostThatShowsOneLineRestoresWithinIt() {
        // The previous line only becomes visible once the last letter is gone.
        var visible = buffer(deleting: ["b"])
        #expect(visible.takeRestorableText(context: "one\n") == "b")
        // Here a line break went unseen, so "b" no longer belongs at the cursor.
        var hidden = buffer(deleting: ["b", ""])
        #expect(hidden.takeRestorableText(context: "one") == nil)
        #expect(hidden.isEmpty)
    }

    @Test func aMarkDeletedOnItsOwnComesBackOnItsOwn() {
        // Devanagari कि: the host removes only the vowel sign.
        var buffer = buffer(deleting: ["\u{0915}\u{093F}"])
        let restored = buffer.takeRestorableText(context: "\u{0915}")
        #expect(restored.map { Array($0.unicodeScalars) } == ["\u{093F}"])
    }

    @Test func changedTextIsLeftAlone() {
        var buffer = buffer(deleting: ["hello"])
        #expect(buffer.takeRestorableText(context: "goodbye") == nil)
        #expect(buffer.takeRestorableText(context: "") == nil)
    }
}
