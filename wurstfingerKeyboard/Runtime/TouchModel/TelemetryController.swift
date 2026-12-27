//
//  TelemetryController.swift
//  Wurstfinger
//
//  Records gesture telemetry (§13) and the counterfactual benefit metric (§8)
//  from the gesture path. Both share the acceptance filter with learning
//  (§4.1): a gesture counts as kept when it ages out of the veto window, and as
//  corrected when a user delete removes what it typed. For a tap that only the
//  correction assigned to its key, kept means `caught` and corrected means
//  `caused`. Inert unless the feature is enabled.
//

import Foundation

final class TelemetryController {
    /// A gesture awaiting acceptance.
    private struct PendingGesture {
        let regimeKey: String
        let classKey: String
        let features: [String: Double]
        /// The feature that decides the gesture's class, relative to its
        /// threshold.
        let primaryFeatureRatio: Double?
        /// For taps: whether the correction changed which key was hit.
        let isReassigned: Bool?
    }

    private let store: GestureTelemetryStore
    private let saveEvery: Int
    private let tracker: AcceptanceTracker<PendingGesture>

    private(set) var snapshot: TelemetrySnapshot

    private let isEnabled: () -> Bool
    private let currentRegime: () -> TouchRegime

    private var dirtyCount = 0

    init(
        store: GestureTelemetryStore,
        saveEvery: Int = 20,
        window: Int = TouchOffsetConfiguration.default.acceptanceWindow,
        isEnabled: @escaping () -> Bool,
        currentRegime: @escaping () -> TouchRegime
    ) {
        self.store = store
        self.saveEvery = saveEvery
        tracker = AcceptanceTracker(window: window)
        snapshot = store.load()
        self.isEnabled = isEnabled
        self.currentRegime = currentRegime
    }

    // MARK: - Input events

    func recordGesture(
        _ gesture: GestureType,
        isReturn: Bool,
        features: GestureFeatures?,
        touchdown: KeyTouchdown? = nil,
        characterCount: Int
    ) {
        guard isEnabled() else { return }
        let isTap = gesture == .tap && !isReturn
        let pending = PendingGesture(
            regimeKey: currentRegime().key,
            classKey: Self.classKey(gesture, isReturn: isReturn),
            features: features.map { Self.featureValues($0, gesture: gesture, isReturn: isReturn) } ?? [:],
            primaryFeatureRatio: features.map { Self.primaryFeatureRatio($0, gesture: gesture, isReturn: isReturn) },
            isReassigned: isTap ? touchdown?.isReassigned : nil
        )
        tracker.record(pending, characterCount: characterCount).forEach { resolve($0, isCorrected: false) }
    }

    /// Records input that typed something but is no gesture to count.
    func recordOtherInput(characterCount: Int) {
        guard isEnabled() else { return }
        tracker.record(nil, characterCount: characterCount).forEach { resolve($0, isCorrected: false) }
    }

    func recordUserDelete() {
        guard isEnabled(), let vetoed = tracker.recordUserDelete() else { return }
        resolve(vetoed, isCorrected: true)
    }

    /// The cursor left the pending gestures' text; their outcome is unknown.
    func discardPending() {
        tracker.discard()
    }

    /// The user is done with the text: what they left standing was right.
    func acceptPending() {
        tracker.flush().forEach { resolve($0, isCorrected: false) }
    }

    private func resolve(_ gesture: PendingGesture, isCorrected: Bool) {
        var telemetry = snapshot.classes[gesture.regimeKey]?[gesture.classKey] ?? ClassTelemetry()
        telemetry.total += 1
        if isCorrected {
            // No features: the class may be the very thing that was wrong.
            telemetry.corrections += 1
        } else {
            for (name, value) in gesture.features {
                telemetry.features[name, default: FeatureStat()].add(value)
            }
            if let ratio = gesture.primaryFeatureRatio {
                telemetry.primaryFeatureHistogram.add(ratio: ratio)
            }
        }
        snapshot.classes[gesture.regimeKey, default: [:]][gesture.classKey] = telemetry

        if let isReassigned = gesture.isReassigned {
            var metric = snapshot.counterfactual[gesture.regimeKey] ?? CounterfactualMetric()
            metric.taps += 1
            if isCorrected { metric.deletes += 1 }
            if isReassigned {
                if isCorrected { metric.caused += 1 } else { metric.caught += 1 }
            }
            snapshot.counterfactual[gesture.regimeKey] = metric
        }

        dirtyCount += 1
        if dirtyCount >= saveEvery { persist() }
    }

    // MARK: - Persistence

    /// Saves what was recorded since the last save, unless the host app has
    /// reset the data in the meantime: then the reset wins.
    func persist() {
        guard dirtyCount > 0 else { return }
        dirtyCount = 0
        if !store.save(snapshot) {
            snapshot = store.load()
            tracker.discard()
        }
    }

    /// Picks up a reset made in the host app.
    func reload() {
        persist()
        snapshot = store.load()
    }

    // MARK: - Mapping

    /// Collapses a `GestureType` (+ return-swipe flag) into the telemetry class
    /// key, embedding the direction for swipes and circles (§13-C).
    static func classKey(_ gesture: GestureType, isReturn: Bool) -> String {
        if isReturn { return "returnSwipe" }
        switch gesture {
        case .tap: return "tap"
        case .longPress: return "longPress"
        case .circularClockwise: return "circle.clockwise"
        case .circularCounterclockwise: return "circle.counterclockwise"
        default: return "swipe.\(gesture.rawValue)"
        }
    }

    /// The discriminating features recorded per gesture, in the classifier's
    /// native units so they stay comparable to the thresholds (§13-A).
    static func featureValues(
        _ features: GestureFeatures, gesture: GestureType, isReturn: Bool
    ) -> [String: Double] {
        var values = [
            "maxDisplacement": Double(features.maxDisplacement),
            "returnRatio": Double(features.returnRatio),
            "circularity": Double(features.circularity),
            "angularSpan": Double(abs(features.angularSpan)),
            "pathSeparation": Double(features.pathSeparation),
            "turnConsistency": Double(features.turnConsistency),
            "orientedCompactness": Double(features.orientedCompactness),
        ]
        // The deviation, not the angle: an angle jumps from +π to −π in the
        // middle of the left sector, which makes its mean meaningless.
        if !isReturn, let center = gesture.sectorCenter {
            values["sectorResidual"] = remainder(Double(features.maxDisplacementAngle) - center, 2 * .pi)
        }
        return values
    }

    /// 1 is the threshold at which the classifier decides for or against the
    /// gesture's class.
    static func primaryFeatureRatio(
        _ features: GestureFeatures, gesture: GestureType, isReturn: Bool
    ) -> Double {
        let thresholds = features.thresholds
        if isReturn { return Double(features.returnRatio / thresholds.maxReturnRatio) }
        switch gesture {
        case .circularClockwise, .circularCounterclockwise:
            return Double(features.circularity / thresholds.minCircularity)
        default:
            return Double(features.maxDisplacement / thresholds.minSwipeLength)
        }
    }
}

extension GestureType {
    /// Center of a directional swipe's 45° sector in radians (`atan2`
    /// convention: 0 = right, π/2 = down), `nil` for other gestures.
    var sectorCenter: Double? {
        switch self {
        case .swipeRight: 0
        case .swipeDownRight: .pi / 4
        case .swipeDown: .pi / 2
        case .swipeDownLeft: .pi * 3 / 4
        case .swipeLeft: .pi
        case .swipeUpLeft: -.pi * 3 / 4
        case .swipeUp: -.pi / 2
        case .swipeUpRight: -.pi / 4
        default: nil
        }
    }
}
