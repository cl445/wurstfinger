//
//  SlideGestureHandler.swift
//  Wurstfinger
//
//  Gesture handler for keys with slide behavior (space, delete).
//  Reports continuous drag deltas during the gesture, and classifies
//  taps/swipes at the end.
//

import SwiftUI

/// Phase of a slide gesture lifecycle.
enum SlidePhase: Equatable {
    /// First drag movement detected beyond activation threshold.
    case began
    /// Continuous drag update with horizontal delta since last report.
    case changed(deltaX: CGFloat)
    /// Drag ended while sliding.
    case ended
    /// The touch was a press → tap. It may have latched a slide first and
    /// reported `.began`, but never moved far enough to act.
    case tap
    /// Vertical up-swipe ended while the horizontal slide never activated.
    /// `isReturn` is true when the finger came back toward its origin
    /// (MessagEase: up toggles extra-symbol labels, return-up toggles
    /// letter + standard-symbol labels).
    case swipeUp(isReturn: Bool)
    /// The finger rests on the key without sliding, and the key repeats while
    /// held. Reported once per repeat, until the finger lifts or slides.
    case holdRepeated
    /// Touch sequence was cancelled by the system (incoming call, edge
    /// swipe, keyboard dismissal mid-drag), or a slide out of a hold repeat
    /// lifted before its first step and has nothing left to do. Consumers must discard drag
    /// state without committing any input.
    case cancelled
}

/// Thresholds a slide key classifies against.
///
/// Bundled per key rather than passed as loose arguments: the delete key has
/// no up-swipe binding (`KeyboardViewModel.handleDeleteSlide` ignores
/// `.swipeUp`), so handing it the space bar's up-swipe threshold makes a
/// diagonal delete drag latch no slide and end as an up-swipe nobody
/// consumes — deleting nothing at all.
struct SlideGestureConfiguration: Equatable {
    /// Largest excursion on either axis that still reads as a press. On the
    /// space bar this lies beyond `activationThreshold`: the slide latches
    /// early to feel direct, but a latched slide that never came far enough to
    /// move the cursor was a press with a drifting thumb. Ending it as a slide
    /// would drop the space.
    let tapTolerance: CGFloat

    /// Travel beyond the latch that produces the slide's first step. A slide
    /// that got there has acted and can no longer end as a tap.
    let stepDistance: CGFloat

    /// Horizontal travel beyond which the continuous slide latches. The
    /// threshold itself still belongs to the tap.
    let activationThreshold: CGFloat

    /// Upward travel that classifies a vertical swipe, or nil for keys
    /// without an up-swipe binding — those never let the vertical axis block
    /// the latch and never report `.swipeUp`. An up-and-return flick on such
    /// a key ends near its origin and therefore classifies as a tap — on
    /// delete that deletes one character. Deliberate: the alternative, a
    /// gesture that produces nothing at all, reads as a dropped input.
    let swipeUpThreshold: CGFloat?

    /// Whether resting on the key reports `.holdRepeated` over and over. Such
    /// a key has no long press: both are the same physical gesture.
    var repeatsWhileHeld = false

    static let moveCursor = SlideGestureConfiguration(
        tapTolerance: KeyboardConstants.SpaceGestures.dragActivationThreshold
            + KeyboardConstants.SpaceGestures.dragStep,
        stepDistance: KeyboardConstants.SpaceGestures.dragStep,
        activationThreshold: KeyboardConstants.SpaceGestures.dragActivationThreshold,
        swipeUpThreshold: KeyboardConstants.SpaceGestures.swipeUpActivationThreshold
    )

    static let delete = SlideGestureConfiguration(
        tapTolerance: KeyboardConstants.DeleteGestures.slideActivationThreshold,
        stepDistance: KeyboardConstants.DeleteGestures.dragStep,
        activationThreshold: KeyboardConstants.DeleteGestures.slideActivationThreshold,
        swipeUpThreshold: nil,
        repeatsWhileHeld: true
    )

