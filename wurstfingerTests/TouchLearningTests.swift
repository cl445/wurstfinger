//
//  TouchLearningTests.swift
//  WurstfingerTests
//
//  Tests for the acceptance filter and the learning controller (spec §4.1, §5).
//

import CoreGraphics
import Foundation
import Testing
@testable import WurstfingerApp

struct AcceptanceTrackerTests {
    private func tracker(window: Int, _ samples: String...) -> AcceptanceTracker<String> {
        let tracker = AcceptanceTracker<String>(window: window)
        for sample in samples {
            _ = tracker.record(sample, characterCount: 1)
        }
        return tracker
    }

    @Test func inputIsAcceptedOnceItLeavesTheWindow() {
        let tracker = tracker(window: 2, "A", "B")
        #expect(tracker.record("C", characterCount: 1) == ["A"])
    }

    @Test func eachDeleteVetoesTheMostRecentInput() {
        let tracker = tracker(window: 5, "A", "B", "C")
        #expect(tracker.recordUserDelete() == "C")
        #expect(tracker.recordUserDelete() == "B")
        #expect(tracker.flush() == ["A"])
    }

    @Test func inputWithoutASampleShieldsTheOneBeforeIt() {
        let tracker = tracker(window: 3, "A")
        _ = tracker.record(nil, characterCount: 1)
        #expect(tracker.recordUserDelete() == nil)
        #expect(tracker.flush() == ["A"])
    }

    @Test func inputThatTypedNothingIsNoTargetForADelete() {
        let tracker = tracker(window: 3, "A")
        #expect(tracker.record("shift", characterCount: 0) == ["shift"])
        #expect(tracker.recordUserDelete() == "A")
    }

    @Test func inputOfSeveralCharactersTakesAsManyDeletes() {
        let tracker = tracker(window: 3, "A")
        _ = tracker.record("ch", characterCount: 2)
        #expect(tracker.recordUserDelete() == "ch")
        #expect(tracker.recordUserDelete() == nil)
        #expect(tracker.recordUserDelete() == "A")
    }

    @Test func discardedInputIsNeverAccepted() {
        let tracker = tracker(window: 3, "A")
        tracker.discard()
        #expect(tracker.flush().isEmpty)
    }
}

struct TouchLearningControllerTests {
    private let regime = TouchRegime(orientation: .portrait, posture: .oneThumbLeft)
    private let rightOfCenter = KeyTouchdown(position: CGPoint(x: 0.65, y: 0.5))

    private func makeController(
        defaults: UserDefaults = InMemoryUserDefaults(), isEnabled: Bool = true,
        isSwipeBiasEnabled: Bool = false, saveEvery: Int = 1
    ) -> TouchLearningController {
        TouchLearningController(
            store: TouchOffsetStore(defaults: defaults),
            swipeStore: SwipeBiasStore(defaults: defaults),
            saveEvery: saveEvery,
            isEnabled: { isEnabled },
            isSwipeBiasEnabled: { isSwipeBiasEnabled },
            currentRegime: { regime }
        )
    }

    private func tap(
        _ controller: TouchLearningController, _ touchdown: KeyTouchdown, on keyId: String = "A", times: Int = 60
    ) {
        for _ in 0 ..< times {
            controller.recordTap(
                keyId: keyId, touchdown: touchdown, keyPosition: CGPoint(x: 0.5, y: 0.5), characterCount: 1
            )
        }
    }

    @Test func learnsInteriorTapOffset() {
        let controller = makeController()
        tap(controller, rightOfCenter)
        let offset = controller.model(for: regime).offset(forKeyId: "A")
        #expect(abs(offset.dx - 0.15) < 0.03)
        #expect(abs(offset.dy) < 0.02)
    }

    @Test func disabledLearnsNothing() {
        let controller = makeController(isEnabled: false)
        tap(controller, rightOfCenter)
        #expect(controller.snapshot.regimes.isEmpty)
    }

