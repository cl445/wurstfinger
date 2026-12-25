//
//  SlideGestureStateTests.swift
//  WurstfingerTests
//
//  Tests for the SlideGestureState machine backing SlideGestureHandler:
//  tap/slide classification (including vertical drags) and recovery from
//  system touch cancellation. These need no SwiftUI rendering.
//

import CoreGraphics
import Foundation
import Testing
@testable import WurstfingerApp

struct SlideGestureStateTests {
    /// Space-bar activation threshold used throughout these tests.
    private let threshold = KeyboardConstants.SpaceGestures.dragActivationThreshold

    // MARK: - Basic classification

    @Test func firstChangeReportsTouchDown() {
        var state = SlideGestureState()
        let update = state.handleChanged(
            translation: CGSize(width: 1, height: 0), configuration: .moveCursor
        )
        #expect(update.isTouchDown)
        let second = state.handleChanged(
            translation: CGSize(width: 2, height: 0), configuration: .moveCursor
        )
        #expect(!second.isTouchDown)
    }

    @Test func smallMovementEndsAsTap() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 2, height: 2), configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: 2, height: 2), configuration: .moveCursor
        )
        #expect(phase == .tap)
    }

    @Test func horizontalDragBeyondThresholdSlides() {
        var state = SlideGestureState()
        let update = state.handleChanged(
            translation: CGSize(width: threshold + 4, height: 0),
            configuration: .moveCursor
        )
        // Anchored at the threshold crossing: the overshoot is reported
        // immediately instead of being dropped.
        #expect(update.phases == [.began, .changed(deltaX: 4)])
        let stepped = CGSize(width: threshold + KeyboardConstants.SpaceGestures.dragStep + 4, height: 0)
        _ = state.handleChanged(translation: stepped, configuration: .moveCursor)
        #expect(state.handleEnded(translation: stepped, configuration: .moveCursor) == .ended)
    }

    /// A slide that latched but lifted before its first cursor step was a
    /// press with a drifting thumb.
    @Test func slideWithoutAStepEndsAsATap() {
        var state = SlideGestureState()
        let translation = CGSize(width: threshold + 4, height: 0)
        _ = state.handleChanged(translation: translation, configuration: .moveCursor)
        #expect(state.handleEnded(translation: translation, configuration: .moveCursor) == .tap)
    }

    // MARK: - Vertical drags are not taps (Bug 2)

    @Test func verticalFlickIsNotATap() {
        var state = SlideGestureState()
        // 80 pt vertical flick with almost no horizontal travel: previously
        // classified as a tap (space inserted / character deleted).
        _ = state.handleChanged(
            translation: CGSize(width: 2, height: 40), configuration: .moveCursor
        )
        _ = state.handleChanged(
            translation: CGSize(width: 2, height: 80), configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: 2, height: 80), configuration: .moveCursor
        )
        #expect(phase == nil)
    }

    @Test func diagonalDisplacementBeyondTapToleranceIsNotATap() {
        var state = SlideGestureState()
        let excursion = SlideGestureConfiguration.moveCursor.tapTolerance + 1
        let translation = CGSize(width: excursion, height: excursion)
        _ = state.handleChanged(translation: translation, configuration: .moveCursor)
        let phase = state.handleEnded(translation: translation, configuration: .moveCursor)
        #expect(phase == nil)
    }

    /// Past the distance at which a slide could latch, but still within what a
    /// drifting press covers.
    @Test func smallDiagonalDriftIsATap() {
        var state = SlideGestureState()
        let translation = CGSize(width: threshold * 0.75, height: threshold * 0.75)
        _ = state.handleChanged(translation: translation, configuration: .moveCursor)
        let phase = state.handleEnded(translation: translation, configuration: .moveCursor)
        #expect(phase == .tap)
    }

    // MARK: - Vertical up-swipes (label visibility toggles)

    /// Space-bar up-swipe classification threshold.
    private let upThreshold = KeyboardConstants.SpaceGestures.swipeUpActivationThreshold

    @Test func upSwipeBeyondThresholdClassifiesAsSwipeUp() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 2, height: -upThreshold), configuration: .moveCursor
        )
        _ = state.handleChanged(
            translation: CGSize(width: 2, height: -upThreshold - 30), configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: 2, height: -upThreshold - 30), configuration: .moveCursor
        )
        #expect(phase == .swipeUp(isReturn: false))
    }

    @Test func upSwipeReturningToOriginClassifiesAsReturn() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 0, height: -upThreshold - 30), configuration: .moveCursor
        )
        _ = state.handleChanged(
            translation: CGSize(width: 0, height: -4), configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: 0, height: -4), configuration: .moveCursor
        )
        // Ends near the origin (below the tap threshold!) but the peak makes
        // it a return-up swipe, not a tap.
        #expect(phase == .swipeUp(isReturn: true))
    }

    @Test func upSwipeWithHorizontalDriftStaysAnUpSwipe() {
        var state = SlideGestureState()
        // A natural upward flick drifts sideways beyond the (small) slide
        // threshold. While the vertical axis dominates, the cursor slide must
        // not latch — previously this became a cursor slide and the toggle
        // never fired.
        let drift = threshold + 4
        let first = state.handleChanged(
            translation: CGSize(width: drift, height: -drift - 6), configuration: .moveCursor
        )
        #expect(first.phases.isEmpty)
        let second = state.handleChanged(
            translation: CGSize(width: drift, height: -upThreshold - 20),
            configuration: .moveCursor
        )
        #expect(second.phases.isEmpty)
        let phase = state.handleEnded(
            translation: CGSize(width: drift, height: -upThreshold - 20),
            configuration: .moveCursor
        )
        #expect(phase == .swipeUp(isReturn: false))
    }

    @Test func horizontalDominanceStillActivatesSlideAfterVerticalWobble() {
        var state = SlideGestureState()
        // Contact wobble where the vertical axis briefly dominates must not
        // block a genuine cursor slide once the horizontal axis takes over.
        let wobble = state.handleChanged(
            translation: CGSize(width: threshold, height: -threshold - 2),
            configuration: .moveCursor
        )
        #expect(wobble.phases.isEmpty)
        let sliding = state.handleChanged(
            translation: CGSize(width: threshold * 3, height: -threshold - 2),
            configuration: .moveCursor
        )
        #expect(sliding.phases.first == .began)
        let phase = state.handleEnded(
            translation: CGSize(width: threshold * 3, height: -threshold - 2),
            configuration: .moveCursor
        )
        #expect(phase == .ended)
    }

    @Test func returnUpSwipeOvershootingOriginIsStillAReturn() {
        var state = SlideGestureState()
        // Fast return swipes routinely overshoot past the starting point.
        // Measured as absolute distance from the origin this looked like a
        // plain up-swipe and toggled the wrong label group.
        _ = state.handleChanged(
            translation: CGSize(width: 0, height: -upThreshold - 10), configuration: .moveCursor
        )
        _ = state.handleChanged(
            translation: CGSize(width: 0, height: 20), configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: 0, height: 20), configuration: .moveCursor
        )
        #expect(phase == .swipeUp(isReturn: true))
    }

    @Test func upSwipeBelowThresholdIsIgnored() {
        var state = SlideGestureState()
        let translation = CGSize(width: 0, height: -upThreshold + 4)
        _ = state.handleChanged(translation: translation, configuration: .moveCursor)
        let phase = state.handleEnded(translation: translation, configuration: .moveCursor)
        #expect(phase == nil)
    }

    @Test func downwardSwipeIsIgnored() {
        var state = SlideGestureState()
        let translation = CGSize(width: 0, height: upThreshold + 30)
        _ = state.handleChanged(translation: translation, configuration: .moveCursor)
        let phase = state.handleEnded(translation: translation, configuration: .moveCursor)
        #expect(phase == nil)
    }

    @Test func returnUpSwipeWithDriftAtLiftOffStaysAReturnUpSwipe() {
        var state = SlideGestureState()
        // Return leg of a return-up swipe: the vertical component shrinks
        // through ~0 while sideways drift stays above the (small) slide
        // threshold. The committed up-swipe peak (-45, beyond the 30 pt
        // up-swipe threshold) must keep the slide from latching on the
        // lift-off samples — previously (10, -6) latched it (10 >= 8 and
        // 10 > 6), losing the label toggle and jumping the cursor.
        let samples: [CGSize] = [
            CGSize(width: 6, height: -45),
            CGSize(width: 9, height: -15),
            CGSize(width: 10, height: -6),
        ]
        for sample in samples {
            let update = state.handleChanged(translation: sample, configuration: .moveCursor)
            #expect(update.phases.isEmpty)
        }
        let phase = state.handleEnded(
            translation: CGSize(width: 10, height: -6), configuration: .moveCursor
        )
        #expect(phase == .swipeUp(isReturn: true))
    }

    @Test func upSwipeAfterHorizontalActivationEndsAsSlide() {
        var state = SlideGestureState()
        // Horizontal slide activates first, then the finger drifts far up:
        // the gesture stays a cursor slide, never a label toggle.
        _ = state.handleChanged(
            translation: CGSize(width: threshold + 4, height: 0), configuration: .moveCursor
        )
        _ = state.handleChanged(
            translation: CGSize(width: threshold + 4, height: -upThreshold - 30),
            configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: threshold + 4, height: -upThreshold - 30),
            configuration: .moveCursor
        )
        #expect(phase == .ended)
    }

    @Test func tapWithSmallVerticalJitterIsStillATap() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 1, height: -3), configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: 1, height: -3), configuration: .moveCursor
        )
        #expect(phase == .tap)
    }

    @Test func cancellationResetsVerticalTracking() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 0, height: -upThreshold - 70), configuration: .moveCursor
        )
        _ = state.handleCancelled()

        // Next touch: a small movement must be a tap — a stale upward peak
        // would classify it as a return-up swipe and toggle labels.
        _ = state.handleChanged(
            translation: CGSize(width: 1, height: -2), configuration: .moveCursor
        )
        let phase = state.handleEnded(
            translation: CGSize(width: 1, height: -2), configuration: .moveCursor
        )
        #expect(phase == .tap)
    }

    // MARK: - Up-swipe latch re-arm (finding #11)

    @Test func incidentalUpFlickThenDominantHorizontalDragReArmsSlide() {
        var state = SlideGestureState()
        // An incidental up-flick commits the up-swipe peak (-35, beyond the
        // 30 pt threshold) without latching a slide. Previously the peak guard
        // never decayed, so a subsequent clearly-horizontal drag stayed stuck
        // as an up-swipe and the cursor never moved. The dominant-horizontal
        // re-arm now latches the slide.
        let flick = state.handleChanged(
            translation: CGSize(width: 2, height: -35), configuration: .moveCursor
        )
        #expect(flick.phases.isEmpty)
        let latch = state.handleChanged(
            translation: CGSize(width: 100, height: -20), configuration: .moveCursor
        )
        #expect(latch.phases.first == .began)
        let phase = state.handleEnded(
            translation: CGSize(width: 100, height: -20), configuration: .moveCursor
        )
        #expect(phase == .ended)
    }

    @Test func smallHorizontalDriftAfterUpPeakStillDoesNotReArm() {
        var state = SlideGestureState()
        // Regression fence for the re-arm: return-leg drift (|x| ≈ 10, below
        // the 30 pt re-arm floor) must NOT latch — this is the same shape as
        // `returnUpSwipeWithDriftAtLiftOffStaysAReturnUpSwipe`, asserting the
        // re-arm threshold does not loosen it into a slide.
        let samples: [CGSize] = [
            CGSize(width: 6, height: -45),
            CGSize(width: 9, height: -15),
            CGSize(width: 10, height: -6),
        ]
        for sample in samples {
            let update = state.handleChanged(translation: sample, configuration: .moveCursor)
            #expect(update.phases.isEmpty)
        }
        let phase = state.handleEnded(
            translation: CGSize(width: 10, height: -6), configuration: .moveCursor
        )
        #expect(phase == .swipeUp(isReturn: true))
    }

    // MARK: - Delete configuration (no up-swipe binding)

    @Test func diagonalDeleteDragLatchesInsteadOfReportingAnUpSwipe() {
        var state = SlideGestureState()
        // Up-left drag with the horizontal axis dominating. An up-swipe
        // threshold would block the latch here and end the drag as a
        // `.swipeUp` the delete handler discards: no deletion, no tap, no
        // feedback at all.
        let translation = CGSize(width: -40, height: -35)
        let update = state.handleChanged(translation: translation, configuration: .delete)
        #expect(update.phases == [.began, .changed(deltaX: -12)])
        #expect(state.handleEnded(translation: translation, configuration: .delete) == .ended)
    }

    @Test func verticalDeleteDragNeverReportsAnUpSwipe() {
        var state = SlideGestureState()
        let translation = CGSize(width: 0, height: -80)
        _ = state.handleChanged(translation: translation, configuration: .delete)
        #expect(state.handleEnded(translation: translation, configuration: .delete) == nil)
    }

    @Test func deleteTapUsesTheDeleteActivationDistance() {
        var state = SlideGestureState()
        // 20 pt is a slide on the space bar (8 pt) and still a tap on delete (28 pt).
        let translation = CGSize(width: 20, height: 0)
        let update = state.handleChanged(translation: translation, configuration: .delete)
        #expect(update.phases.isEmpty)
        #expect(state.handleEnded(translation: translation, configuration: .delete) == .tap)
    }

    /// An up-and-return flick on delete ends near its origin, classifies as a
    /// tap, and deletes one character. Deliberate (decided 2026-08-09): with
    /// no up-swipe binding on the key, the vertical peak carries no meaning,
    /// and a gesture that produced nothing at all would read as dropped input.
    @Test func upAndReturnFlickOnDeleteEndsAsATap() {
        var state = SlideGestureState()
        _ = state.handleChanged(translation: CGSize(width: 0, height: -40), configuration: .delete)
        let ended = state.handleEnded(translation: CGSize(width: 0, height: -4), configuration: .delete)
        #expect(ended == .tap)
    }

    @Test func slideTypesResolveToTheirConfiguration() {
        #expect(SlideGestureConfiguration.for(.moveCursor) == .moveCursor)
        #expect(SlideGestureConfiguration.for(.delete) == .delete)
        #expect(SlideGestureConfiguration.for(.none) == .inactive)
        // The delete key has no up-swipe binding: the vertical axis must not be
        // able to swallow a delete drag.
        #expect(SlideGestureConfiguration.delete.swipeUpThreshold == nil)
    }

    // MARK: - Touch cancellation (Bug 1)

    @Test func cancellationMidSlideReportsCancelled() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: threshold + 50, height: 0),
            configuration: .moveCursor
        )
        #expect(state.handleCancelled() == .cancelled)
    }

    @Test func cancellationBeforeSlideReportsCancelled() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 2, height: 0), configuration: .moveCursor
        )
        #expect(state.handleCancelled() == .cancelled)
    }

    @Test func cancellationWithoutTouchReportsNothing() {
        var state = SlideGestureState()
        #expect(state.handleCancelled() == nil)
    }

    @Test func sequenceAfterCancellationStartsFresh() {
        var state = SlideGestureState()
        // Drag far to the right, then get cancelled by the system.
        _ = state.handleChanged(
            translation: CGSize(width: 100, height: 0), configuration: .moveCursor
        )
        _ = state.handleCancelled()

        // Next touch: a small movement must be a fresh touch-down with no
        // phases — a stale anchor would replay a large negative delta here
        // (burst of deletions on the delete key, cursor jump on space).
        let update = state.handleChanged(
            translation: CGSize(width: 2, height: 0), configuration: .moveCursor
        )
        #expect(update.isTouchDown)
        #expect(update.phases.isEmpty)

        // And crossing the threshold anchors at the threshold, not at the
        // previous gesture's translation.
        let sliding = state.handleChanged(
            translation: CGSize(width: threshold + 2, height: 0),
            configuration: .moveCursor
        )
        #expect(sliding.phases == [.began, .changed(deltaX: 2)])
    }

    @Test func sequenceAfterNormalEndStartsFresh() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 100, height: 0), configuration: .moveCursor
        )
        _ = state.handleEnded(
            translation: CGSize(width: 100, height: 0), configuration: .moveCursor
        )

        let update = state.handleChanged(
            translation: CGSize(width: 2, height: 0), configuration: .moveCursor
        )
        #expect(update.isTouchDown)
        #expect(update.phases.isEmpty)
    }

    // MARK: - Long-press displacement tracking

    @Test func maxDisplacementTracksPeakDistanceFromOrigin() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 30, height: 40), configuration: .moveCursor
        ) // 50pt out ...
        _ = state.handleChanged(
            translation: CGSize(width: 3, height: 4), configuration: .moveCursor
        ) // ... then back
        // The running maximum must survive the return leg - a pending long
        // press stays cancelled after an out-and-back movement.
        #expect(state.maxDisplacement == 50)
    }

    @Test func maxDisplacementResetsAfterEnd() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 100, height: 0), configuration: .moveCursor
        )
        _ = state.handleEnded(
            translation: CGSize(width: 100, height: 0), configuration: .moveCursor
        )
        #expect(state.maxDisplacement == 0)
    }

    @Test func maxDisplacementResetsAfterCancellation() {
        var state = SlideGestureState()
        _ = state.handleChanged(
            translation: CGSize(width: 100, height: 0), configuration: .moveCursor
        )
        _ = state.handleCancelled()
        #expect(state.maxDisplacement == 0)
    }
}