    /// A key without slide behavior: nothing can latch.
    static let inactive = SlideGestureConfiguration(
        tapTolerance: .infinity,
        stepDistance: .infinity,
        activationThreshold: .infinity,
        swipeUpThreshold: nil
    )

    static func `for`(_ slideType: SlideType) -> SlideGestureConfiguration {
        switch slideType {
        case .moveCursor: .moveCursor
        case .delete: .delete
        case .none: .inactive
        }
    }
}

/// State machine backing `SlideGestureHandler`.
///
/// Extracted as a pure value type so tap/slide classification and
/// cancellation recovery can be unit-tested without rendering SwiftUI views.
struct SlideGestureState {
    private(set) var dragStarted = false
    private(set) var isSliding = false
    private(set) var lastTranslationX: CGFloat = 0
    /// Most-negative vertical translation seen this gesture (SwiftUI's y axis
    /// points down, so upward travel is negative). Peak of the up-swipe.
    private(set) var upwardPeakY: CGFloat = 0
    /// Largest distance from the touch-down origin seen so far. Mirrors
    /// `KeyGestureSequence.maxDisplacement`; used to cancel a pending long
    /// press once the finger has clearly left its resting position.
    private(set) var maxDisplacement: CGFloat = 0
    /// Farthest excursion from the origin on either axis, compared against
    /// `SlideGestureConfiguration.tapTolerance`.
    private var farthestExcursion: CGFloat = 0
    /// Travel reported through `.changed` so far, summed exactly like the
    /// consumer sums it so that both agree on when the first step is due.
    private var slideTravel: CGFloat = 0
    private var hasSlideStepped = false
    /// Whether this touch already acted through a hold repeat.
    private(set) var hasHoldRepeated = false

    /// Events produced by a single drag update.
    struct Update: Equatable {
        var isTouchDown = false
        var phases: [SlidePhase] = []
    }

    /// Processes one `onChanged` sample.
    mutating func handleChanged(
        translation: CGSize,
        configuration: SlideGestureConfiguration
    ) -> Update {
        var update = Update()
        if !dragStarted {
            dragStarted = true
            update.isTouchDown = true
        }

        let currentX = translation.width
        upwardPeakY = min(upwardPeakY, translation.height)
        maxDisplacement = max(maxDisplacement, hypot(translation.width, translation.height))
        trackExcursion(translation)

        // Activate only while the horizontal axis dominates: crossing the
        // (small) horizontal threshold during a mostly-vertical movement must
        // not latch the slide, or an upward label-toggle swipe with a few
        // points of sideways drift turns into a cursor slide and the vertical
        // classification in `handleEnded` becomes unreachable. Once latched,
        // the slide stays tolerant of vertical drift as before.
        //
        // Instantaneous dominance alone is not enough: on the return leg of a
        // return-up swipe the vertical translation shrinks through ~0 while
        // sideways drift stays, so a lift-off sample like (10, -6) would
        // latch the slide even though the peak committed the up-swipe long
        // ago. Once the upward peak crossed the up-swipe threshold, the
        // gesture belongs to `handleEnded`'s vertical classification and must
        // never latch — *unless* the finger then makes a clearly dominant
        // horizontal move.
        //
        // Re-arm (finding #11): the committed up-peak latch never decayed, so
        // an incidental up-flick followed by a genuine sideways drag stayed
        // stuck as an up-swipe and the cursor never moved. Re-allow latching
        // only when the current horizontal travel is both large in absolute
        // terms (≥ the 30 pt up-swipe threshold) and strongly horizontal
        // (> 2× the vertical). Return-leg drift (~10 pt sideways) stays well
        // below the 30 pt floor, so this does not re-introduce the return-up
        // mis-latch the peak guard was added to fix. A key without an up-swipe
        // binding has no threshold at all, so neither guard applies to it.
        let upSwipeCommitted = configuration.swipeUpThreshold.map { -upwardPeakY >= $0 } ?? false
        let dominantHorizontalSlide = configuration.swipeUpThreshold.map {
            abs(currentX) >= $0 && abs(currentX) > abs(translation.height) * 2
        } ?? false
        if !isSliding,
           abs(currentX) > configuration.activationThreshold,
           abs(currentX) > abs(translation.height),
           !upSwipeCommitted || dominantHorizontalSlide {
            isSliding = true
            // Anchor at the threshold crossing (not the full translation) so
            // the travel beyond the threshold is reported on the same tick
            // instead of being dropped — otherwise the first `threshold`
            // points are a dead zone.
            lastTranslationX = currentX < 0
                ? -configuration.activationThreshold
                : configuration.activationThreshold
            update.phases.append(.began)
        }

        if isSliding {
            let deltaX = currentX - lastTranslationX
            if deltaX != 0 {
                lastTranslationX = currentX
                slideTravel += deltaX
                if abs(slideTravel) >= configuration.stepDistance { hasSlideStepped = true }
                update.phases.append(.changed(deltaX: deltaX))
            }
        }

        return update
    }

