//
//  KeyboardViewModel+TouchLearning.swift
//  Wurstfinger
//
//  Connects the learned corrections of taps and swipes
//  (docs/touch-offset-correction.md) to the keyboard: what is collected, in
//  which regime, and what is applied.
//

import CoreGraphics
import Foundation
import UIKit

extension KeyboardViewModel {
    // MARK: - Context

    /// Whether the learned touch-offset correction is enabled (§6.1).
    var isTouchOffsetEnabled: Bool {
        sharedDefaults.bool(forKey: SettingsKey.isTouchOffsetEnabled.rawValue)
    }

    /// Whether the learned swipe-sector bias correction is enabled (§14.4).
    var isSwipeBiasEnabled: Bool {
        sharedDefaults.bool(forKey: SettingsKey.isSwipeBiasEnabled.rawValue)
    }

    /// Whether touches on this keyboard say something about the user's typing.
    /// Those on a preview in the host app do not, and VoiceOver activates a key
    /// with a synthesized touch in its exact center.
    var isTouchDataCollected: Bool {
        (isTouchOffsetEnabled || isSwipeBiasEnabled) && shouldPersistSettings && !UIAccessibility.isVoiceOverRunning
    }

    /// The active learning regime (§3.1/§6.3). Posture is read fresh from
    /// `SharedDefaults` so a change in the host app takes effect on the next
    /// gesture without a keyboard restart.
    var currentTouchRegime: TouchRegime {
        // The width of the keyboard's view, not of its window or the screen:
        // it is what the controller tracks through a rotation.
        let screen = DeviceLayout.screenBounds
        let isLandscape = viewWidth > min(screen.width, screen.height)
        return TouchRegime(
            orientation: isLandscape ? .landscape : .portrait,
            posture: PostureClass(
                settingValue: sharedDefaults.string(forKey: SettingsKey.touchOffsetPosture.rawValue)
            ),
            isUtilityColumnLeading: utilityColumnLeading
        )
    }

    /// Normalized center (`[0,1]²`) of every key that takes part in learning
    /// and correction: all placed keys but the slide keys, whose touches aim
    /// at no center (§4.1).
    private var learnableKeyPositions: [String: CGPoint] {
        guard let mode = activeModeFromDefinition, let arrangement = currentArrangement else { return [:] }
        let columns = CGFloat(max(arrangement.columns, 1))
        let rows = CGFloat(max(GridLayoutSolver.rowCount(arrangement), 1))
        return GridLayoutSolver.solve(arrangement).reduce(into: [:]) { positions, cell in
            guard mode.key(for: cell.keyId)?.slideType == SlideType.none else { return }
            positions[cell.keyId] = CGPoint(
                x: (CGFloat(cell.column) + CGFloat(cell.columnSpan) / 2) / columns,
                y: (CGFloat(cell.row) + CGFloat(cell.rowSpan) / 2) / rows
            )
        }
    }

    // MARK: - Correction

    /// The per-key offsets to apply right now (§4.4, §5.4). Empty when the
    /// feature is off or the regime is not mature yet → no correction.
    func currentTouchCorrectionOffsets() -> [String: CGVector] {
        guard isTouchOffsetEnabled else { return [:] }
        let model = touchLearning.model(for: currentTouchRegime)
        guard model.maturity >= model.config.applyOn else { return [:] }
        return model.offsets(at: learnableKeyPositions)
    }

    /// Redraws the keyboard once learning has moved the correction noticeably.
    /// Without this, a new correction would wait for something else to redraw.
    func publishTouchCorrectionIfNeeded() {
        /// Pitch fraction; below a point on any key.
        let noticeableChange = 0.01
        let offsets = currentTouchCorrectionOffsets()
        let hasChanged = offsets.count != publishedTouchCorrection.count || offsets.contains { keyId, offset in
            guard let published = publishedTouchCorrection[keyId] else { return true }
            return abs(offset.dx - published.dx) > noticeableChange
                || abs(offset.dy - published.dy) > noticeableChange
        }
        guard hasChanged else { return }
        publishedTouchCorrection = offsets
        objectWillChange.send()
    }