    @Test(arguments: [
        KeyTouchdown(position: CGPoint(x: 0.03, y: 0.5)), // too close to the edge
        KeyTouchdown(position: CGPoint(x: 1.1, y: 0.5)), // on ground gained by resizing
        KeyTouchdown(position: CGPoint(x: 0.65, y: 0.5), duration: 3), // a resting finger
    ])
    func implausibleTapsAreNotLearned(touchdown: KeyTouchdown) {
        let controller = makeController()
        tap(controller, touchdown)
        controller.acceptPending()
        #expect(controller.snapshot.regimes.isEmpty)
    }

    /// Not learned, but it typed a character that a delete may be aimed at.
    @Test func implausibleTapStillShieldsTheTapBeforeIt() {
        let controller = makeController()
        tap(controller, rightOfCenter, times: 1)
        tap(controller, KeyTouchdown(position: CGPoint(x: 0.03, y: 0.5)), on: "B", times: 1)
        controller.recordUserDelete()
        controller.acceptPending()
        #expect(controller.model(for: regime).keys["A"]?.tapCount == 1)
    }

    @Test func vetoedTapIsNotLearned() {
        let controller = makeController()
        tap(controller, rightOfCenter, on: "X", times: 1)
        controller.recordUserDelete()
        tap(controller, rightOfCenter, on: "Y")
        let model = controller.model(for: regime)
        #expect(model.keys["X"] == nil)
        #expect(model.offset(forKeyId: "Y").dx > 0.1)
    }

    @Test func persistsAcrossReload() {
        let defaults = InMemoryUserDefaults()
        let controller = makeController(defaults: defaults, saveEvery: 1000)
        tap(controller, rightOfCenter)
        #expect(TouchOffsetStore(defaults: defaults).load().regimes.isEmpty)
        controller.persist()
        #expect(TouchOffsetStore(defaults: defaults).load() == controller.snapshot)
    }

    @Test func aResetInTheHostAppIsNotUndone() {
        let defaults = InMemoryUserDefaults()
        let controller = makeController(defaults: defaults, saveEvery: 8)
        tap(controller, rightOfCenter)
        TouchOffsetStore(defaults: defaults).resetAll()

        // Still typing, unaware of the reset: the next save notices it.
        tap(controller, rightOfCenter, times: 8)
        #expect((controller.model(for: regime).keys["A"]?.tapCount ?? 0) < 8)

        TouchOffsetStore(defaults: defaults).resetAll()
        controller.reload()
        #expect(controller.snapshot.regimes.isEmpty)
    }

    // MARK: - Swipe bias (§14.1)

    private func swipe(
        _ controller: TouchLearningController, _ sector: GestureType = .swipeUp,
        residual: Double = 0.15, times: Int = 60
    ) {
        for _ in 0 ..< times {
            controller.recordSwipe(
                sector: sector, measuredAngle: CGFloat((sector.sectorCenter ?? 0) + residual), characterCount: 1
            )
        }
    }

    @Test func learnsSwipeResidual() {
        let controller = makeController(isEnabled: false, isSwipeBiasEnabled: true)
        swipe(controller)
        #expect(abs(controller.swipeModel(for: regime).bias(for: .swipeUp) - 0.15) < 0.01)
    }

    @Test(arguments: [(true, false), (false, true)])
    func eachFeatureLearnsOnlyItsOwnInput(isEnabled: Bool, isSwipeBiasEnabled: Bool) {
        let defaults = InMemoryUserDefaults()
        let controller = makeController(
            defaults: defaults, isEnabled: isEnabled, isSwipeBiasEnabled: isSwipeBiasEnabled
        )
        tap(controller, rightOfCenter)
        swipe(controller)
        controller.acceptPending()
        controller.persist()
        #expect((defaults.data(forKey: TouchOffsetSnapshot.storageKey) != nil) == isEnabled)
        #expect((defaults.data(forKey: SwipeBiasSnapshot.storageKey) != nil) == isSwipeBiasEnabled)
    }

