//
//  SwipeBiasModelTests.swift
//  WurstfingerTests
//
//  Tests for the swipe-sector bias model (spec §14): the residual, learning,
//  shrinkage and clamping, the corrected sector lookup, and persistence.
//

import CoreGraphics
import Foundation
import Testing
@testable import WurstfingerApp

struct SwipeBiasModelTests {
    private let regime = TouchRegime(orientation: .portrait, posture: .oneThumbRight)

    private func learnedModel(sector: GestureType, residual: Double, count: Int) -> SwipeBiasModel {
        var model = SwipeBiasModel(regime: regime)
        for _ in 0 ..< count {
            model.learn(sector: sector, residual: residual)
        }
        return model
    }

    /// `atan2` reports angles just past the left as close to −π.
    @Test func theResidualIsContinuousAcrossTheSeam() throws {
        let above = try #require(GestureType.swipeLeft.sectorResidual(ofAngle: .pi - 0.1))
        let below = try #require(GestureType.swipeLeft.sectorResidual(ofAngle: -.pi + 0.1))
        #expect(abs(above + 0.1) < 1e-9)
        #expect(abs(below - 0.1) < 1e-9)
    }

    @Test func otherGesturesHaveNoResidual() {
        for gesture in GestureType.allCases where !gesture.isSwipe {
            #expect(gesture.sectorResidual(ofAngle: 0) == nil)
        }
    }

    @Test func learnsConstantResidualExactly() {
        let model = learnedModel(sector: .swipeRight, residual: 0.15, count: 40)
        #expect(abs(model.bias(for: .swipeRight) - 0.15) < 0.01)
        #expect(model.maturity == 40)
    }

    /// The displayed number keeps counting where the estimator's count stops.
    @Test func swipeCountIsNotCapped() {
        let model = learnedModel(sector: .swipeRight, residual: 0.1, count: 400)
        #expect(model.sectors[GestureType.swipeRight.rawValue]?.swipeCount == 400)
        #expect(model.maturity == SwipeBiasConfiguration.default.nMax)
    }

    @Test func biasIsClampedBelowHalfSector() {
        let model = learnedModel(sector: .swipeRight, residual: 0.45, count: 200)
        #expect(model.bias(for: .swipeRight) == SwipeBiasConfiguration.default.clampRadians)
        #expect(SwipeBiasConfiguration.default.clampRadians < .pi / 8)
    }

    /// A user's overall rotation transfers to sparsely used directions.
    @Test func unseenSectorBorrowsGlobalBias() {
        let model = learnedModel(sector: .swipeRight, residual: 0.2, count: 100)
        #expect(abs(model.bias(for: .swipeUp) - 0.2) < 0.02)
    }

    @Test func sectorMeanDominatesWithEnoughSamples() {
        var model = learnedModel(sector: .swipeRight, residual: 0.2, count: 100)
        for _ in 0 ..< 100 {
            model.learn(sector: .swipeLeft, residual: -0.2)
        }
        #expect(model.bias(for: .swipeRight) > 0.15)
        #expect(model.bias(for: .swipeLeft) < -0.15)
    }

    /// In every direction, so that the rotation is also checked across ±π.
    @Test(arguments: GestureType.allCases.filter(\.isSwipe), [-1.0, 1])
    func correctedGestureRescuesBoundaryMiss(sector: GestureType, side: Double) throws {
        let model = learnedModel(sector: sector, residual: side * 12 * .pi / 180, count: 40)
        let center = try #require(sector.sectorCenter)
        let measured = CGFloat(remainder(center + side * 25 * .pi / 180, 2 * .pi))
        #expect(KeyGestureRecognizer.angleToGestureType(measured) != sector)
        #expect(model.correctedGesture(measuredAngle: measured) == sector)
    }

    @Test(arguments: GestureType.allCases.filter(\.isSwipe))
    func correctedGestureIsIdentityWithoutData(sector: GestureType) throws {
        let center = try #require(sector.sectorCenter)
        #expect(SwipeBiasModel(regime: regime).correctedGesture(measuredAngle: CGFloat(center)) == sector)
    }

    @Test func persistedModelLoadsUnchanged() {
        let store = SwipeBiasStore(defaults: InMemoryUserDefaults())
        let model = learnedModel(sector: .swipeDown, residual: 0.1, count: 20)
        var snapshot = store.load()
        snapshot.regimes[regime.key] = model.sectors
        #expect(store.save(snapshot))
        #expect(SwipeBiasModel(regime: regime, snapshot: store.load()).sectors == model.sectors)

        store.reset(regimeKeys: TouchRegime.keys(for: regime.posture))
        #expect(store.load().regimes.isEmpty)
    }
}
