//
//  UnevenReturnSwipeTests.swift
//  WurstfingerTests
//
//  Return swipes whose two legs were drawn at very different speeds, or whose
//  return leg lost samples to a main-thread stall, and the plain swipes and
//  glitches that must not be mistaken for them.
//

import CoreGraphics
import Foundation
import Testing
@testable import WurstfingerApp

struct UnevenReturnSwipeTests {
    private struct Sample {
        let time: TimeInterval
        let position: CGPoint
    }

    /// Minimum-jerk position (0...1) after `share` of a movement's duration.
    private func eased(_ share: Double) -> Double {
        let clamped = min(1, max(0, share))
        return clamped * clamped * clamped * (10 - 15 * clamped + 6 * clamped * clamped)
    }

    /// A finger that travels `length` along `degrees` and then `retreat`
    /// (as a share of `length`) back again.
    private func strokes(
        length: Double, degrees: Double, out: TimeInterval, back: TimeInterval, retreat: Double, rate: Double
    ) -> [[Sample]] {
        let radians = degrees * .pi / 180
        return [0.1, 0.35, 0.6, 0.85].map { phase in
            let end = out + back
            let times = [0] + Array(stride(from: phase / rate, to: end, by: 1 / rate)) + [end]
            return times.map { time in
                let distance = time < out
                    ? length * eased(time / out)
                    : length * (1 - retreat * eased((time - out) / back))
                return Sample(
                    time: time, position: CGPoint(x: distance * cos(radians), y: distance * sin(radians))
                )
            }
        }
    }

    private func classify(_ samples: [Sample], timed: Bool = true) -> GestureClassification {
        var sequence = KeyGestureSequence()
        for sample in samples.dropFirst() {
            _ = sequence.handleChanged(
                translation: CGSize(width: sample.position.x, height: sample.position.y),
                time: timed ? sample.time : nil
            )
        }
        // The lift-off repeats the last position a moment later.
        let last = samples[samples.count - 1]
        return sequence.handleEnded(
            translation: CGSize(width: last.position.x, height: last.position.y),
            aspectRatio: 1, time: timed ? last.time + 0.008 : nil
        )
    }

    @Test(arguments: [60.0, 120])
    func completeReturnSwipesAreRecognizedAtAnyLegRatio(rate: Double) {
        var misses: [String] = []
        for degrees in stride(from: 0.0, to: 360, by: 45) {
            let expected = KeyGestureRecognizer.gestureType(forDegrees: CGFloat(degrees))
            for length in [40.0, 60, 80, 110] {
                for out in [0.05, 0.1, 0.2, 0.4] {
                    for back in [0.05, 0.1, 0.2, 0.4] {
                        for retreat in [0.8, 1, 1.15] {
                            for stroke in strokes(
                                length: length, degrees: degrees, out: out, back: back, retreat: retreat, rate: rate
                            ) {
                                let result = classify(stroke)
                                if result.gesture != expected || !result.isReturn {
                                    misses.append("\(Int(degrees))° \(Int(length))pt \(out)s/\(back)s -> \(result)")
                                }
                            }
                        }
                    }
                }
            }
        }
        #expect(misses.isEmpty, "\(misses.count) missed: \(misses.prefix(5))")
    }

    /// A finger that snaps back a little while lifting still drew a plain swipe.
    @Test(arguments: [60.0, 120])
    func quickHookBacksStayPlainSwipes(rate: Double) {
        var misreads: [String] = []
        for degrees in stride(from: 0.0, to: 360, by: 45) {
            for length in [40.0, 60, 80, 110] {
                for out in [0.2, 0.3, 0.6] {
                    for retreat in [0.1, 0.2, 0.3] {
                        for stroke in strokes(
                            length: length, degrees: degrees, out: out, back: 0.03, retreat: retreat, rate: rate
                        ) where classify(stroke).isReturn {
                            misreads.append("\(Int(degrees))° \(Int(length))pt \(out)s retreat \(retreat)")
                        }
                    }
                }
            }
        }
        #expect(misreads.isEmpty, "\(misreads.count) read as return: \(misreads.prefix(5))")
    }

