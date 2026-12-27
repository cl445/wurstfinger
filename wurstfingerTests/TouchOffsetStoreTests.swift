//
//  TouchOffsetStoreTests.swift
//  WurstfingerTests
//
//  Tests for touch-data persistence (spec §7): round-trip, schema invalidation,
//  resets across processes, and the fallback without Full Access.
//

import Foundation
import Testing
@testable import WurstfingerApp

struct TouchOffsetStoreTests {
    private let regime = TouchRegime(orientation: .portrait, posture: .twoThumb)
    private let otherRegime = TouchRegime(orientation: .landscape, posture: .oneThumbLeft)

    private func fill(_ snapshot: TouchOffsetSnapshot, regimes: [TouchRegime]? = nil) -> TouchOffsetSnapshot {
        var model = TouchOffsetModel(regime: regime)
        for _ in 0 ..< 50 {
            model.learn(keyId: "A", posU: 0.3, posV: 0.5, sampleX: 0.1, sampleY: -0.05)
        }
        var filled = snapshot
        for regime in regimes ?? [regime] {
            filled.regimes[regime.key] = model.keys
        }
        return filled
    }

    @Test func savedSnapshotLoadsUnchanged() {
        let store = TouchOffsetStore(defaults: InMemoryUserDefaults())
        let snapshot = fill(store.load())
        #expect(store.save(snapshot))
        #expect(store.load() == snapshot)
    }

    @Test func absentDataLoadsEmpty() {
        #expect(TouchOffsetStore(defaults: InMemoryUserDefaults()).load() == .empty())
    }

    @Test func schemaMismatchInvalidates() throws {
        let defaults = InMemoryUserDefaults()
        var snapshot = fill(.empty())
        snapshot.schemaVersion += 99
        try defaults.set(JSONEncoder().encode(snapshot), forKey: TouchOffsetSnapshot.storageKey)
        #expect(TouchOffsetStore(defaults: defaults).load() == .empty())
    }

    @Test func resettingRegimesKeepsTheOthers() {
        let store = TouchOffsetStore(defaults: InMemoryUserDefaults())
        store.save(fill(store.load(), regimes: [regime, otherRegime]))
        store.reset(regimeKeys: TouchRegime.keys(for: regime.posture))
        #expect(Array(store.load().regimes.keys) == [otherRegime.key])
    }

    /// The keyboard process may hold a copy from before the reset.
    @Test(arguments: [true, false])
    func aSnapshotFromBeforeAResetCannotBeSaved(resetsEverything: Bool) {
        let defaults = InMemoryUserDefaults()
        let keyboard = TouchOffsetStore(defaults: defaults)
        let host = TouchOffsetStore(defaults: defaults)
        let stale = fill(keyboard.load())
        keyboard.save(stale)

        if resetsEverything { host.resetAll() } else { host.reset(regimeKeys: [regime.key]) }

        #expect(!keyboard.save(stale))
        #expect(keyboard.load().regimes.isEmpty)
        #expect(keyboard.save(fill(keyboard.load())))
    }

    @Test func withoutFullAccessDataIsKeptInTheFallback() {
        let shared = InMemoryUserDefaults(), fallback = InMemoryUserDefaults()
        var hasFullAccess = false
        let store = TouchOffsetStore(location: TouchDataLocation(
            shared: shared, fallback: fallback, isSharedWritable: { hasFullAccess }
        ))
        let snapshot = fill(store.load())
        store.save(snapshot)
        #expect(shared.data(forKey: TouchOffsetSnapshot.storageKey) == nil)
        #expect(store.load() == snapshot)

        // Once the app group is writable, the next save moves the data there.
        hasFullAccess = true
        store.save(store.load())
        #expect(fallback.data(forKey: TouchOffsetSnapshot.storageKey) == nil)
        #expect(TouchOffsetStore(defaults: shared).load() == snapshot)
    }

    @Test func aResetInTheHostAppReachesTheFallback() {
        let shared = InMemoryUserDefaults()
        let store = TouchOffsetStore(location: TouchDataLocation(
            shared: shared, fallback: InMemoryUserDefaults(), isSharedWritable: { false }
        ))
        store.save(fill(store.load()))
        TouchOffsetStore(defaults: shared).resetAll()
        #expect(store.load().regimes.isEmpty)
    }
}