// MARK: - ViewModel handling of .cancelled

@Suite(.serialized)
struct SlideCancellationPipelineTests {
    @Test func cancelledSpaceSlideResetsDragStateWithoutInput() throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        let spaceKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.space))
        vm.handleSlide(spaceKey, phase: .began)
        #expect(vm.isSpaceDragging)
        vm.handleSlide(spaceKey, phase: .cancelled)
        #expect(!vm.isSpaceDragging)
        #expect(target.events.isEmpty)
    }

    @Test func cancelledDeleteSlideResetsDragStateWithoutInput() throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = "hello"
        let deleteKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.delete))
        vm.handleSlide(deleteKey, phase: .began)
        #expect(vm.isDeleteDragging)
        vm.handleSlide(deleteKey, phase: .cancelled)
        #expect(!vm.isDeleteDragging)
        #expect(target.events.isEmpty)
    }
}

// MARK: - Space-bar label visibility toggles (.swipeUp)

/// Counts writes so the label toggles can assert they never re-assert a value
/// the store already holds.
private final class WriteCountingDefaults: InMemoryUserDefaults {
    private(set) var writtenKeys: [String] = []

    func resetWrites() {
        writtenKeys = []
    }

    override func set(_ value: Any?, forKey defaultName: String) {
        writtenKeys.append(defaultName)
        super.set(value, forKey: defaultName)
    }
}