    @Test(arguments: [true, false])
    func aDeleteAfterASwipeSparesTheTapBeforeIt(isSwipeBiasEnabled: Bool) {
        let controller = makeController(isSwipeBiasEnabled: isSwipeBiasEnabled)
        tap(controller, rightOfCenter, times: 1)
        swipe(controller, times: 1)
        controller.recordUserDelete()
        controller.acceptPending()
        #expect(controller.model(for: regime).keys["A"]?.tapCount == 1)
        #expect(controller.swipeSnapshot.regimes.isEmpty)
    }

    @Test func aResetOfTheSwipesIsNotUndone() {
        let defaults = InMemoryUserDefaults()
        let controller = makeController(defaults: defaults, isSwipeBiasEnabled: true, saveEvery: 1000)
        tap(controller, rightOfCenter, times: 10)
        swipe(controller, times: 10)
        SwipeBiasStore(defaults: defaults).resetAll()
        controller.persist()
        #expect(controller.swipeSnapshot.regimes.isEmpty)
        #expect(controller.snapshot == TouchOffsetStore(defaults: defaults).load())
        #expect(!controller.snapshot.regimes.isEmpty)
    }

    /// The loop: what is learned rotates the next swipes, and those are learned
    /// from again. The user swipes in all directions and deletes nothing.
    @Test(arguments: [-12.0, 0, 12])
    func theSwipeCorrectionSettlesAtTheUsersBias(degrees: Double) {
        let controller = makeController(isEnabled: false, isSwipeBiasEnabled: true)
        let sectors = GestureType.allCases.filter(\.isSwipe)
        let bias = degrees * .pi / 180
        var generator = SeededGenerator(state: 7)
        var (rawMisses, misses) = (0, 0)

        for index in 0 ..< 2400 {
            let intended = sectors[index % sectors.count]
            // Sum of uniforms: roughly normal, standard deviation 7°.
            let scatter = (0 ..< 3).reduce(0.0) { sum, _ in
                sum + .random(in: -7 ... 7, using: &generator)
            } * .pi / 180
            let angle = CGFloat(remainder((intended.sectorCenter ?? 0) + bias + scatter, 2 * .pi))
            let model = controller.swipeModel(for: regime)
            let typed = model.maturity >= model.config.applyOn
                ? model.correctedGesture(measuredAngle: angle)
                : KeyGestureRecognizer.angleToGestureType(angle)
            controller.recordSwipe(sector: typed, measuredAngle: angle, characterCount: 1)
            if index >= 800 {
                if typed != intended { misses += 1 }
                if KeyGestureRecognizer.angleToGestureType(angle) != intended { rawMisses += 1 }
            }
        }

        for sector in sectors {
            let learned = controller.swipeModel(for: regime).bias(for: sector) * 180 / .pi
            #expect(abs(learned - degrees) < 2.5, "\(sector): \(learned)")
        }
        #expect(misses <= max(rawMisses / 5, 8), "\(misses) of \(rawMisses)")
    }
}

/// End-to-end through the real view model (gesture path + regime + key position).
@Suite(.serialized)
struct TouchLearningViewModelTests {
    private func makeLearningViewModel(
        isEnabled: Bool = true, isSwipeBiasEnabled: Bool = false, shouldPersistSettings: Bool = true
    ) -> (KeyboardViewModel, MockTextTarget) {
        let defaults = InMemoryUserDefaults()
        defaults.set(isSwipeBiasEnabled, forKey: SettingsKey.isSwipeBiasEnabled.rawValue)
        defaults.set(isEnabled, forKey: SettingsKey.isTouchOffsetEnabled.rawValue)
        let viewModel = KeyboardViewModel(userDefaults: defaults, shouldPersistSettings: shouldPersistSettings)
        let target = MockTextTarget()
        target.hasFullAccess = true
        viewModel.bindTextInputTarget(target)
        viewModel.loadDefinition(for: "de_DE")
        return (viewModel, target)
    }

    private func tap(
        _ viewModel: KeyboardViewModel, _ keyId: String = GridSlot.topLeft, x: Double = 0.66, times: Int = 1
    ) {
        for _ in 0 ..< times {
            viewModel.handleGesture(
                .tap, keyId: keyId, isReturn: false, touchdown: KeyTouchdown(position: CGPoint(x: x, y: 0.5))
            )
        }
    }

