//
//  PreviewFitScaleTests.swift
//  wurstfingerTests
//

import CoreGraphics
import Testing
@testable import WurstfingerApp

struct PreviewFitScaleTests {
    @Test func aKeyboardThatFitsKeepsItsSize() {
        let scale = InteractiveKeyboardPreview.fitScale(
            for: CGSize(width: 370, height: 260), in: CGSize(width: 400, height: 300)
        )
        #expect(scale == 1)
    }

    /// The tighter of the two dimensions decides, so nothing is clipped.
    @Test func aKeyboardThatDoesNotFitShrinksByTheTighterDimension() {
        let content = CGSize(width: 400, height: 260)
        #expect(InteractiveKeyboardPreview.fitScale(for: content, in: CGSize(width: 400, height: 130)) == 0.5)
        #expect(InteractiveKeyboardPreview.fitScale(for: content, in: CGSize(width: 100, height: 260)) == 0.25)
    }

    /// The first layout pass can propose nothing; a zero scale would make the
    /// view transform singular.
    @Test func anEmptyProposalNeverScalesToZero() {
        let scale = InteractiveKeyboardPreview.fitScale(for: CGSize(width: 370, height: 260), in: .zero)
        #expect(scale > 0)
    }
}
