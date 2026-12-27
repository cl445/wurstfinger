//
//  GestureTouchdownPlumbingTests.swift
//  WurstfingerTests
//
//  The gesture path places the touchdown on the key's nominal cell, whatever
//  resizing did to the touch cell, and carries the feature vector along
//  (offset learning §4.1, telemetry §13).
//

import SwiftUI
import Testing
@testable import WurstfingerApp

struct GestureTouchdownPlumbingTests {
    /// A 100×60 grid cell at (10, 10) with a 4 pt gap to the right and below.
    private let touchCell = CGRect(x: 10, y: 10, width: 104, height: 64)
    private let gapInsets = EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 4)

    @Test func theCenterOfTheDrawnKeyIsTheOrigin() throws {
        let geometry = KeyTouchGeometry(gapInsets: gapInsets)
        let touchdown = try #require(geometry.touchdown(at: CGPoint(x: 60, y: 40), inTouchCell: touchCell))
        #expect(abs(touchdown.position.x - 0.5) < 1e-9)
        #expect(abs(touchdown.position.y - 0.5) < 1e-9)
        #expect(!touchdown.isReassigned)
    }

    @Test func resizingDoesNotMoveTheTouchdown() throws {
        // Both vertical lines moved 20 pt to the right.
        let geometry = KeyTouchGeometry(
            gapInsets: gapInsets,
            resizingCompensation: EdgeInsets(top: 0, leading: -20, bottom: 0, trailing: 20)
        )
        let touchdown = try #require(
            geometry.touchdown(at: CGPoint(x: 60, y: 40), inTouchCell: touchCell.offsetBy(dx: 20, dy: 0))
        )
        #expect(abs(touchdown.position.x - 0.5) < 1e-9)
        #expect(!touchdown.isReassigned)
    }

    @Test func aTouchOnGainedGroundIsReassigned() throws {
        let geometry = KeyTouchGeometry(
            gapInsets: gapInsets,
            resizingCompensation: EdgeInsets(top: 0, leading: -20, bottom: 0, trailing: 20)
        )
        let touchdown = try #require(
            geometry.touchdown(at: CGPoint(x: 120, y: 40), inTouchCell: touchCell.offsetBy(dx: 20, dy: 0))
        )
        #expect(touchdown.isReassigned)
        #expect(touchdown.position.x > 1)
    }

    /// A key may be drawn beyond the keyboard's edge and takes touches there.
    @Test func aTouchBeyondAFixedEdgeIsNotReassigned() throws {
        let touchdown = try #require(
            KeyTouchGeometry(gapInsets: gapInsets).touchdown(at: CGPoint(x: 8, y: 40), inTouchCell: touchCell)
        )
        #expect(!touchdown.isReassigned)
    }

    @Test func anUnmeasuredCellGivesNoTouchdown() {
        #expect(KeyTouchGeometry().touchdown(at: .zero, inTouchCell: .zero) == nil)
    }

    @Test func classificationCarriesFeatures() {
        // A degenerate (no-displacement) path classifies as a tap and still
        // carries the extracted feature vector.
        let result = KeyGestureRecognizer.classify(positions: [.zero, .zero])
        #expect(result.gesture == .tap)
        #expect(result.features != nil)
    }

    @Test func anAccessibilityActionReportsNoTouchdown() {
        #expect(KeyAccessibilityActions.classification(.tap).touchdown == nil)
    }

    @Test func aSequenceMeasuresItsDurationFromTheFirstContact() {
        var sequence = KeyGestureSequence()
        #expect(sequence.duration(at: 1) == nil)
        _ = sequence.handleChanged(translation: .zero, time: 1)
        _ = sequence.handleChanged(translation: .zero, time: 1.5)
        #expect(sequence.duration(at: 2) == 1)
        sequence.handleCancelled()
        #expect(sequence.duration(at: 3) == nil)
    }
}
