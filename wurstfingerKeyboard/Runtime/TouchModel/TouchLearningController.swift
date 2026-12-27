//
//  TouchLearningController.swift
//  Wurstfinger
//
//  Orchestrates touch learning (spec §4.1, §5, §14): records taps with their
//  touchdown and directional swipes with their deviation from the sector's
//  center, applies the acceptance filter (veto on user delete) and the
//  plausibility gates, and folds the samples into the per-regime models (offset
//  per key, bias per sector), persisting periodically. Each track is inert
//  unless its feature is enabled. Regime and enabled-states are injected so the
//  controller is testable without a view model.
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

/// A directional swipe awaiting acceptance (§14.1).
struct PendingSwipe: Equatable {
    /// The sector the swipe was typed as: the intent, unless it is deleted.
    let sector: GestureType
    /// Deviation of the *measured* angle from the sector's center, so that the
    /// learned mean stays the user's bias while a correction is applied.
    let residual: Double
    let regime: TouchRegime
}

final class TouchLearningController {
    /// Taps and swipes share one acceptance window: a delete vetoes the most
    /// recent input, whatever it was.
    private enum PendingSample {
        case tap(PendingTap)
        case swipe(PendingSwipe)
    }

    private let store: TouchOffsetStore
    private let swipeStore: SwipeBiasStore
    private let config: TouchOffsetConfiguration
    private let swipeConfiguration: SwipeBiasConfiguration
    private let tracker: AcceptanceTracker<PendingSample>
    private let saveEvery: Int

    /// In-memory model state (persisted debounced). `private(set)` for tests.
    private(set) var snapshot: TouchOffsetSnapshot
    private(set) var swipeSnapshot: SwipeBiasSnapshot

    /// Whether taps are learned from (§6.1).
    private let isEnabled: () -> Bool
    /// Whether swipes are learned from (§14.4).
    private let isSwipeBiasEnabled: () -> Bool
    /// The active regime at the moment of a tap.
    private let currentRegime: () -> TouchRegime
    /// Called after a tap has changed the touch-offset model.
    private let onLearn: () -> Void

    /// Samples learned since the last save.
    private var unsavedTapCount = 0
    private var unsavedSwipeCount = 0

    init(
        store: TouchOffsetStore,
        swipeStore: SwipeBiasStore,
        config: TouchOffsetConfiguration = .default,
        swipeConfiguration: SwipeBiasConfiguration = .default,
        saveEvery: Int = 8,
        isEnabled: @escaping () -> Bool,
        isSwipeBiasEnabled: @escaping () -> Bool,
        currentRegime: @escaping () -> TouchRegime,
        onLearn: @escaping () -> Void = {}
    ) {
        self.store = store
        self.swipeStore = swipeStore
        self.config = config
        self.swipeConfiguration = swipeConfiguration
        tracker = AcceptanceTracker(window: config.acceptanceWindow)
        self.saveEvery = saveEvery
        snapshot = store.load()
        swipeSnapshot = swipeStore.load()
        self.isEnabled = isEnabled
        self.isSwipeBiasEnabled = isSwipeBiasEnabled
        self.currentRegime = currentRegime
        self.onLearn = onLearn
    }

    // MARK: - Input events

    /// Records an accepted-so-far tap (a non-slide tap with a touchdown).
    /// `keyPosition` is `nil` if the key is not placed; then nothing is learned.
    func recordTap(keyId: String, touchdown: KeyTouchdown, keyPosition: CGPoint?, characterCount: Int) {
        guard isEnabled(), let keyPosition, isPlausible(touchdown) else {
            recordOtherInput(characterCount: characterCount)
            return
        }
        let tap = PendingTap(
            keyId: keyId, touchdown: touchdown.position, keyPosition: keyPosition, regime: currentRegime()
        )
        tracker.record(.tap(tap), characterCount: characterCount).forEach(learn)
    }

    /// Records an accepted-so-far directional swipe (§14.1), typed as `sector`
    /// and measured at `angle`.
    func recordSwipe(sector: GestureType, measuredAngle angle: CGFloat, characterCount: Int) {
        guard isSwipeBiasEnabled(), let residual = sector.sectorResidual(ofAngle: angle) else {
            recordOtherInput(characterCount: characterCount)
            return
        }
        let swipe = PendingSwipe(sector: sector, residual: residual, regime: currentRegime())
        tracker.record(.swipe(swipe), characterCount: characterCount).forEach(learn)
    }

    /// Records input that typed something but is nothing to learn from.
    func recordOtherInput(characterCount: Int) {
        guard isEnabled() || isSwipeBiasEnabled() else { return }
        tracker.record(nil, characterCount: characterCount).forEach(learn)
    }

    /// A user delete (`.deleteBackward` in the pipeline) — vetoes recent input.
    func recordUserDelete() {
        guard isEnabled() || isSwipeBiasEnabled() else { return }
        _ = tracker.recordUserDelete()
    }

    /// The cursor left the pending input's text: whether it was right is
    /// unknown, so it is not learned.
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

    func swipeModel(for regime: TouchRegime) -> SwipeBiasModel {
        SwipeBiasModel(regime: regime, config: swipeConfiguration, snapshot: swipeSnapshot)
    }

    // MARK: - Persistence

    /// Saves what was learned since the last save, unless the host app has
    /// reset the data in the meantime: then the reset wins.
    func persist() {
        if unsavedTapCount > 0, !store.save(snapshot) {
            snapshot = store.load()
            tracker.discard()
        }
        if unsavedSwipeCount > 0, !swipeStore.save(swipeSnapshot) {
            swipeSnapshot = swipeStore.load()
            tracker.discard()
        }
        unsavedTapCount = 0
        unsavedSwipeCount = 0
    }

    /// Picks up a reset made in the host app.
    func reload() {
        persist()
        snapshot = store.load()
        swipeSnapshot = swipeStore.load()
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

    private func learn(_ sample: PendingSample) {
        switch sample {
        case let .tap(tap):
            learn(tap)
            unsavedTapCount += 1
        case let .swipe(swipe):
            learn(swipe)
            unsavedSwipeCount += 1
        }
        if unsavedTapCount + unsavedSwipeCount >= saveEvery { persist() }
        if case .tap = sample { onLearn() }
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
    }

    private func learn(_ swipe: PendingSwipe) {
        var model = swipeModel(for: swipe.regime)
        model.learn(sector: swipe.sector, residual: swipe.residual)
        swipeSnapshot.regimes[swipe.regime.key] = model.sectors
    }
}
