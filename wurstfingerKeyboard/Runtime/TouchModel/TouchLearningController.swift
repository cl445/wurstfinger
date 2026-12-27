//
//  TouchLearningController.swift
//  Wurstfinger
//
//  Orchestrates touch-offset learning (spec §4.1, §5): records taps with their
//  touchdown, applies the acceptance filter (veto on user delete) and the
//  plausibility gates, computes the sample `e = touchdown − center` and folds
//  it into the per-regime model, persisting periodically. Inert unless the
//  feature is enabled. Regime and enabled-state are injected so the controller
//  is testable without a view model.
//

import CoreGraphics
import Foundation

/// A tap awaiting acceptance.
struct PendingTap: Equatable {
    let keyId: String
    /// Normalized to the key's nominal grid cell, 0.5 = center.
    let touchdown: CGPoint
    /// Center of the key in the keyboard, `[0,1]²` (surface-fit input). Taken
    /// at the tap: by the time it is accepted, another mode may be active.
    let keyPosition: CGPoint
    let regime: TouchRegime
}

final class TouchLearningController {
    private let store: TouchOffsetStore
    private let config: TouchOffsetConfiguration
    private let tracker: AcceptanceTracker<PendingTap>
    private let saveEvery: Int

    /// In-memory model state (persisted debounced). `private(set)` for tests.
    private(set) var snapshot: TouchOffsetSnapshot

    /// Master toggle (§6.1) — learning is inert when this returns `false`.
    private let isEnabled: () -> Bool
    /// The active regime at the moment of a tap.
    private let currentRegime: () -> TouchRegime
    /// Called after a tap has changed the model.
    private let onLearn: () -> Void

    private var dirtyCount = 0

    init(
        store: TouchOffsetStore,
        config: TouchOffsetConfiguration = .default,
        saveEvery: Int = 8,
        isEnabled: @escaping () -> Bool,
        currentRegime: @escaping () -> TouchRegime,
        onLearn: @escaping () -> Void = {}
    ) {
        self.store = store
        self.config = config
        tracker = AcceptanceTracker(window: config.acceptanceWindow)
        self.saveEvery = saveEvery
        snapshot = store.load()
        self.isEnabled = isEnabled
        self.currentRegime = currentRegime
        self.onLearn = onLearn
    }

    // MARK: - Input events

    /// Records an accepted-so-far tap (a non-slide tap with a touchdown).
    /// `keyPosition` is `nil` if the key is not placed; then nothing is learned.
    func recordTap(keyId: String, touchdown: KeyTouchdown, keyPosition: CGPoint?, characterCount: Int) {
        guard isEnabled() else { return }
        guard let keyPosition, isPlausible(touchdown) else {
            recordOtherInput(characterCount: characterCount)
            return
        }
        let tap = PendingTap(
            keyId: keyId, touchdown: touchdown.position, keyPosition: keyPosition, regime: currentRegime()
        )
        tracker.record(tap, characterCount: characterCount).forEach(learn)
    }

    /// Records input that typed something but is no tap to learn from.
    func recordOtherInput(characterCount: Int) {
        guard isEnabled() else { return }
        tracker.record(nil, characterCount: characterCount).forEach(learn)
    }

    /// A user delete (`.deleteBackward` in the pipeline) — vetoes recent taps.
    func recordUserDelete() {
        guard isEnabled() else { return }
        _ = tracker.recordUserDelete()
    }

    /// The cursor left the pending taps' text: whether they were right is
    /// unknown, so they are not learned.
    func discardPending() {
        tracker.discard()
    }

    /// The user is done with the text: accepts what they left standing.
    func acceptPending() {
        tracker.flush().forEach(learn)
    }

    // MARK: - Model access

    func model(for regime: TouchRegime) -> TouchOffsetModel {
        TouchOffsetModel(regime: regime, config: config, snapshot: snapshot)
    }

    // MARK: - Persistence

    /// Saves what was learned since the last save, unless the host app has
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

    // MARK: - Learning

    /// Plausibility gates (§4.1, §4.3), measured against the *nominal* cell:
    /// only taps comfortably inside the key, which doubles as anti-drift, and
    /// no long contacts, which are water or a resting finger.
    private func isPlausible(_ touchdown: KeyTouchdown) -> Bool {
        let interior = config.interiorMargin ... 1 - config.interiorMargin
        return interior.contains(touchdown.position.x)
            && interior.contains(touchdown.position.y)
            && (touchdown.duration ?? 0) <= config.maxTapDuration
    }

    private func learn(_ tap: PendingTap) {
        var model = model(for: tap.regime)
        model.learn(
            keyId: tap.keyId,
            posU: tap.keyPosition.x,
            posV: tap.keyPosition.y,
            sampleX: tap.touchdown.x - 0.5,
            sampleY: tap.touchdown.y - 0.5
        )
        snapshot.regimes[tap.regime.key] = model.keys

        dirtyCount += 1
        if dirtyCount >= saveEvery { persist() }
        onLearn()
    }
}
