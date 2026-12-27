//
//  TouchOffsetStore.swift
//  Wurstfinger
//
//  Persisted form of the touch-offset model (spec §7): {m_k, n_k, s_k} per key
//  and regime. The reach surface is *derived*, so it is not persisted.
//

import Foundation

/// The full persisted payload: per regime, a map of key id → offset state.
struct TouchOffsetSnapshot: TouchDataSnapshot {
    static let storageKey = "touchModel.snapshot"
    static let currentSchemaVersion = 2

    var schemaVersion: Int
    var resetCount: Int
    /// `regime.key` → (`keyId` → state).
    var regimes: [String: [String: KeyOffsetState]] = [:]

    static func empty(resetCount: Int) -> Self {
        Self(schemaVersion: currentSchemaVersion, resetCount: resetCount)
    }

    mutating func removeRegimes(_ regimeKeys: Set<String>) {
        regimes = regimes.filter { !regimeKeys.contains($0.key) }
    }
}

typealias TouchOffsetStore = TouchDataStore<TouchOffsetSnapshot>

extension TouchOffsetModel {
    /// Builds a model for `regime` from a persisted snapshot.
    init(regime: TouchRegime, config: TouchOffsetConfiguration = .default, snapshot: TouchOffsetSnapshot) {
        self.init(regime: regime, config: config, keys: snapshot.regimes[regime.key] ?? [:])
    }
}
