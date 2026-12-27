//
//  SwipeBiasStore.swift
//  Wurstfinger
//
//  Persisted form of the swipe-bias model (spec §14, mirrors §7): {m_s, n_s,
//  s_s} per sector and regime, never raw angles. Separate from the touch
//  offsets, so the two models version independently.
//

import Foundation

/// The full persisted payload: per regime, a map of sector → state.
struct SwipeBiasSnapshot: TouchDataSnapshot {
    static let storageKey = "swipeBias.snapshot"
    static let currentSchemaVersion = 2

    var schemaVersion: Int
    var resetCount: Int
    /// `regime.key` → (`GestureType.rawValue` → state).
    var regimes: [String: [String: SwipeSectorState]] = [:]

    static func empty(resetCount: Int) -> Self {
        Self(schemaVersion: currentSchemaVersion, resetCount: resetCount)
    }

    mutating func removeRegimes(_ regimeKeys: Set<String>) {
        regimes = regimes.filter { !regimeKeys.contains($0.key) }
    }
}

typealias SwipeBiasStore = TouchDataStore<SwipeBiasSnapshot>

extension SwipeBiasModel {
    /// Builds a model for `regime` from a persisted snapshot.
    init(regime: TouchRegime, config: SwipeBiasConfiguration = .default, snapshot: SwipeBiasSnapshot) {
        self.init(regime: regime, config: config, sectors: snapshot.regimes[regime.key] ?? [:])
    }
}