    /// Processes a due hold repeat. Returns whether the key may repeat: the
    /// finger must be down and must not slide. Only the first repeat checks
    /// the movement tolerance, exactly like a long press; once the key
    /// repeats, the finger may drift until it slides.
    mutating func handleHoldRepeated() -> Bool {
        guard dragStarted, !isSliding,
              hasHoldRepeated || maxDisplacement <= KeyboardConstants.LongPress.movementTolerance
        else { return false }
        hasHoldRepeated = true
        return true
    }

    /// Processes `onEnded`. Returns the phase to report, or nil when the
    /// gesture qualifies as neither a slide, an up-swipe, nor a tap.
    mutating func handleEnded(
        translation: CGSize,
        configuration: SlideGestureConfiguration
    ) -> SlidePhase? {
        defer { reset() }
        trackExcursion(translation)
        // A slide without a step normally still acts once on lift-off. After a
        // hold repeat the touch has acted, so there is nothing left to commit.
        if isSliding, hasHoldRepeated, !hasSlideStepped { return .cancelled }
        let isPress = !hasSlideStepped && farthestExcursion <= configuration.tapTolerance
        if isSliding { return isPress ? .tap : .ended }
        // Vertical classification runs only when the horizontal slide never
        // activated, so cursor drags with vertical drift are unaffected. It
        // must precede the tap check: a return-up swipe ends near its origin
        // and would otherwise be classified as a tap.
        if let swipeUpThreshold = configuration.swipeUpThreshold, -upwardPeakY >= swipeUpThreshold {
            // The finger "returned" when it came back at least
            // (1 - returnSwipeThreshold) of the way from the peak toward the
            // origin. Compared signed (peak is negative, y grows downward) so
            // overshooting past the origin still counts as a return — fast
            // return swipes routinely end below their starting point, and an
            // absolute-distance ratio would misread them as plain up-swipes.
            // Downward peaks are never tracked, so down-swipes still fall
            // through and stay ignored.
            let returnBoundary = upwardPeakY * KeyboardConstants.SpaceGestures.returnSwipeThreshold
            return .swipeUp(isReturn: translation.height >= returnBoundary)
        }
        // A tap must stay near its origin on *both* axes. Gating on
        // horizontal travel alone would classify a vertical flick (e.g.
        // 80 pt up on the space bar) as a tap and commit its center action.
        let displacement = hypot(translation.width, translation.height)
        return isPress || displacement < configuration.activationThreshold ? .tap : nil
    }

    private mutating func trackExcursion(_ translation: CGSize) {
        farthestExcursion = max(farthestExcursion, abs(translation.width), abs(translation.height))
    }

    /// Processes a system cancellation of the touch sequence (`onEnded` is
    /// never called for cancelled gestures). Resets all state so the next
    /// touch starts a fresh sequence instead of computing deltas against a
    /// stale anchor; returns `.cancelled` when a drag was in flight.
    mutating func handleCancelled() -> SlidePhase? {
        defer { reset() }
        return dragStarted ? .cancelled : nil
    }

