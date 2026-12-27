//
//  TouchDataStore.swift
//  Wurstfinger
//
//  Persistence shared by the learned touch offsets and the gesture telemetry
//  (spec §7). Only aggregates are stored, never raw trajectories.
//

import Foundation

/// Persisted aggregates, separated by learning regime.
protocol TouchDataSnapshot: Codable, Equatable {
    static var storageKey: String { get }
    /// Bumping it invalidates everything stored under an older version.
    static var currentSchemaVersion: Int { get }

    var schemaVersion: Int { get set }
    /// The number of resets that had happened when this data was loaded.
    var resetCount: Int { get set }

    static func empty(resetCount: Int) -> Self
    mutating func removeRegimes(_ regimeKeys: Set<String>)
}

extension TouchDataSnapshot {
    static func empty() -> Self {
        empty(resetCount: 0)
    }
}

/// Where touch data lives.
///
/// The app group is read-only for the extension without Full Access, so the
/// extension passes its own defaults as a fallback and keeps learning there.
/// The fallback is emptied by the next save that reaches the app group, so
/// whenever it holds data, that data is the newer one.
struct TouchDataLocation {
    let shared: UserDefaults
    var fallback: UserDefaults?
    var isSharedWritable: () -> Bool = { true }
}

/// Loads and saves one kind of snapshot.
///
/// The host app can reset the data while a keyboard process still holds a copy
/// in memory. Every reset therefore raises a counter in the app group, and a
/// snapshot from before the reset is neither loaded nor saved.
final class TouchDataStore<Snapshot: TouchDataSnapshot> {
    static var resetCountKey: String {
        "\(Snapshot.storageKey).resetCount"
    }

    private let location: TouchDataLocation

    init(location: TouchDataLocation) {
        self.location = location
    }

    convenience init(defaults: UserDefaults) {
        self.init(location: TouchDataLocation(shared: defaults))
    }

    /// The stored snapshot, or an empty one if there is none, it is corrupt,
    /// or a schema change or a reset has invalidated it.
    func load() -> Snapshot {
        let resetCount = resetCount
        for defaults in [location.fallback, location.shared].compactMap(\.self) {
            if let data = defaults.data(forKey: Snapshot.storageKey),
               let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
               snapshot.schemaVersion == Snapshot.currentSchemaVersion,
               snapshot.resetCount == resetCount {
                return snapshot
            }
        }
        return .empty(resetCount: resetCount)
    }

    /// Returns `false`, without writing, when the data was reset after
    /// `snapshot` had been loaded. The caller has to load again.
    @discardableResult
    func save(_ snapshot: Snapshot) -> Bool {
        guard snapshot.resetCount == resetCount else { return false }
        guard let data = try? JSONEncoder().encode(snapshot) else { return true }
        if let fallback = location.fallback, !location.isSharedWritable() {
            fallback.set(data, forKey: Snapshot.storageKey)
        } else {
            location.shared.set(data, forKey: Snapshot.storageKey)
            location.fallback?.removeObject(forKey: Snapshot.storageKey)
        }
        return true
    }

    /// Clears everything (§6.4).
    func resetAll() {
        location.shared.set(resetCount + 1, forKey: Self.resetCountKey)
        location.shared.removeObject(forKey: Snapshot.storageKey)
    }

    /// Clears some regimes and keeps the rest (§6.4).
    func reset(regimeKeys: Set<String>) {
        var snapshot = load()
        snapshot.removeRegimes(regimeKeys)
        snapshot.resetCount += 1
        location.shared.set(snapshot.resetCount, forKey: Self.resetCountKey)
        save(snapshot)
    }

    private var resetCount: Int {
        location.shared.integer(forKey: Self.resetCountKey)
    }
}
