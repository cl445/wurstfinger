//
//  LongPressScheduler.swift
//  Wurstfinger
//
//  Shared long-press timer + touch-consumption bookkeeping extracted from
//  KeyGestureRecognizer and SlideGestureHandler. Only the DispatchWorkItem
//  lifecycle and the consumed-touch flag are shared; each recognizer keeps
//  its own distinct fire-guard predicate (passed as the `fire` closure).
//

import Foundation

/// Owns the long-press `DispatchWorkItem` lifecycle and the consumed-touch
/// flag for a gesture recognizer.
///
/// A reference type so it can live in `@State` and mutate in place across
/// SwiftUI body re-evaluations. The recognizer supplies its fire guard as the
/// `fire` closure, evaluated at fire time so that it reads live `@State`.
final class LongPressScheduler {
    private var pending: DispatchWorkItem?

    /// True once a fired long press dispatched an action and thereby consumed
    /// the touch, so the release must not also produce a tap or slide end.
    private(set) var consumedTouch = false

    /// Whether a long-press timer is currently armed.
    var isScheduled: Bool {
        pending != nil
    }

    /// Arms the long-press timer, cancelling any previously armed one. `fire`
    /// is the recognizer's guard predicate, evaluated when the timer fires;
    /// returning `true` marks the touch consumed.
    func schedule(
        after delay: TimeInterval = KeyboardConstants.LongPress.duration,
        fire: @escaping () -> Bool
    ) {
        cancel()
        let item = DispatchWorkItem { [weak self] in self?.runFire(fire) }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Arms a timer that keeps firing: once after `delay`, then every
    /// `interval` until `fire` returns `false` or the timer is cancelled.
    /// The first successful fire consumes the touch, exactly like `schedule`.
    ///
    /// Each fire arms the next one only after it ran, so a `fire` that blocks
    /// the main thread stretches the interval instead of piling up a backlog
    /// that would keep firing after the finger lifted.
    func scheduleRepeating(
        after delay: TimeInterval,
        every interval: TimeInterval,
        fire: @escaping () -> Bool
    ) {
        cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let fired = fire()
            // `fire` may cancel the timer it runs from. That has to hold, so
            // a cancelled repeat neither consumes the touch nor goes on.
            guard pending != nil else { return }
            pending = nil
            guard fired else { return }
            consumedTouch = true
            scheduleRepeating(after: interval, every: interval, fire: fire)
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Cancels any armed timer without touching `consumedTouch`.
    func cancel() {
        pending?.cancel()
        pending = nil
    }

    /// Evaluates the fire guard synchronously and records touch consumption.
    /// Not private so it can be unit-tested without a real 0.7 s timer.
    func runFire(_ fire: () -> Bool) {
        pending = nil
        if fire() { consumedTouch = true }
    }

    /// Clears the consumed-touch flag before the next touch sequence.
    func clearConsumed() {
        consumedTouch = false
    }

    /// Drops both halves of a touch that ends without a release: the armed
    /// timer and the consumed-touch flag. Cancelling only the timer would
    /// leave the next touch on this key starting out already consumed.
    func abandon() {
        cancel()
        clearConsumed()
    }
}