    /// The direction a swipe was meant to have: its measured angle, rotated back
    /// by the learned bias (§14.3). The gesture itself if it is no swipe, the
    /// feature is off or the regime is not mature yet.
    func correctedSwipeGesture(
        _ gesture: GestureType, keyId: String, isReturn: Bool, features: GestureFeatures?
    ) -> GestureType {
        guard isSwipeBiasEnabled, gesture.isSwipe, let features, let mode = activeModeFromDefinition else {
            return gesture
        }
        let model = touchLearning.swipeModel(for: currentTouchRegime)
        guard model.maturity >= model.config.applyOn else { return gesture }
        let corrected = model.correctedGesture(measuredAngle: features.maxDisplacementAngle)
        // A direction that does nothing on this key is not what the user meant.
        let chain = isReturn ? returnSwipeResolverChain : resolverChain
        return chain?.resolve(keyId: keyId, gesture: corrected, in: mode) == nil ? gesture : corrected
    }

    // MARK: - Collection

    /// Runs `dispatch` for a gesture and records the gesture together with the
    /// number of characters it typed. `dispatch` returns whether the gesture
    /// did anything; one that did not is no gesture to learn from.
    func collectingTouchData(
        _ gesture: GestureType,
        keyId: String,
        isReturn: Bool = false,
        touchdown: KeyTouchdown? = nil,
        features: GestureFeatures? = nil,
        dispatch: () -> Bool
    ) -> Bool {
        // The slide keys' taps edit the text, but are no gestures to judge:
        // counted as one, the delete key would take the blame for what it
        // corrects.
        guard isTouchDataCollected,
              activeModeFromDefinition?.key(for: keyId)?.slideType == SlideType.none
        else { return dispatch() }

        // Read before the dispatch, which may switch the mode.
        let keyPosition = learnableKeyPositions[keyId]
        dispatchedCharacterCount = 0
        let isHandled = dispatch()
        let characterCount = dispatchedCharacterCount ?? 0
        dispatchedCharacterCount = nil
        guard isHandled else { return false }

        telemetry.recordGesture(
            gesture, isReturn: isReturn, features: features, touchdown: touchdown, characterCount: characterCount
        )
        // Offsets are learned from taps only: a swipe starts off-center on
        // purpose. Swipes, return swipes included, teach the bias of their sector.
        if gesture == .tap, !isReturn, let touchdown {
            touchLearning.recordTap(
                keyId: keyId, touchdown: touchdown, keyPosition: keyPosition, characterCount: characterCount
            )
        } else if gesture.isSwipe, let features {
            touchLearning.recordSwipe(
                sector: gesture, measuredAngle: features.maxDisplacementAngle, characterCount: characterCount
            )
        } else {
            touchLearning.recordOtherInput(characterCount: characterCount)
        }
        return true
    }

    /// Reports an action from the pipeline to the acceptance filters.
    func recordTouchData(for action: KeyAction) {
        guard isTouchDataCollected else { return }
        switch action.acceptanceEffect {
        case let .typed(characterCount):
            if let dispatched = dispatchedCharacterCount {
                dispatchedCharacterCount = dispatched + characterCount
            } else {
                touchLearning.recordOtherInput(characterCount: characterCount)
                telemetry.recordOtherInput(characterCount: characterCount)
            }
        case .deleted:
            touchLearning.recordUserDelete()
            telemetry.recordUserDelete()
        case .displaced:
            touchLearning.discardPending()
            telemetry.discardPending()
        case .none:
            break
        }
    }

    // MARK: - Lifecycle

    /// Accepts the pending touches when the user has moved on to another text
    /// field: a delete there says nothing about what was typed here.
    func settleTouchDataOnFieldChange() {
        let identifier = textInputTarget?.documentIdentifier
        guard identifier != touchDataDocumentIdentifier else { return }
        touchDataDocumentIdentifier = identifier
        guard isTouchDataCollected else { return }
        touchLearning.acceptPending()
        telemetry.acceptPending()
    }

    /// Saves what was learned before the process may go away. The user closed
    /// the keyboard, so what is still pending has been left standing.
    func persistTouchData() {
        guard isTouchDataCollected else { return }
        touchLearning.acceptPending()
        telemetry.acceptPending()
        touchLearning.persist()
        telemetry.persist()
    }

    /// Picks up a reset made in the host app while the keyboard was away.
    func reloadTouchData() {
        guard isTouchDataCollected else { return }
        touchLearning.reload()
        telemetry.reload()
        publishTouchCorrectionIfNeeded()
    }
}
