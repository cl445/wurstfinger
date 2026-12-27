//
//  RunningOffsetTests.swift
//  WurstfingerTests
//
//  Tests for the bounded-influence running-mean estimator (spec §4.2 Step 1).
//

import Foundation
import Testing
@testable import WurstfingerApp

struct RunningOffsetTests {
    private let config = TouchOffsetConfiguration.default

    @Test func convergesUnbiasedToConstantBias() {
        var o = RunningOffset(spreadPrior: config.spreadPrior)
        for _ in 0 ..< 300 {
            o.update(sample: 0.12, config: config)
        }
        #expect(abs(o.mean - 0.12) < 0.005)
    }

    @Test func huberClipBoundsSingleSampleInfluence() {
        var o = RunningOffset(spreadPrior: config.spreadPrior)
        // First sample is huge but should be clipped to ±c·spread, not jump to 5.
        o.update(sample: 5.0, config: config)
        #expect(o.mean <= config.huberC * config.spreadPrior + 1e-9)
    }

    @Test func outlierGateRejectsAfterWarmup() {
        var o = RunningOffset(spreadPrior: config.spreadPrior)
        for _ in 0 ..< config.warmup {
            o.update(sample: 0.0, config: config)
        }
        let before = o.mean
        let used = o.update(sample: 5.0, config: config)
        #expect(used == false)
        #expect(o.mean == before)
    }

    @Test func gateInactiveBeforeWarmup() {
        var o = RunningOffset(spreadPrior: config.spreadPrior)
        // First sample (count < warmup) is never gated, only clipped.
        let used = o.update(sample: 5.0, config: config)
        #expect(used == true)
    }

    @Test func nMaxGivesPlasticity() {
        // Small nMax → behaves like an EMA, old state gets overwritten.
        let plastic = TouchOffsetConfiguration(
            nMax: 5, huberC: 100, kGate: 100, betaMad: 0.05, warmup: 100,
            spreadPrior: 1.0, spreadFloor: 0.03, restartAfterRejections: 5,
            kappa: 8, clampFraction: 0.35, lambdaRidge: 8,
            acceptanceWindow: 3, maxTapDuration: 0.5, interiorMargin: 0.10, applyOn: 12
        )
        var o = RunningOffset(spreadPrior: plastic.spreadPrior)
        for _ in 0 ..< 20 {
            o.update(sample: 0.0, config: plastic)
        }
        #expect(abs(o.mean) < 0.01)
        for _ in 0 ..< 50 {
            o.update(sample: 1.0, config: plastic)
        }
        #expect(o.mean > 0.9) // overwritten toward the new value
    }

    /// A precise typist whose bias flips, e.g. after moving the keyboard. The
    /// old spread rejects every new sample.
    @Test func aLastingChangeIsRelearnedDespiteTheOutlierGate() {
        var offset = RunningOffset(spreadPrior: config.spreadPrior)
        for index in 0 ..< 300 {
            offset.update(sample: 0.15 + (index.isMultiple(of: 2) ? 0.02 : -0.02), config: config)
        }
        for index in 0 ..< 60 {
            offset.update(sample: -0.15 + (index.isMultiple(of: 2) ? 0.02 : -0.02), config: config)
        }
        #expect(abs(offset.mean + 0.15) < 0.03)
    }

    @Test func scatteredOutliersDoNotRestartTheEstimate() {
        var offset = RunningOffset(spreadPrior: config.spreadPrior)
        for _ in 0 ..< 100 {
            offset.update(sample: 0.1, config: config)
        }
        let before = offset.mean
        for index in 0 ..< 40 {
            offset.update(sample: index.isMultiple(of: 2) ? 0.9 : -0.9, config: config)
        }
        #expect(offset.mean == before)
    }

    @Test func identicalSamplesDoNotCloseTheGate() {
        var offset = RunningOffset(spreadPrior: config.spreadPrior)
        for _ in 0 ..< 300 {
            offset.update(sample: 0, config: config)
        }
        let isUsed = offset.update(sample: 0.05, config: config)
        #expect(isUsed)
    }
}