    /// The path share alone puts a 45 % hook-back in the middle of the path;
    /// the stricter ratio is what keeps it a plain swipe.
    @Test func aHookBackNearTheEndNeedsMoreThanItsPathShare() {
        let positions = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 55].map { CGPoint(x: $0, y: 0) }
        let features = GestureFeatures.extract(from: positions)
        #expect(features.returnRatio < features.thresholds.maxReturnRatio)
        #expect(features.thresholds.returnDisplacementRange.contains(features.maxDisplacementPathShare))
        #expect(!features.isReturn)
    }

    // MARK: - Sampling stalls

    private let stalled: [CGFloat] = [0, 5, 22, 48, 70, 79, 80, 20]

    /// `stalled` sampled at 60 Hz, with `gap` before the last sample.
    private func stalledStroke(gap: TimeInterval, last: CGPoint? = nil) -> [Sample] {
        let frame = 1.0 / 60
        return stalled.enumerated().map { index, x in
            guard index == stalled.count - 1 else {
                return Sample(time: Double(index) * frame, position: CGPoint(x: x, y: 0))
            }
            return Sample(time: Double(index - 1) * frame + gap, position: last ?? CGPoint(x: x, y: 0))
        }
    }

    @Test func aReturnLegCutShortByAStallIsStillAReturnSwipe() {
        for gap in [0.034, 0.05, 0.08] {
            let result = classify(stalledStroke(gap: gap))
            #expect(result.gesture == .swipeRight)
            #expect(result.isReturn, "gap \(gap)")
        }
    }

    /// The same positions without a gap are a touch glitch, after a long
    /// silence a glitch at lift-off, and without times undecidable.
    @Test func theSameJumpWithoutASamplingGapStaysAGlitch() {
        #expect(!classify(stalledStroke(gap: 1.0 / 60)).isReturn)
        #expect(!classify(stalledStroke(gap: 1.0 / 120)).isReturn)
        #expect(!classify(stalledStroke(gap: 0.3)).isReturn)
        #expect(!classify(stalledStroke(gap: 0.05), timed: false).isReturn)
    }

    @Test func aJumpAcrossAGapThatDoesNotHeadHomeIsRejected() {
        for last in [CGPoint(x: 80, y: 70), CGPoint(x: 80, y: -70), CGPoint(x: 20, y: 90), CGPoint(x: -120, y: 0)] {
            let result = classify(stalledStroke(gap: 0.05, last: last))
            #expect(result.gesture == .swipeRight, "\(last)")
            #expect(!result.isReturn, "\(last)")
        }
    }

    /// Closer on screen, but farther once the key's width is normalized away.
    /// From five samples on, smoothing moves the points as well.
    @Test(arguments: [
        [CGPoint.zero, CGPoint(x: 30, y: 0), CGPoint(x: 80, y: 0), CGPoint(x: 0, y: 70)],
        [CGPoint.zero, CGPoint(x: 10, y: 0), CGPoint(x: 40, y: 0), CGPoint(x: 80, y: 0), CGPoint(x: -10, y: 50)],
    ])
    func aJumpAcrossAGapOnAWideKeyKeepsTheDirection(points: [CGPoint]) {
        let result = KeyGestureRecognizer.classify(positions: points, aspectRatio: 1.5, trailingGap: 0.05)
        #expect(result.gesture == .swipeRight)
    }

    @Test func aGapDoesNotLeakIntoTheNextTouch() {
        var sequence = KeyGestureSequence()
        _ = sequence.handleChanged(translation: CGSize(width: 5, height: 0), time: 1)
        _ = sequence.handleChanged(translation: CGSize(width: 9, height: 0), time: 1.05)
        #expect(sequence.trailingGap != nil)
        sequence.handleCancelled()
        #expect(sequence.trailingGap == nil)
        _ = sequence.handleChanged(translation: CGSize(width: 5, height: 0), time: 9)
        #expect(sequence.trailingGap == nil)
    }
}
