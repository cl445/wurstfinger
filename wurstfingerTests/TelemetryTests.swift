//
//  TelemetryTests.swift
//  WurstfingerTests
//
//  Tests for gesture telemetry (§13) and the counterfactual benefit metric (§8).
//

import CoreGraphics
import Foundation
import Testing
@testable import WurstfingerApp

struct TelemetryAggregateTests {
    @Test func featureStatMatchesSampleStatistics() {
        var stat = FeatureStat()
        [2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0].forEach { stat.add($0) }
        #expect(stat.count == 8)
        #expect(abs(stat.mean - 5.0) < 1e-9)
        // Sample std dev of that classic set is ~2.138 (variance 32/7).
        #expect(abs(stat.stdDev - (32.0 / 7.0).squareRoot()) < 1e-9)
    }

    @Test func histogramSeparatesTheSidesOfTheThreshold() {
        var histogram = FeatureHistogram()
        [-1, 0, 0.99, 1, 1.99, 50, .nan, .infinity].forEach { histogram.add(ratio: $0) }
        #expect(histogram.counts == [2, 0, 0, 0, 1, 1, 0, 0, 0, 2])
    }

    @Test func errorRatesReflectCounterfactual() {
        var metric = CounterfactualMetric()
        metric.taps = 10
        metric.deletes = 3 // observed backspaces with correction on
        metric.caught = 2 // would-have-been errors the correction prevented
        metric.caused = 1 // errors the correction introduced
        #expect(abs(metric.errorRateWith - 0.3) < 1e-9) // 3 / 10
        #expect(abs(metric.errorRateWithout - 0.4) < 1e-9) // (3 + 2 - 1) / 10
        #expect(metric.net == 1)
    }

    @Test func emptyMetricHasZeroRates() {
        #expect(CounterfactualMetric().errorRateWith == 0)
        #expect(CounterfactualMetric().errorRateWithout == 0)
    }
}

struct TelemetryControllerTests {
    private let regime = TouchRegime(orientation: .portrait, posture: .twoThumb)

    private func makeController(
        defaults: UserDefaults = InMemoryUserDefaults(), isEnabled: Bool = true, window: Int = 3
    ) -> TelemetryController {
        TelemetryController(
            store: GestureTelemetryStore(defaults: defaults),
            saveEvery: 1,
            window: window,
            isEnabled: { isEnabled },
            currentRegime: { regime }
        )
    }

    private func recordTap(_ controller: TelemetryController, isReassigned: Bool = false) {
        controller.recordGesture(
            .tap, isReturn: false, features: .empty(),
            touchdown: KeyTouchdown(position: CGPoint(x: 0.5, y: 0.5), isReassigned: isReassigned),
            characterCount: 1
        )
    }

    private func recordSwipe(_ controller: TelemetryController, _ gesture: GestureType = .swipeUp) {
        controller.recordGesture(gesture, isReturn: false, features: .empty(), characterCount: 1)
    }

    private func telemetry(_ controller: TelemetryController, _ classKey: String) -> ClassTelemetry? {
        controller.snapshot.classes[regime.key]?[classKey]
    }

    // MARK: - Class keys and features (§13)

    @Test func classKeyEmbedsTheDirection() {
        #expect(TelemetryController.classKey(.tap, isReturn: false) == "tap")
        #expect(TelemetryController.classKey(.swipeUp, isReturn: false) == "swipe.swipeUp")
        #expect(TelemetryController.classKey(.swipeUp, isReturn: true) == "returnSwipe")
        #expect(TelemetryController.classKey(.longPress, isReturn: false) == "longPress")
        #expect(TelemetryController.classKey(.circularClockwise, isReturn: false) == "circle.clockwise")
        #expect(TelemetryController.classKey(.circularCounterclockwise, isReturn: false) == "circle.counterclockwise")
    }

    @Test(arguments: GestureType.allCases.filter(\.isSwipe))
    func sectorCentersAgreeWithTheClassifier(gesture: GestureType) throws {
        let center = try #require(gesture.sectorCenter)
        #expect(KeyGestureRecognizer.angleToGestureType(center) == gesture)
    }