    private func learnedKeys(_ viewModel: KeyboardViewModel) -> [String: KeyOffsetState] {
        viewModel.touchLearning.model(for: viewModel.currentTouchRegime).keys
    }

    private func telemetry(_ viewModel: KeyboardViewModel) -> [String: ClassTelemetry] {
        viewModel.telemetry.snapshot.classes[viewModel.currentTouchRegime.key] ?? [:]
    }

    @Test func learnsFromTapsThroughViewModel() {
        let (viewModel, _) = makeLearningViewModel()
        tap(viewModel, times: 60)
        let offset = viewModel.touchLearning.model(for: viewModel.currentTouchRegime)
            .offset(forKeyId: GridSlot.topLeft)
        #expect(abs(offset.dx - 0.16) < 0.04)
        #expect(abs(offset.dy) < 0.03)
    }

    @Test(arguments: [(false, true), (true, false)])
    func aDisabledFeatureOrAPreviewCollectsNothing(isEnabled: Bool, shouldPersistSettings: Bool) {
        let (viewModel, _) = makeLearningViewModel(
            isEnabled: isEnabled, shouldPersistSettings: shouldPersistSettings
        )
        tap(viewModel, times: 60)
        for _ in 0 ..< 30 {
            viewModel.dispatchAction(.deleteBackward)
        }
        viewModel.persistTouchData()
        #expect(learnedKeys(viewModel).isEmpty)
        #expect(telemetry(viewModel).isEmpty)
        #expect(viewModel.sharedDefaults.data(forKey: TouchOffsetSnapshot.storageKey) == nil)
        #expect(viewModel.sharedDefaults.data(forKey: TelemetrySnapshot.storageKey) == nil)
    }

    /// The apply-gate (§4.4): correction is exposed only when enabled AND the
    /// regime has matured. Then it covers every key but the slide keys.
    @Test func correctionAppliesToAllLearnableKeysOnceMature() {
        let (viewModel, _) = makeLearningViewModel()
        #expect(viewModel.currentTouchCorrectionOffsets().isEmpty) // enabled but no data
        for slot in [GridSlot.topLeft, GridSlot.topRight, GridSlot.bottomLeft, GridSlot.bottomRight] {
            tap(viewModel, slot, times: 40)
        }
        let offsets = viewModel.currentTouchCorrectionOffsets()
        #expect((offsets[GridSlot.topLeft]?.dx ?? 0) > 0.1)
        #expect((offsets[GridSlot.center]?.dx ?? 0) > 0.1) // never tapped
        #expect(offsets[UtilitySlot.space] == nil)
        #expect(offsets[UtilitySlot.delete] == nil)

        viewModel.sharedDefaults.set(false, forKey: SettingsKey.isTouchOffsetEnabled.rawValue)
        #expect(viewModel.currentTouchCorrectionOffsets().isEmpty)
    }

    @Test func aNewCorrectionRedrawsTheKeyboard() {
        let (viewModel, _) = makeLearningViewModel()
        tap(viewModel, x: 0.5, times: 3) // fills the window
        var redraws = 0
        let subscription = viewModel.objectWillChange.sink { _ in redraws += 1 }
        defer { subscription.cancel() }
        for _ in 0 ..< 60 {
            viewModel.touchLearning.recordTap(
                keyId: GridSlot.topLeft, touchdown: KeyTouchdown(position: CGPoint(x: 0.66, y: 0.5)),
                keyPosition: CGPoint(x: 0.1, y: 0.1), characterCount: 1
            )
        }
        #expect(redraws > 0)
        #expect(redraws < 60)
    }

    @Test func tapsPendingWhenTheKeyboardClosesAreSaved() {
        let (viewModel, _) = makeLearningViewModel()
        tap(viewModel, times: 2)
        viewModel.persistTouchData()
        let saved = TouchOffsetStore(defaults: viewModel.sharedDefaults).load()
        #expect(saved.regimes[viewModel.currentTouchRegime.key]?[GridSlot.topLeft]?.tapCount == 2)
    }