    private mutating func reset() {
        dragStarted = false
        isSliding = false
        lastTranslationX = 0
        upwardPeakY = 0
        maxDisplacement = 0
        farthestExcursion = 0
        slideTravel = 0
        hasSlideStepped = false
        hasHoldRepeated = false
    }
}

/// Gesture handler for keys with `slideType != .none`.
///
/// Unlike `KeyGestureRecognizer` (which classifies the full gesture at the
/// end), this modifier reports continuous drag deltas for cursor movement
/// and progressive deletion. If the drag never exceeds the activation
/// threshold, the gesture is classified as a tap.
struct SlideGestureHandler: ViewModifier {
    let slideType: SlideType
    let onSlide: (SlidePhase) -> Void
    let onTouchDown: () -> Void
    /// Same contract as `KeyGestureRecognizer.onLongPress`: fires after the
    /// finger has rested for `KeyboardConstants.LongPress.duration` without
    /// sliding or moving beyond the tolerance; returns whether it was
    /// handled. A handled long press consumes the touch (no tap, no slide
    /// on release). `nil` disables detection. Never called for a key that
    /// repeats while held.
    var onLongPress: (() -> Bool)?

    /// Collects the touch path for the gesture trail overlay. Nil disables the
    /// feed entirely (previews and tests); when set, the recorder itself
    /// decides whether the user has the trail turned on.
    var trail: GestureTrailRecorder?

    @Binding var isActive: Bool

    @State private var state = SlideGestureState()
    @State private var longPress: LongPressScheduler
    /// Identifies this key's touch sequence to the shared trail recorder.
    @StateObject private var trailToken = GestureTrailToken()

    /// True while a touch sequence is in flight. Unlike `@State`, SwiftUI
    /// guarantees `@GestureState` is reset when the system cancels the
    /// touches (incoming call, edge swipe, keyboard dismissal), where
    /// `onEnded` is never called — the reset is our cancellation signal.
    @GestureState private var sequenceInFlight = false

    /// - Parameter longPress: The scheduler this handler arms. Same contract
    ///   and same reason for being injectable as
    ///   `KeyGestureRecognizer.init(…)`: it is the only handle a unit test has
    ///   on the `onDisappear` → `abandonSequence()` teardown, which mutation
    ///   testing found unpinned (review 2026-08-09, finding 15).
    init(
        slideType: SlideType,
        onSlide: @escaping (SlidePhase) -> Void,
        onTouchDown: @escaping () -> Void,
        onLongPress: (() -> Bool)? = nil,
        trail: GestureTrailRecorder? = nil,
        isActive: Binding<Bool>,
        longPress: LongPressScheduler = LongPressScheduler()
    ) {
        self.slideType = slideType
        self.onSlide = onSlide
        self.onTouchDown = onTouchDown
        self.onLongPress = onLongPress
        self.trail = trail
        _isActive = isActive
        _longPress = State(initialValue: longPress)
    }

