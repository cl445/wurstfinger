//
//  TouchOffsetModel.swift
//  Wurstfinger
//
//  Per-regime Empirical-Bayes touch-offset model (spec §4.2). Stores per-key
//  running offset means; the reach surface is *derived* (fitted from the means)
//  and the per-key deviation is *implicit* via shrinkage (§3.3). All spatial
//  quantities are in key-pitch fractions; the applied offset is returned as a
//  `CGVector` in the same units (P7 converts to points and feeds the cell-frame
//  resizing, §5.4/§5.5).
//

import CoreGraphics
import Foundation

/// Per-key state: both axes plus the key's normalized position in the keyboard.
struct KeyOffsetState: Codable, Equatable {
    var x: RunningOffset
    var y: RunningOffset
    /// Normalized horizontal position in the keyboard `[0,1]` (§5.2).
    var posU: Double
    /// Normalized vertical position in the keyboard `[0,1]`.
    var posV: Double
    /// All taps ever learned, for display. Unlike `count` it is not capped.
    var tapCount = 0

    init(spreadPrior: Double, posU: Double, posV: Double) {
        x = RunningOffset(spreadPrior: spreadPrior)
        y = RunningOffset(spreadPrior: spreadPrior)
        self.posU = posU
        self.posV = posV
    }

    /// Maturity of this key (min of the two axes' counts).
    var count: Int {
        min(x.count, y.count)
    }
}

struct TouchOffsetModel {
    let regime: TouchRegime
    let config: TouchOffsetConfiguration
    private(set) var keys: [String: KeyOffsetState]

    init(regime: TouchRegime, config: TouchOffsetConfiguration = .default, keys: [String: KeyOffsetState] = [:]) {
        self.regime = regime
        self.config = config
        self.keys = keys
    }

    // MARK: - Learning (§4.2 Step 1)

    /// Folds one accepted tap into the model; the plausibility gates are the
    /// caller's (`TouchLearningController`).
    /// `sampleX/Y` = `rawTouchdown − trueCenter(key)` in pitch fractions (§4.1).
    mutating func learn(keyId: String, posU: Double, posV: Double, sampleX: Double, sampleY: Double) {
        var state = keys[keyId] ?? KeyOffsetState(spreadPrior: config.spreadPrior, posU: posU, posV: posV)
        state.posU = posU
        state.posV = posV
        state.tapCount += 1
        state.x.update(sample: sampleX, config: config)
        state.y.update(sample: sampleY, config: config)
        keys[keyId] = state
    }

    /// Regime maturity (Σ per-key counts) — drives the apply gate (§4.4).
    var maturity: Int {
        keys.values.reduce(0) { $0 + $1.count }
    }

    // MARK: - Application (§4.2 Step 2 + 3)

    /// The clamped offset of every learned key, in pitch fractions.
    func allOffsets() -> [String: CGVector] {
        offsets(at: keys.mapValues { CGPoint(x: $0.posU, y: $0.posV) })
    }

    /// The clamped offset for each of the given keys, in pitch fractions. A key
    /// without samples of its own gets the reach surface's value at its place.
    /// Fits the surface(s) once per call.
    func offsets(at positions: [String: CGPoint]) -> [String: CGVector] {
        let priorX = fitSurface { $0.x.mean } weight: { $0.x.count }
        let priorY = fitSurface { $0.y.mean } weight: { $0.y.count }
        return positions.reduce(into: [:]) { result, entry in
            let (keyId, position) = entry
            let state = keys[keyId]
            let offset = CGVector(
                dx: shrink(state?.x, toward: priorX(position.x, position.y)),
                dy: shrink(state?.y, toward: priorY(position.x, position.y))
            )
            result[keyId] = Self.clampMagnitude(offset, maxMagnitude: config.clampFraction)
        }
    }

    /// Offset for a single learned key (convenience; refits the surface).
    /// Returns `.zero` for unknown keys.
    func offset(forKeyId id: String) -> CGVector {
        allOffsets()[id] ?? .zero
    }

    /// Partial pooling: the more samples, the closer to the key's own mean.
    private func shrink(_ estimate: RunningOffset?, toward prior: Double) -> Double {
        guard let estimate else { return prior }
        let count = Double(estimate.count)
        return prior + (estimate.mean - prior) * count / (count + config.kappa)
    }

    // MARK: - Surface fitting

    /// Fits the reach surface for one axis and returns an evaluator
    /// `(posU, posV) → prior`. Handles the twoThumb left/right split (§3.2),
    /// where each half is fitted with a **half-local** `u ∈ [0,1]` (§5.2).
    private func fitSurface(
        _ mean: (KeyOffsetState) -> Double,
        weight: (KeyOffsetState) -> Int
    ) -> (Double, Double) -> Double {
        if regime.posture.usesSplitSurface {
            let basis = SurfaceBasis.linear
            var left: [SurfacePoint] = []
            var right: [SurfacePoint] = []
            for state in keys.values {
                let w = Double(weight(state))
                if state.posU < 0.5 {
                    left.append(SurfacePoint(u: state.posU * 2, v: state.posV, target: mean(state), weight: w))
                } else {
                    right.append(SurfacePoint(u: (state.posU - 0.5) * 2, v: state.posV, target: mean(state), weight: w))
                }
            }
            let surfL = ReachSurfaceFitter.fit(points: left, basis: basis, lambda: config.lambdaRidge)
            let surfR = ReachSurfaceFitter.fit(points: right, basis: basis, lambda: config.lambdaRidge)
            return { u, v in
                u < 0.5 ? surfL.evaluate(u: u * 2, v: v) : surfR.evaluate(u: (u - 0.5) * 2, v: v)
            }
        } else {
            let basis = SurfaceBasis.bilinear
            let points = keys.values.map {
                SurfacePoint(u: $0.posU, v: $0.posV, target: mean($0), weight: Double(weight($0)))
            }
            let surface = ReachSurfaceFitter.fit(points: points, basis: basis, lambda: config.lambdaRidge)
            return { u, v in surface.evaluate(u: u, v: v) }
        }
    }

    /// Scales a 2D vector down to `maxMagnitude` if it exceeds it (§4.3 clamp).
    static func clampMagnitude(_ v: CGVector, maxMagnitude: Double) -> CGVector {
        let mag = (v.dx * v.dx + v.dy * v.dy).squareRoot()
        guard mag > maxMagnitude, mag > 0 else { return v }
        let scale = maxMagnitude / mag
        return CGVector(dx: v.dx * scale, dy: v.dy * scale)
    }
}