    @Test func aTapKeepsThePositionItHadWhenTheModeChanges() {
        let (viewModel, _) = makeLearningViewModel()
        viewModel.switchToMode(ModeNames.numeric)
        tap(viewModel, GridSlot.zero)
        viewModel.switchToMode(ModeNames.main)
        viewModel.persistTouchData()
        #expect(learnedKeys(viewModel)[GridSlot.zero] != nil)
    }

    @Test func deletingAWrongSwipeSparesTheTapBeforeIt() {
        let (viewModel, _) = makeLearningViewModel()
        tap(viewModel)
        viewModel.handleGesture(.swipeLeft, keyId: GridSlot.topRight, isReturn: false)
        viewModel.handleGesture(.tap, keyId: UtilitySlot.delete, isReturn: false)
        viewModel.persistTouchData()
        #expect(telemetry(viewModel)["swipe.swipeLeft"]?.corrections == 1)
        #expect(telemetry(viewModel)["tap"]?.corrections == 0)
        #expect(telemetry(viewModel)["tap"]?.total == 1) // the delete key's own tap is none
        #expect(learnedKeys(viewModel)[GridSlot.topLeft]?.tapCount == 1)
    }

    @Test func deletingASpaceSparesTheTapBeforeIt() {
        let (viewModel, _) = makeLearningViewModel()
        tap(viewModel)
        viewModel.handleGesture(.tap, keyId: UtilitySlot.space, isReturn: false)
        viewModel.dispatchAction(.deleteBackward)
        viewModel.persistTouchData()
        #expect(learnedKeys(viewModel)[GridSlot.topLeft]?.tapCount == 1)
    }

    @Test func aDeleteAfterMovingTheCursorBlamesNobody() {
        let (viewModel, _) = makeLearningViewModel()
        tap(viewModel)
        viewModel.dispatchAction(.moveCursor(offset: -1))
        viewModel.dispatchAction(.deleteBackward)
        viewModel.persistTouchData()
        #expect(telemetry(viewModel).isEmpty)
        #expect(learnedKeys(viewModel).isEmpty)
    }

    @Test func aDeleteInAnotherFieldBlamesNobody() {
        let (viewModel, target) = makeLearningViewModel()
        target.documentIdentifier = UUID()
        viewModel.settleTouchDataOnFieldChange()
        tap(viewModel)
        viewModel.settleTouchDataOnFieldChange() // same field: still vetoable
        #expect(learnedKeys(viewModel).isEmpty)
        target.documentIdentifier = UUID()
        viewModel.settleTouchDataOnFieldChange()
        viewModel.dispatchAction(.deleteBackward)
        #expect(learnedKeys(viewModel)[GridSlot.topLeft]?.tapCount == 1)
    }

    @Test func aHoldThatTypesNothingIsNotCounted() {
        let (viewModel, _) = makeLearningViewModel()
        #expect(!viewModel.handleGesture(.longPress, keyId: UtilitySlot.return, isReturn: false))
        viewModel.persistTouchData()
        #expect(telemetry(viewModel).isEmpty)
    }

    @Test func aCapitalTypedByHoldingCountsAsALongPress() throws {
        let (viewModel, _) = makeLearningViewModel()
        let key = try #require(viewModel.activeModeFromDefinition?.key(for: GridSlot.topLeft))
        #expect(viewModel.handleLongPress(key, type: .uppercase))
        viewModel.dispatchAction(.deleteBackward)
        #expect(telemetry(viewModel)["longPress"]?.corrections == 1)
    }

    // MARK: - Swipe bias (§14)

    private func swipe(
        _ viewModel: KeyboardViewModel, _ gesture: GestureType, keyId: String = GridSlot.center,
        degrees: Double, times: Int = 1
    ) {
        let angle = degrees * .pi / 180
        let features = GestureFeatures.extract(from: [.zero, CGPoint(x: 100 * cos(angle), y: 100 * sin(angle))])
        for _ in 0 ..< times {
            viewModel.handleGesture(gesture, keyId: keyId, isReturn: false, features: features)
        }
    }