    /// The angle itself jumps from +π to −π here.
    @Test func leftSwipesOnBothSidesOfTheSeamAverageToTheirCenter() throws {
        let residuals = try [-10.0, 10.0].map { offset in
            let end = CGPoint(x: -100, y: 100 * tan(offset * .pi / 180))
            let features = GestureFeatures.extract(from: [.zero, end])
            return try #require(
                TelemetryController.featureValues(features, gesture: .swipeLeft, isReturn: false)["sectorResidual"]
            )
        }
        #expect(abs(residuals[0] + residuals[1]) < 1e-6)
        #expect(abs(abs(residuals[0]) - 10 * .pi / 180) < 1e-6)
    }

    // MARK: - Acceptance

    @Test func acceptedGesturesContributeTheirFeatures() {
        let controller = makeController(window: 1)
        recordTap(controller)
        #expect(telemetry(controller, "tap") == nil)
        recordTap(controller)
        #expect(telemetry(controller, "tap")?.total == 1)
        #expect(telemetry(controller, "tap")?.features["pathSeparation"]?.count == 1)
        #expect(telemetry(controller, "tap")?.primaryFeatureHistogram.counts.first == 1)
    }

    @Test func disabledRecordsNothing() {
        let defaults = InMemoryUserDefaults()
        let controller = makeController(defaults: defaults, isEnabled: false)
        recordSwipe(controller)
        for _ in 0 ..< 30 {
            controller.recordUserDelete()
        }
        controller.acceptPending()
        controller.persist()
        #expect(controller.snapshot == .empty())
        #expect(defaults.data(forKey: TelemetrySnapshot.storageKey) == nil)
    }

    @Test func aDeleteChargesTheGestureItCorrectsButNotItsFeatures() {
        let controller = makeController()
        recordTap(controller)
        recordSwipe(controller)
        controller.recordUserDelete()
        controller.acceptPending()
        #expect(telemetry(controller, "swipe.swipeUp")?.corrections == 1)
        #expect(telemetry(controller, "swipe.swipeUp")?.features.isEmpty == true)
        #expect(telemetry(controller, "tap")?.corrections == 0)
        #expect(controller.snapshot.counterfactual[regime.key]?.deletes == 0)
    }

    @Test func holdingDeleteNeverExceedsAHundredPercent() {
        let controller = makeController()
        controller.recordGesture(.circularClockwise, isReturn: false, features: .empty(), characterCount: 1)
        for _ in 0 ..< 20 {
            controller.recordUserDelete()
        }
        #expect(telemetry(controller, "circle.clockwise")?.correctionRate == 1)
    }

    // MARK: - Counterfactual benefit (§8)

    @Test func keptReassignedTapCountsAsCaught() {
        let controller = makeController()
        recordTap(controller, isReassigned: true)
        controller.acceptPending()
        let metric = controller.snapshot.counterfactual[regime.key]
        #expect(metric == CounterfactualMetric(taps: 1, deletes: 0, caught: 1, caused: 0))
    }

    @Test func deletedReassignedTapCountsAsCaused() {
        let controller = makeController()
        recordTap(controller, isReassigned: true)
        controller.recordUserDelete()
        let metric = controller.snapshot.counterfactual[regime.key]
        #expect(metric == CounterfactualMetric(taps: 1, deletes: 1, caught: 0, caused: 1))
    }

    @Test func keptOrdinaryTapAddsNoError() {
        let controller = makeController()
        recordTap(controller)
        controller.acceptPending()
        let metric = controller.snapshot.counterfactual[regime.key]
        #expect(metric == CounterfactualMetric(taps: 1, deletes: 0, caught: 0, caused: 0))
    }

    // MARK: - Persistence

    @Test func persistsAcrossReload() {
        let defaults = InMemoryUserDefaults()
        let controller = makeController(defaults: defaults)
        recordTap(controller, isReassigned: true)
        controller.acceptPending()
        controller.persist()
        #expect(GestureTelemetryStore(defaults: defaults).load() == controller.snapshot)
        #expect(controller.snapshot.classes[regime.key]?["tap"]?.total == 1)
    }

    @Test func aResetInTheHostAppIsNotUndone() {
        let defaults = InMemoryUserDefaults()
        let controller = makeController(defaults: defaults)
        recordTap(controller)
        controller.acceptPending()
        GestureTelemetryStore(defaults: defaults).resetAll()
        recordTap(controller)
        controller.acceptPending()
        #expect(controller.snapshot.classes.isEmpty)
    }
}
