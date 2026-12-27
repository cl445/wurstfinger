//
//  RunningOffset.swift
//  Wurstfinger
//
//  Per-(regime, key, axis) bounded-influence running-mean estimator of the
//  systematic touch offset (spec §4.2 Step 1). Unbiased running mean (no
//  constant-decay shrinkage bias), with a Huber clip for outlier/water
//  robustness and a capped count for plasticity.
//

import Foundation

/// One axis (x or y) of a key's offset estimate, in key-pitch fractions.
struct RunningOffset: Codable, Equatable {
    /// Bounded-influence running mean of the offset (`m_k`).
    private(set) var mean: Double
    /// Effective sample count, capped at `nMax` (`n_k`).
    private(set) var count: Int
    /// Robust online spread, EW-MAD (`s_k`).
    private(set) var spread: Double
    /// Length of the current run of rejected samples, negative for samples
    /// below the mean.
    private(set) var rejectionRun = 0

    init(spreadPrior: Double) {
        mean = 0
        count = 0
        spread = spreadPrior
    }

    /// Folds one accepted, plausibility-gated sample into the estimate.
    ///
    /// - Returns: `true` if the sample was used, `false` if rejected by the
    ///   variance outlier gate (only active after `warmup`).
    @discardableResult
    mutating func update(sample: Double, config: TouchOffsetConfiguration) -> Bool {
        // Variance outlier gate — only after enough samples for a stable spread.
        // The floor keeps a run of near-identical taps from closing the gate.
        let deviation = sample - mean
        if count >= config.warmup, abs(deviation) > config.kGate * max(spread, config.spreadFloor) {
            let direction = deviation > 0 ? 1 : -1
            rejectionRun = rejectionRun.signum() == direction ? rejectionRun + direction : direction
            guard abs(rejectionRun) >= config.restartAfterRejections else { return false }
            // Outliers scatter. A run on one side means the user's offset has
            // changed, and nothing else would ever move the mean there.
            self = RunningOffset(spreadPrior: config.spreadPrior)
        }
        rejectionRun = 0
        // Huber clip: a single sample moves `mean` by at most c·spread/count.
        let bound = config.huberC * spread
        let delta = clamp(sample - mean, -bound, bound)
        count = min(count + 1, config.nMax)
        mean += delta / Double(count)
        // Robust spread (EW-MAD) on the post-update deviation.
        spread += config.betaMad * (abs(sample - mean) - spread)
        return true
    }
}