    @Test func aSwipeNearTheBoundaryIsCorrectedOnceMature() {
        let (viewModel, target) = makeLearningViewModel(isEnabled: false, isSwipeBiasEnabled: true)
        swipe(viewModel, .swipeRight, degrees: 0)
        swipe(viewModel, .swipeDownRight, degrees: 45)
        let expected = target.events
        target.events.removeAll()
        swipe(viewModel, .swipeDownRight, degrees: 25)
        #expect(target.events == Array(expected.suffix(1)))

        swipe(viewModel, .swipeRight, degrees: 12, times: 60)
        target.events.removeAll()
        swipe(viewModel, .swipeDownRight, degrees: 25)
        #expect(target.events == Array(expected.prefix(1)))
        #expect(telemetry(viewModel)["swipe.swipeRight"]?.features["sectorResidual"]?.count ?? 0 > 0)

        viewModel.sharedDefaults.set(false, forKey: SettingsKey.isSwipeBiasEnabled.rawValue)
        target.events.removeAll()
        swipe(viewModel, .swipeDownRight, degrees: 25)
        #expect(target.events == Array(expected.suffix(1)))
    }

    /// Keys may accept some directions only.
    @Test func aSwipeIsNeverCorrectedToADirectionTheKeyIgnores() {
        let (viewModel, _) = makeLearningViewModel(isEnabled: false, isSwipeBiasEnabled: true)
        swipe(viewModel, .swipeRight, degrees: -12, times: 60)
        let angle = 15 * Double.pi / 180
        let features = GestureFeatures.extract(from: [.zero, CGPoint(x: 100 * cos(angle), y: 100 * sin(angle))])
        func corrected(on keyId: String) -> GestureType {
            viewModel.correctedSwipeGesture(.swipeRight, keyId: keyId, isReturn: false, features: features)
        }
        #expect(corrected(on: GridSlot.center) == .swipeDownRight)
        #expect(corrected(on: UtilitySlot.globe) == .swipeRight)
    }

    @Test func swipesOfAPreviewAreNotLearned() {
        let (viewModel, _) = makeLearningViewModel(isSwipeBiasEnabled: true, shouldPersistSettings: false)
        swipe(viewModel, .swipeRight, degrees: 12, times: 60)
        viewModel.persistTouchData()
        #expect(viewModel.touchLearning.swipeSnapshot.regimes.isEmpty)
    }

    @Test func orientationAndUtilitySideHaveTheirOwnProfiles() {
        let (viewModel, _) = makeLearningViewModel()
        let screen = DeviceLayout.screenBounds
        viewModel.updateViewWidth(min(screen.width, screen.height))
        let portrait = viewModel.currentTouchRegime
        #expect(portrait.orientation == .portrait)

        viewModel.updateViewWidth(max(screen.width, screen.height))
        #expect(viewModel.currentTouchRegime.orientation == .landscape)

        viewModel.updateViewWidth(min(screen.width, screen.height))
        viewModel.utilityColumnLeading = true
        #expect(viewModel.currentTouchRegime.key != portrait.key)
        #expect(TouchRegime.keys(for: portrait.posture).contains(viewModel.currentTouchRegime.key))
    }
}

/// The whole loop: a touch hits a cell the correction has already moved, and
/// what is learned from it moves the cells again.
@Suite(.serialized)
struct TouchCorrectionLoopTests {
    private static let bias = CGVector(dx: 0.2, dy: 0.12)
    private static let rowHeight: CGFloat = 60
    private static let bounds = CGRect(x: 0, y: 0, width: 320, height: 4 * rowHeight + 3 * verticalSpacing)
    private static let horizontalSpacing = KeyboardConstants.Layout.gridHorizontalSpacing
    private static let verticalSpacing = KeyboardConstants.Layout.gridVerticalSpacing

