//
//  SlideDeadBandTests.swift
//  WurstfingerTests
//
//  Sweeps the space and delete keys over every lift-off distance and asserts
//  that no press falls between "tap" and "slide" and produces nothing. The
//  touches run through the real state machine into the real view model.
//

import CoreGraphics
import Foundation
import Testing
@testable import WurstfingerApp

@Suite(.serialized)
struct SlideDeadBandTests {
    private let latch = KeyboardConstants.SpaceGestures.dragActivationThreshold
    private let step = KeyboardConstants.SpaceGestures.dragStep
    private let deleteLatch = KeyboardConstants.DeleteGestures.slideActivationThreshold
    private let deleteStep = KeyboardConstants.DeleteGestures.dragStep

    /// Drags through `waypoints`, interpolating `samples` updates per leg, and
    /// returns what reached the text target.
    private func drag(
        _ slot: String,
        through waypoints: [CGPoint],
        samples: Int,
        cursor: CursorMovementType = .continuous
    ) throws -> [MockTextTarget.Event] {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        vm.sharedDefaults.set(cursor.rawValue, forKey: SettingsKey.cursorMovementStyle.rawValue)
        target.documentContextBeforeInput = "hello world hello"
        target.documentContextAfterInput = "hello world hello"
        let key = try #require(vm.activeModeFromDefinition?.key(for: slot))
        let configuration = SlideGestureConfiguration.for(key.slideType)
        var state = SlideGestureState()
        var last = CGPoint.zero
        _ = state.handleChanged(translation: .zero, configuration: configuration)
        for waypoint in waypoints {
            for sample in 1 ... samples {
                let share = CGFloat(sample) / CGFloat(samples)
                let translation = CGSize(
                    width: last.x + (waypoint.x - last.x) * share,
                    height: last.y + (waypoint.y - last.y) * share
                )
                let update = state.handleChanged(translation: translation, configuration: configuration)
                update.phases.forEach { vm.handleSlide(key, phase: $0) }
            }
            last = waypoint
        }
        let end = CGSize(width: last.x, height: last.y)
        if let phase = state.handleEnded(translation: end, configuration: configuration) {
            vm.handleSlide(key, phase: phase)
        }
        return target.events
    }

    // MARK: - Space

    @Test(arguments: [CursorMovementType.continuous, .discrete], [1, 3, 12, 60])
    func everyHorizontalSpacePressTypesOrMoves(cursor: CursorMovementType, samples: Int) throws {
        for quarter in 0 ... 160 {
            for direction: CGFloat in [-1, 1] {
                for drift: CGFloat in [-8, 0, 8] {
                    let distance = CGFloat(quarter) / 4
                    let events = try drag(
                        UtilitySlot.space, through: [CGPoint(x: distance * direction, y: drift)],
                        samples: samples, cursor: cursor
                    )
                    if distance < latch + step {
                        #expect(events == [.insertText(" ")], "\(distance * direction)/\(drift): \(events)")
                    } else if distance > latch + step {
                        #expect(!events.isEmpty, "\(distance * direction)/\(drift) did nothing")
                        #expect(!events.contains(.insertText(" ")), "\(distance * direction)/\(drift) typed")
                    } else {
                        // The boundary itself may round either way, never into nothing.
                        #expect(events.count == 1, "\(distance * direction)/\(drift): \(events)")
                    }
                }
            }
        }
    }

    @Test(arguments: [1, 12, 60])
    func verticalDriftOnSpaceTypesASpace(samples: Int) throws {
        for height in stride(from: CGFloat(-21), through: 21, by: 1) {
            let events = try drag(UtilitySlot.space, through: [CGPoint(x: 3, y: height)], samples: samples)
            #expect(events == [.insertText(" ")], "\(height): \(events)")
        }
    }

    @Test func aDriftThatReturnsToItsOriginStillTypesASpace() throws {
        for peak in stride(from: CGFloat(-21), through: 21, by: 1) {
            let events = try drag(
                UtilitySlot.space, through: [CGPoint(x: peak, y: 0), CGPoint(x: 1, y: 0)], samples: 8
            )
            #expect(events == [.insertText(" ")], "\(peak): \(events)")
        }
    }

    @Test(arguments: [CursorMovementType.continuous, .discrete])
    func aSlideReturnedToItsOriginNeverTypes(cursor: CursorMovementType) throws {
        for peak in stride(from: CGFloat(23), through: 120, by: 1) {
            for direction: CGFloat in [-1, 1] {
                let events = try drag(
                    UtilitySlot.space,
                    through: [CGPoint(x: peak * direction, y: 0), .zero], samples: 10, cursor: cursor
                )
                #expect(!events.contains(.insertText(" ")), "\(peak * direction): \(events)")
            }
        }
    }

    /// A latched slide that leaves the key vertically is no press either.
    @Test func aLatchedSlideThatRunsAwayVerticallyDoesNotType() throws {
        for height: CGFloat in [-60, 60] {
            let events = try drag(
                UtilitySlot.space, through: [CGPoint(x: 12, y: 0), CGPoint(x: 12, y: height)], samples: 8
            )
            #expect(events.isEmpty)
        }
    }

    // MARK: - Delete

    @Test(arguments: [1, 3, 12, 60])
    func everyHorizontalDeleteSwipeDeletes(samples: Int) throws {
        for quarter in 0 ... 240 {
            for direction: CGFloat in [-1, 1] {
                for drift: CGFloat in [-8, 0, 8] {
                    let distance = CGFloat(quarter) / 4
                    let events = try drag(
                        UtilitySlot.delete, through: [CGPoint(x: distance * direction, y: drift)],
                        samples: samples
                    )
                    // Up to the latch distance a press is a tap; beyond it the
                    // slide's direction picks the side, one character per step.
                    let isForward = direction > 0 && distance > deleteLatch
                    let deletions = events.filter { $0 == .deleteBackward }.count
                    let label = "\(distance * direction)/\(drift): \(events)"
                    #expect(events.contains { if case .adjustCursor = $0 { true } else { false } } == isForward, "\(label)")
                    if distance != deleteLatch + deleteStep * 2 {
                        #expect(deletions == max(1, Int((distance - deleteLatch) / deleteStep)), "\(label)")
                    }
                }
            }
        }
    }

    /// Retreating a little before lift-off must neither lose the character nor
    /// flip the side it is deleted from.
    @Test func aShortDeleteSwipeKeepsItsDirectionWhenTheFingerRetreats() throws {
        for peak in stride(from: CGFloat(28), through: 41, by: 0.5) {
            for direction: CGFloat in [-1, 1] where peak > deleteLatch || direction < 0 {
                let events = try drag(
                    UtilitySlot.delete,
                    through: [CGPoint(x: peak * direction, y: 0), CGPoint(x: (peak - 6) * direction, y: 0)],
                    samples: 6
                )
                #expect(events.filter { $0 == .deleteBackward }.count == 1, "\(peak * direction): \(events)")
                #expect((events.count == 1) == (direction < 0), "\(peak * direction): \(events)")
            }
        }
    }

    @Test func aCancelledShortDeleteSlideDeletesNothing() throws {
        let (vm, target) = makeViewModel(languageId: "de_DE")
        target.documentContextBeforeInput = "hello"
        let key = try #require(vm.activeModeFromDefinition?.key(for: UtilitySlot.delete))
        vm.handleSlide(key, phase: .began)
        vm.handleSlide(key, phase: .changed(deltaX: -5))
        vm.handleSlide(key, phase: .cancelled)
        #expect(target.events.isEmpty)
    }
}
