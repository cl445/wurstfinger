//
//  SwipeBiasModel.swift
//  Wurstfinger
//
//  Per-regime Empirical-Bayes model of the systematic **angular bias** of
//  directional swipes (spec §14). Analogous to `TouchOffsetModel`, but 1D and
//  per swipe *sector* instead of per key: an accepted swipe's classified sector
//  is its intent label (§4.1 self-labeling), and the sample is its deviation
//  from that sector's center. The applied correction rotates the measured angle
//  by the learned bias before the sector lookup, recentering swipes in their
//  sectors and rescuing near-boundary misses.
//
//  Residuals stay within half a sector plus the clamped correction — far from
//  the ±180° wrap — so plain (non-circular) means are exact.
//

import CoreGraphics
import Foundation

// MARK: - Sector geometry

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

    /// How far `angle` deviates from the center of this swipe's sector, in
    /// radians within ±π. `nil` for gestures that are no directional swipe.
    func sectorResidual(ofAngle angle: CGFloat) -> Double? {
        sectorCenter.map { remainder(Double(angle) - $0, 2 * .pi) }
    }
}

// MARK: - Model

/// What is known about the swipes typed as one sector.
struct SwipeSectorState: Codable, Equatable {
    var residual: RunningOffset
    /// All swipes learned from; unlike `residual.count` it is not capped.
    var swipeCount = 0
}

struct SwipeBiasModel {
    let regime: TouchRegime
    let config: SwipeBiasConfiguration
    /// `GestureType.rawValue` of the sector → what was learned about it.
    private(set) var sectors: [String: SwipeSectorState]

    init(regime: TouchRegime, config: SwipeBiasConfiguration = .default, sectors: [String: SwipeSectorState] = [:]) {
        self.regime = regime
        self.config = config
        self.sectors = sectors
    }

    // MARK: - Learning (§14.1)

    /// Folds one accepted swipe's angular residual into the model.
    mutating func learn(sector: GestureType, residual: Double) {
        var state = sectors[sector.rawValue]
            ?? SwipeSectorState(residual: RunningOffset(spreadPrior: config.spreadPrior))
        state.residual.update(sample: residual, config: config)
        state.swipeCount += 1
        sectors[sector.rawValue] = state
    }

    /// Regime maturity (Σ per-sector counts) — drives the apply gate.
    var maturity: Int {
        sectors.values.reduce(0) { $0 + $1.residual.count }
    }

    // MARK: - Application (§14.2 / §14.3)

    /// Count-weighted mean residual across all sectors — the shrinkage prior.
    /// A user's global "rotation" shows up here first, so sparse sectors borrow
    /// strength from well-sampled ones.
    private var globalBias: Double {
        guard maturity > 0 else { return 0 }
        return sectors.values.reduce(0) { $0 + $1.residual.mean * Double($1.residual.count) } / Double(maturity)
    }

    /// The clamped angular bias to subtract for `sector`: the per-sector mean
    /// shrunk toward the regime-global bias by κ pseudo-counts.
    func bias(for sector: GestureType) -> Double {
        let prior = globalBias
        guard let residual = sectors[sector.rawValue]?.residual else {
            return clamp(prior, -config.clampRadians, config.clampRadians)
        }
        let count = Double(residual.count)
        let shrunk = prior + (residual.mean - prior) * count / (count + config.kappa)
        return clamp(shrunk, -config.clampRadians, config.clampRadians)
    }

    /// Rotates a measured swipe angle by the learned bias and returns the
    /// corrected sector. The bias of the *measured* sector is used; since the
    /// correction is clamped well below the 22.5° half-sector width, a single
    /// lookup step is exact enough (§14.3).
    func correctedGesture(measuredAngle: CGFloat) -> GestureType {
        let measured = KeyGestureRecognizer.angleToGestureType(measuredAngle)
        let angle = measuredAngle - CGFloat(bias(for: measured))
        // Rotating across ±π leaves the range the lookup expects.
        return KeyGestureRecognizer.angleToGestureType(remainder(angle, 2 * .pi))
    }
}