    private func frames(_ cells: [SolvedCell], offsets: [String: CGVector]) -> [CGRect] {
        KeyboardGridLayout.cellFrames(
            cells: cells, columns: 4, bounds: Self.bounds, rowHeight: Self.rowHeight,
            horizontalSpacing: Self.horizontalSpacing, verticalSpacing: Self.verticalSpacing, offsets: offsets
        )
    }

    @Test func theCorrectionSettlesAtTheUsersOffset() throws {
        let defaults = InMemoryUserDefaults()
        defaults.set(true, forKey: SettingsKey.isTouchOffsetEnabled.rawValue)
        let viewModel = KeyboardViewModel(userDefaults: defaults)
        viewModel.loadDefinition(for: "de_DE")
        let cells = try GridLayoutSolver.solve(#require(viewModel.currentArrangement))
        let nominalFrames = frames(cells, offsets: [:])
        let columnWidth = (Self.bounds.width - 3 * Self.horizontalSpacing) / 4
        var generator = SeededGenerator(state: 42)

        for _ in 0 ..< 150 {
            for (index, cell) in cells.enumerated() where GridSlot.allSlots.joined().contains(cell.keyId) {
                let gaps = KeyboardGridLayout.gapInsets(
                    for: cell, columns: 4, totalRows: 4,
                    horizontalSpacing: Self.horizontalSpacing, verticalSpacing: Self.verticalSpacing
                )
                // Aim at the key's center, miss by the bias and some scatter.
                let point = CGPoint(
                    x: nominalFrames[index].minX + gaps.leading
                        + columnWidth * (0.5 + Self.bias.dx + .random(in: -0.12 ... 0.12, using: &generator)),
                    y: nominalFrames[index].minY + gaps.top
                        + Self.rowHeight * (0.5 + Self.bias.dy + .random(in: -0.12 ... 0.12, using: &generator))
                )
                let currentFrames = frames(cells, offsets: viewModel.currentTouchCorrectionOffsets())
                let hit = try #require(currentFrames.firstIndex { $0.contains(point) })
                let hitGaps = KeyboardGridLayout.gapInsets(
                    for: cells[hit], columns: 4, totalRows: 4,
                    horizontalSpacing: Self.horizontalSpacing, verticalSpacing: Self.verticalSpacing
                )
                let (nominal, current) = (nominalFrames[hit], currentFrames[hit])
                let geometry = KeyTouchGeometry(
                    gapInsets: .init(
                        top: hitGaps.top, leading: hitGaps.leading, bottom: hitGaps.bottom, trailing: hitGaps.trailing
                    ),
                    resizingCompensation: .init(
                        top: nominal.minY - current.minY, leading: nominal.minX - current.minX,
                        bottom: current.maxY - nominal.maxY, trailing: current.maxX - nominal.maxX
                    )
                )
                viewModel.handleGesture(
                    .tap, keyId: cells[hit].keyId, isReturn: false,
                    touchdown: geometry.touchdown(at: point, inTouchCell: current)
                )
            }
        }

        // Learned in full…
        let offsets = viewModel.currentTouchCorrectionOffsets()
        for slot in GridSlot.allSlots.joined() {
            let offset = try #require(offsets[slot])
            #expect(abs(offset.dx - Self.bias.dx) < 0.03, "\(slot): \(offset)")
            #expect(abs(offset.dy - Self.bias.dy) < 0.03, "\(slot): \(offset)")
        }
        // …and applied in full, next to the slide keys too.
        let corrected = frames(cells, offsets: offsets)
        let center = try #require(cells.firstIndex { $0.keyId == GridSlot.center })
        let bottom = try #require(cells.firstIndex { $0.keyId == GridSlot.bottomCenter })
        #expect(abs((corrected[center].minX - nominalFrames[center].minX) / columnWidth - Self.bias.dx) < 0.03)
        #expect(abs((corrected[bottom].maxY - nominalFrames[bottom].maxY) / Self.rowHeight - Self.bias.dy) < 0.03)
    }
}

/// Reproducible scatter (SplitMix64).
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