    func body(content: Content) -> some View {
        content
            .gesture(
                // The coordinate space affects only `value.location`, which the
                // trail records. `value.translation` is a delta, so the slide
                // state machine reads the same values in any space.
                DragGesture(minimumDistance: 0, coordinateSpace: GestureTrailRecorder.coordinateSpace)
                    .updating($sequenceInFlight) { _, inFlight, _ in
                        inFlight = true
                    }
                    .onChanged { value in
                        // A fired long press owns the rest of this touch:
                        // don't feed the state machine, or the movement would
                        // start a cursor slide after the digit was typed. The
                        // trail already froze when the press fired.
                        // A hold repeat is the exception: it keeps feeding the
                        // state machine so that a slide can take over from it.
                        if longPress.consumedTouch, !configuration.repeatsWhileHeld {
                            isActive = true
                            return
                        }
                        let update = state.handleChanged(
                            translation: value.translation,
                            configuration: configuration
                        )
                        if update.isTouchDown {
                            trail?.begin(at: value.location, from: trailToken)
                            onTouchDown()
                            if configuration.repeatsWhileHeld {
                                scheduleHoldRepeat()
                            } else {
                                scheduleLongPress()
                            }
                        } else if longPress.consumedTouch {
                            // Resting first and sliding afterwards is still a
                            // slide: stop repeating and hand the touch over.
                            // Anything short of that is drift, which must not
                            // interrupt the repeat.
                            if state.isSliding {
                                longPress.abandon()
                                // The hold froze the trail; the slide draws its own.
                                trail?.begin(at: value.location, from: trailToken)
                            }
                        } else {
                            trail?.extend(to: value.location, from: trailToken)
                            if longPress.isScheduled,
                               state.isSliding
                               || state.maxDisplacement > KeyboardConstants.LongPress.movementTolerance {
                                longPress.cancel()
                            }
                        }
                        for phase in update.phases {
                            onSlide(phase)
                        }
                        isActive = true
                    }
                    .onEnded { value in
                        longPress.cancel()
                        if longPress.consumedTouch {
                            // Reset silently: no phase is reported, so the
                            // release produces neither a tap nor a slide end.
                            longPress.clearConsumed()
                            _ = state.handleCancelled()
                            isActive = false
                            return
                        }
                        if let phase = state.handleEnded(
                            translation: value.translation,
                            configuration: configuration
                        ) {
                            onSlide(phase)
                        }
                        trail?.finish(from: trailToken)
                        isActive = false
                    }
            )
            .onChange(of: sequenceInFlight) { _, inFlight in
                // A normal end already reset the state machine in `onEnded`;
                // if the sequence stops while a drag is still marked as in
                // flight, the system cancelled the touches.
                guard !inFlight else { return }
                if let phase = abandonSequence() { onSlide(phase) }
                isActive = false
            }
            // A key removed mid-gesture reaches neither `onEnded` nor the
            // cancel path, so it hands its touch back here — trail included,
            // and before the armed long press can fire into the next mode. No
            // phase is reported: the consumer's drag flags are re-initialized
            // by the next `.began`, exactly like the consumed-long-press branch.
            .onDisappear {
                _ = abandonSequence()
            }
    }

    /// Drops everything the in-flight touch owns: the armed long press, the
    /// drag state, and the trail. Returns the phase the consumer must hear
    /// about (`.cancelled` while a drag was in flight), or nil.
    private func abandonSequence() -> SlidePhase? {
        longPress.abandon()
        let phase = state.handleCancelled()
        trail?.cancel(from: trailToken)
        return phase
    }

    // MARK: - Long Press

    /// Arms the shared scheduler with this handler's fire guard. The guard
    /// reads live `@State` (`state`) at fire time through the property
    /// wrapper; `!state.isSliding` is the one condition `KeyGestureRecognizer`
    /// does not share, because only slide keys can latch a slide. A fired
    /// press has typed its character, so its trail freezes and fades like any
    /// other completed keystroke.
    ///
    /// What an armed timer may still do across a mode switch that keeps this
    /// key alive is bounded in `KeyGestureRecognizer.scheduleLongPress()` —
    /// the space bar's zero binding is one of the actions that bound
    /// reaches.
    private func scheduleLongPress() {
        guard onLongPress != nil else { return }
        longPress.schedule {
            let fired = state.dragStarted
                && !state.isSliding
                && state.maxDisplacement <= KeyboardConstants.LongPress.movementTolerance
                && onLongPress?() == true
            if fired { trail?.finish(from: trailToken) }
            return fired
        }
    }

    /// Arms the repeating deletion. The first repeat freezes the trail, like a
    /// fired long press.
    private func scheduleHoldRepeat() {
        longPress.scheduleRepeating(
            after: KeyboardConstants.DeleteGestures.holdRepeatDelay,
            every: KeyboardConstants.DeleteGestures.holdRepeatInterval
        ) {
            let isFirst = !state.hasHoldRepeated
            guard state.handleHoldRepeated() else { return false }
            if isFirst { trail?.finish(from: trailToken) }
            onSlide(.holdRepeated)
            return true
        }
    }

    private var configuration: SlideGestureConfiguration {
        .for(slideType)
    }
}