@Suite(.serialized)
struct SpaceLabelTogglePipelineTests {
    private func hides(_ vm: KeyboardViewModel, _ key: SettingsKey) -> Bool {
        vm.isLabelHidden(key)
    }

    /// A grouped toggle re-asserts both flags. When one already holds the
    /// wanted value, writing it again would fire a second change notification
    /// — a full settings reload and grid invalidation — for a value that did
    /// not change.
    @Test func groupedToggleWritesOnlyTheFlagThatChanges() throws {
        let defaults = WriteCountingDefaults()
        let vm = KeyboardViewModel(userDefaults: defaults, shouldPersistSettings: true)
        vm.loadDefinition(for: "de_DE")
        let spaceKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.space))
        defaults.set(true, forKey: SettingsKey.areLetterLabelsHidden.rawValue)
        defaults.resetWrites()

        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: true))

        #expect(defaults.writtenKeys == [SettingsKey.areStandardSymbolLabelsHidden.rawValue])
        #expect(defaults.bool(forKey: SettingsKey.areLetterLabelsHidden.rawValue))
        #expect(defaults.bool(forKey: SettingsKey.areStandardSymbolLabelsHidden.rawValue))
    }

    @Test(arguments: [CursorMovementType.continuous, .discrete])
    func upSwipeTogglesExtraSymbolsWithoutTextInput(style: CursorMovementType) throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        vm.sharedDefaults.set(style.rawValue, forKey: SettingsKey.cursorMovementStyle.rawValue)
        let spaceKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.space))

        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: false))
        #expect(hides(vm, .areExtraSymbolLabelsHidden))
        // No space typed, no cursor movement.
        #expect(target.events.isEmpty)

        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: false))
        #expect(!hides(vm, .areExtraSymbolLabelsHidden))
        #expect(target.events.isEmpty)
        // Letter/standard visibility is untouched by the plain up-swipe.
        #expect(!hides(vm, .areLetterLabelsHidden))
        #expect(!hides(vm, .areStandardSymbolLabelsHidden))
    }

    /// Return-up group semantics: only when letters AND standard symbols are
    /// both hidden does the gesture show them again; any other combination
    /// hides both.
    @Test(arguments: [
        (letters: false, symbols: false, expected: true),
        (letters: true, symbols: false, expected: true),
        (letters: false, symbols: true, expected: true),
        (letters: true, symbols: true, expected: false),
    ])
    func returnUpSwipeTogglesLettersAndStandardSymbolsAsGroup(
        start: (letters: Bool, symbols: Bool, expected: Bool)
    ) throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        vm.sharedDefaults.set(start.letters, forKey: SettingsKey.areLetterLabelsHidden.rawValue)
        vm.sharedDefaults.set(start.symbols, forKey: SettingsKey.areStandardSymbolLabelsHidden.rawValue)
        let spaceKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.space))

        vm.handleSlide(spaceKey, phase: .swipeUp(isReturn: true))
        #expect(hides(vm, .areLetterLabelsHidden) == start.expected)
        #expect(hides(vm, .areStandardSymbolLabelsHidden) == start.expected)
        // Extra symbols belong to the plain up-swipe, not the return swipe.
        #expect(!hides(vm, .areExtraSymbolLabelsHidden))
        #expect(target.events.isEmpty)
    }

    @Test func eachHoldRepeatOnDeleteKeyDeletesOneCharacter() throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = "hello"
        let deleteKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.delete))

        vm.handleSlide(deleteKey, phase: .holdRepeated)
        vm.handleSlide(deleteKey, phase: .holdRepeated)
        #expect(target.events == [.deleteBackward, .deleteBackward])
    }

    /// Holding, then sliding too short for a step, deletes only what the hold
    /// deleted. The same slide without the hold still deletes once, also when
    /// it is the next touch after a hold.
    @Test func aShortSlideAfterAHoldDeletesNothingMore() throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = "hello"
        let deleteKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.delete))
        var state = SlideGestureState()

        func touch(holdFirst: Bool, slideTo x: CGFloat) {
            _ = state.handleChanged(translation: .zero, configuration: .delete)
            if holdFirst {
                let isRepeating = state.handleHoldRepeated()
                #expect(isRepeating)
                vm.handleSlide(deleteKey, phase: .holdRepeated)
            }
            let slide = CGSize(width: x, height: 0)
            var phases = state.handleChanged(translation: slide, configuration: .delete).phases
            if let end = state.handleEnded(translation: slide, configuration: .delete) { phases.append(end) }
            for phase in phases {
                vm.handleSlide(deleteKey, phase: phase)
            }
        }

        let short = -(KeyboardConstants.DeleteGestures.slideActivationThreshold + 5)
        touch(holdFirst: true, slideTo: short)
        #expect(target.events == [.deleteBackward])
        touch(holdFirst: false, slideTo: short)
        #expect(target.events == [.deleteBackward, .deleteBackward])
        // One step's worth of slide after the hold adds exactly that step.
        touch(holdFirst: true, slideTo: short - KeyboardConstants.DeleteGestures.dragStep)
        #expect(target.events.count == 4)
    }

    @Test func aHoldRepeatsOnlyWhileTheFingerRests() {
        let drift = CGSize(width: KeyboardConstants.LongPress.movementTolerance + 1, height: 0)
        let slide = CGSize(width: KeyboardConstants.DeleteGestures.slideActivationThreshold + 1, height: 0)

        /// Whether the hold repeats after each of the finger positions.
        func repeats(at positions: [CGSize]) -> [Bool] {
            var state = SlideGestureState()
            return positions.map { position in
                _ = state.handleChanged(translation: position, configuration: .delete)
                return state.handleHoldRepeated()
            }
        }

        // Moving away before the first repeat gives the hold up. Afterwards
        // the same drift is tolerated, but a slide is not.
        #expect(repeats(at: [drift, .zero]) == [false, false])
        #expect(repeats(at: [.zero, drift, slide]) == [true, true, false])

        var untouched = SlideGestureState()
        let repeatsWithoutAFinger = untouched.handleHoldRepeated()
        #expect(!repeatsWithoutAFinger)
    }

    @Test func onlyTheDeleteKeyRepeatsWhileHeld() {
        // A repeating key gives up its long press, which the space bar needs
        // for its zero.
        #expect(SlideGestureConfiguration.for(.delete).repeatsWhileHeld)
        #expect(!SlideGestureConfiguration.for(.moveCursor).repeatsWhileHeld)
        #expect(!SlideGestureConfiguration.for(.none).repeatsWhileHeld)
    }

    @Test func upSwipeOnDeleteKeyIsIgnored() throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = "hello"
        let deleteKey = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.delete))

        vm.handleSlide(deleteKey, phase: .swipeUp(isReturn: false))
        vm.handleSlide(deleteKey, phase: .swipeUp(isReturn: true))
        #expect(target.events.isEmpty)
        #expect(!hides(vm, .areLetterLabelsHidden))
        #expect(!hides(vm, .areStandardSymbolLabelsHidden))
        #expect(!hides(vm, .areExtraSymbolLabelsHidden))
    }
}
