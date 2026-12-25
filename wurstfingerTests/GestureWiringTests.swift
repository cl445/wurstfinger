//
//  GestureWiringTests.swift
//  WurstfingerTests
//
//  Follows the callbacks from the gesture modifiers of a rendered key all the
//  way into the text target: KeyView -> KeyboardGridView ->
//  DataDrivenKeyboardRootView -> KeyboardViewModel.
//
//  The unit tests of the pipeline call the view model directly, so a dropped
//  or swapped argument in one of these closures would disable every return
//  swipe, slide or long press with all of them green. Touches cannot be
//  synthesized here. The tests therefore evaluate the real view bodies, take
//  the modifier a key would install out of the result and call the closures
//  it was given.
//

import SwiftUI
import Testing
@testable import WurstfingerApp

@MainActor
@Suite(.serialized)
struct GestureWiringTests {
    // MARK: - Letter keys

    @Test(arguments: [false, true])
    func aClassifiedSwipeReachesTheTextTargetWithItsReturnFlag(isReturn: Bool) throws {
        let (vm, target) = makeViewModel()
        let binding = try #require(
            vm.activeModeFromDefinition?.key(for: GridSlot.topRight)?.bindings[.swipeLeft]
        )
        let expected = try #require(isReturn ? binding.returnAction : binding.action)
        guard case let .commitText(text) = expected, binding.returnAction != binding.action else {
            Issue.record("topRight swipe left no longer tells the two actions apart")
            return
        }

        try recognizer(for: GridSlot.topRight, in: vm)
            .onGestureRecognized(GestureClassification(gesture: .swipeLeft, isReturn: isReturn))

        #expect(target.events == [.insertText(text)])
    }

    @Test func everyKeyReportsUnderItsOwnId() throws {
        let (vm, target) = makeViewModel()
        for slot in GridSlot.allSlots.joined() {
            let tap = try #require(vm.activeModeFromDefinition?.key(for: slot)?.bindings[.tap])
            guard case let .commitText(letter) = tap.action else { continue }
            target.events = []
            try recognizer(for: slot, in: vm)
                .onGestureRecognized(GestureClassification(gesture: .tap, isReturn: false))
            #expect(target.events == [.insertText(letter)], "\(slot)")
        }
    }

    @Test(arguments: [(LongPressType.digit, "1"), (.uppercase, "A")])
    func aLongPressReachesTheViewModel(type: LongPressType, expected: String) throws {
        let (vm, target) = makeViewModel()
        let settings = KeyRenderSettings(longPressType: type)
        let onLongPress = try #require(recognizer(for: GridSlot.topLeft, in: vm, settings: settings).onLongPress)
        #expect(onLongPress())
        #expect(target.events == [.insertText(expected)])
    }

    /// The stored choice, not only an injected one, has to reach the keys.
    @Test(arguments: LongPressType.allCases)
    func theStoredLongPressTypeReachesTheKeys(type: LongPressType) throws {
        let key = SettingsKey.longPressType.rawValue
        let previous = SharedDefaults.store.object(forKey: key)
        SharedDefaults.store.set(type.rawValue, forKey: key)
        defer { SharedDefaults.store.set(previous, forKey: key) }

        let (vm, _) = makeViewModel()
        #expect(try keyView(for: GridSlot.topLeft, in: vm).settings.longPressType == type)
    }

    // MARK: - Slide keys

    @Test func aSpaceSlideReachesTheViewModel() throws {
        let (vm, target) = makeViewModel()
        target.documentContextAfterInput = "abc"
        let handler = try slideHandler(for: UtilitySlot.space, in: vm)
        #expect(handler.slideType == .moveCursor)
        handler.onSlide(.began)
        handler.onSlide(.changed(deltaX: KeyboardConstants.SpaceGestures.dragStep))
        handler.onSlide(.ended)
        handler.onSlide(.tap)
        #expect(target.events == [.adjustCursor(1), .insertText(" ")])
    }

    @Test func aDeleteSlideReachesTheViewModel() throws {
        let (vm, target) = makeViewModel()
        target.documentContextBeforeInput = "abc"
        let handler = try slideHandler(for: UtilitySlot.delete, in: vm)
        #expect(handler.slideType == .delete)
        handler.onSlide(.tap)
        handler.onSlide(.holdRepeated)
        #expect(target.events == [.deleteBackward, .deleteBackward])
    }

    // MARK: - Assistive technologies

    @Test(arguments: [false, true])
    func theCutAllSettingReachesTheAccessibilityActions(isEnabled: Bool) throws {
        let (vm, _) = makeViewModel()
        let settings = KeyRenderSettings(isCutAllEnabled: isEnabled)
        let body = try keyView(for: UtilitySlot.symbols, in: vm, settings: settings).body
        let actions = try #require(firstValue(of: KeyAccessibilityActions.self, in: body))
        #expect(actions.isCutAllEnabled == isEnabled)
    }

    // MARK: - Walking the views

    private func recognizer(
        for slot: String, in vm: KeyboardViewModel, settings: KeyRenderSettings? = nil
    ) throws -> KeyGestureRecognizer {
        let body = try keyView(for: slot, in: vm, settings: settings).body
        return try #require(firstValue(of: KeyGestureRecognizer.self, in: body), "\(slot) installs no recognizer")
    }

    private func slideHandler(for slot: String, in vm: KeyboardViewModel) throws -> SlideGestureHandler {
        let body = try keyView(for: slot, in: vm).body
        return try #require(firstValue(of: SlideGestureHandler.self, in: body), "\(slot) installs no slide handler")
    }

    /// The key view the root view renders for `slot`. `settings` replaces the
    /// snapshot the root read from the shared store.
    private func keyView(
        for slot: String, in vm: KeyboardViewModel, settings: KeyRenderSettings? = nil
    ) throws -> KeyView {
        let root = DataDrivenKeyboardRootView(viewModel: vm).body
        let rendered = try #require(firstValue(of: KeyboardGridView.self, in: root), "the root renders no grid")
        let grid = settings.map {
            KeyboardGridView(
                arrangement: rendered.arrangement, keys: rendered.keys,
                onGesture: rendered.onGesture, onTouchDown: rendered.onTouchDown,
                onSlide: rendered.onSlide, onLongPress: rendered.onLongPress,
                renderSettings: $0, metrics: rendered.metrics
            )
        } ?? rendered
        let cells = GridLayoutSolver.solve(grid.arrangement)
        let cell = try #require(cells.first { $0.keyId == slot })
        let content = grid.cellContent(for: cell, totalRows: 4)
        return try #require(firstValue(of: KeyView.self, in: content), "\(slot) renders no key")
    }

    /// Depth-first search through the stored properties of a view value.
    /// References are not followed: views are values, and an object graph
    /// may be cyclic.
    private func firstValue<Value>(of type: Value.Type, in value: Any) -> Value? {
        if let match = value as? Value { return match }
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle != .class else { return nil }
        for child in mirror.children {
            if let match = firstValue(of: type, in: child.value) { return match }
        }
        return nil
    }
}
