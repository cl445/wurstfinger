//
//  KeyboardViewModel+Pipeline.swift
//  Wurstfinger
//
//  Extension that handles the data-driven gesture pipeline:
//  definition loading, resolver chain, pipeline assembly,
//  gesture dispatch, mode switching, and slide handling.
//

import Foundation

extension KeyboardViewModel {
    // MARK: - Data-Driven Loading & Pipeline

    /// Loads a keyboard definition by ID from the registry and sets up the
    /// resolver chain and action pipeline.
    func loadDefinition(for id: String) {
        // Fall back to English if the requested language can't be resolved (e.g.
        // a stale stored id for a language removed in a later version) so the
        // keyboard always renders a layout instead of coming up blank.
        guard let base = KeyboardRegistry.load(id: id)
            ?? KeyboardRegistry.load(id: LanguageMetadata.english.id)
        else { return }
        let definition = applyNumpadType(to: applyDigitSet(to: base))
        currentDefinition = definition
        // Record the signature of what was actually loaded (the id may differ
        // from the requested one after the English fallback) so the controller
        // can skip redundant rebuilds on the next appearance.
        loadedDefinitionSignature = Self.definitionSignature(
            languageId: definition.id,
            numpadType: sharedDefaults.string(forKey: SettingsKey.numpadStyle.rawValue)
        )
        activeModeName = definition.defaultMode
        pipelineLocale = definition.locale
        rebuildResolverChain()
        rebuildPipeline()
    }

    /// Signature of the inputs that determine a loaded definition (language +
    /// numpad type). Pure so the desync-free comparison between the
    /// controller's desired inputs and the view model's loaded state can be
    /// unit-tested without a UIKit lifecycle.
    static func definitionSignature(languageId: String, numpadType: String?) -> String {
        "\(languageId)|\(numpadType ?? "")"
    }

    /// Swaps the numeric mode to the classic (7-8-9) ordering when the user
    /// selected it. The registry caches the phone-style definition, so this
    /// always derives from the canonical phone layout and never mutates the cache.
    private func applyNumpadType(to definition: KeyboardDefinition) -> KeyboardDefinition {
        let raw = sharedDefaults.string(forKey: SettingsKey.numpadStyle.rawValue)
        let numpadType = raw.flatMap(NumpadType.init(rawValue:)) ?? .phone
        guard numpadType == .classic else { return definition }
        let classicNumeric = NumericLayouts.classic(
            digits: definition.numericDigits,
            backToAlphaLabel: definition.numericBackToAlphaLabel
        )
        return definition.replacingMode(ModeNames.numeric, with: classicNumeric)
    }

    /// Whether a layout with native digits types 0–9 instead: because the user
    /// chose so, or because the active field takes numeric input, where native
    /// digits are commonly rejected.
    private var shouldUseWesternDigits: Bool {
        sharedDefaults.bool(forKey: SettingsKey.areWesternDigitsEnabled.rawValue)
            || textInputTarget?.isNumericField == true
    }

    /// Like `applyNumpadType`, derives a copy and leaves the cached definition alone.
    private func applyDigitSet(to definition: KeyboardDefinition) -> KeyboardDefinition {
        shouldUseWesternDigits ? definition.replacingDigits(with: NumericLayouts.westernDigits) : definition
    }

    /// Brings the loaded definition in line with the digits the setting and the
    /// active field call for. Runs on every settings reload and host text
    /// change, so it returns early unless the digit set really changes. Unlike
    /// `loadDefinition(for:)` it keeps the active mode: a field change can
    /// arrive while the keyboard stays on screen.
    func refreshDigits() {
        guard let loaded = currentDefinition,
              KeyboardRegistry.available.first(where: { $0.id == loaded.id })?.hasNativeDigits == true,
              shouldUseWesternDigits != (loaded.numericDigits == NumericLayouts.westernDigits),
              let base = KeyboardRegistry.load(id: loaded.id)
        else { return }
        // `currentDefinition` is not published, and no published property
        // changes along with it here.
        objectWillChange.send()
        currentDefinition = applyNumpadType(to: applyDigitSet(to: base))
        rebuildResolverChain()
        rebuildPipeline()
    }

    /// Injects the text input target (typically a `DocumentProxyTarget`).
    func bindTextInputTarget(_ target: TextInputTarget) {
        textInputTarget = target
        rebuildPipeline()
    }

    /// Injects VC-specific action closures (globe key, dismiss).
    func bindViewControllerActions(
        advanceToNextInputMode: @escaping () -> Void,
        dismissKeyboard: @escaping () -> Void
    ) {
        onAdvanceToNextInputMode = advanceToNextInputMode
        onDismissKeyboard = dismissKeyboard
        rebuildPipeline()
    }

    /// Standard chain: primary → ghost (numeric fallback).
    /// Return-swipe chain: returnSwipe → primary → ghost.
    func rebuildResolverChain() {
        guard let definition = currentDefinition else {
            resolverChain = nil
            returnSwipeResolverChain = nil
            return
        }
        var baseResolvers: [GestureResolver] = [PrimaryResolver()]
        if let numericMode = definition.mode(ModeNames.numeric) {
            baseResolvers.append(GhostKeyResolver(fallbackMode: numericMode))
        }
        resolverChain = GestureResolverChain(resolvers: baseResolvers)
        returnSwipeResolverChain = GestureResolverChain(
            resolvers: [ReturnSwipeResolver()] + baseResolvers
        )
    }

    /// Assembles the full action pipeline with all middlewares.
    func rebuildPipeline() {
        guard let definition = currentDefinition else {
            pipeline = nil
            return
        }
        var middlewares: [ActionMiddleware] = []

        // 1. Haptic feedback — confirmation ticks for state-changing actions
        //    only. The per-keystroke tap haptic fires once at touch-down in
        //    the view layer (`feedbackTap`) and slide steps trigger their own
        //    drag haptic, so text actions MUST stay silent here: a per-action
        //    haptic buzzed every key press and slide step a second time.
        middlewares.append(HapticMiddleware(trigger: { [weak self] action in
            self?.triggerHaptic(for: action)
        }))

        // 2. Compose + Cycle Accents — per-definition engine so language-specific
        // compose rule overrides are honored (rebuilt on every definition load).
        let composeEngine = definition.settings.composeRuleOverrides
            .map { ComposeEngine.withGlobalRules(overrides: $0) } ?? .shared
        middlewares.append(ComposeMiddleware(
            compose: { previous, trigger in
                composeEngine.compose(previous: previous, trigger: trigger)
            },
            cycleAccent: { character in
                composeEngine.cycleAccent(for: character)
            },
            previousCharacter: { [weak self] in
                self?.textInputTarget?.documentContextBeforeInput?.last.map(String.init) ?? ""
            },
            deletePreviousCharacter: { [weak self] in
                self?.textInputTarget?.deleteBackward()
            },
            selectedText: { [weak self] in self?.textInputTarget?.selectedText }
        ))

        // 3. Only layouts with a composition rule need a middleware. The
        // standalone w escape belongs to this Telex pipeline (and text target).
        if definition.settings.inputMethod == .telex {
            middlewares.append(TelexInputMiddleware(target: { [weak self] in self?.textInputTarget }))
        }

        if let combiner = definition.settings.sequentialCombiner {
            middlewares.append(SequentialCompositionMiddleware(
                isActive: { true },
                documentContextBefore: { [weak self] in
                    self?.textInputTarget?.documentContextBeforeInput
                },
                deleteBackward: { [weak self] in
                    self?.textInputTarget?.deleteBackward()
                },
                selectedText: { [weak self] in self?.textInputTarget?.selectedText },
                composeSingle: combiner
            ))
        }

        // 4. Advanced text (delete-forward, capitalize, clipboard). The
        //    clipboard confirmation tick fires from the middleware's success
        //    paths (not upfront in the haptic middleware) so guarded no-ops
        //    stay silent.
        middlewares.append(AdvancedTextMiddleware(
            target: { [weak self] in self?.textInputTarget },
            locale: { [weak self] in self?.pipelineLocale ?? Locale.current },
            onClipboardSuccess: { [weak self] in self?.feedbackStateChange() },
            // Read on use, not captured at build time: the pipeline is only
            // rebuilt on definition or target changes, so a captured value
            // would keep the old setting until the next reload. Cut-all runs
            // once per deliberate circle, so the read is off the hot path.
            isCutAllEnabled: { [weak self] in
                self?.sharedDefaults.bool(forKey: SettingsKey.cutAllEnabled.rawValue) ?? false
            }
        ))

        // 4c. Double-space → sentence terminator (the iOS "." Shortcut). Runs
        //     right before the text-input middleware so it can rewrite the
        //     pending `.space`. The terminator comes from the definition, so
        //     Hindi and Japanese get their own marks. Inert unless enabled.
        middlewares.append(DoubleSpacePeriodMiddleware(
            isEnabled: { [weak self] in
                self?.sharedDefaults.bool(forKey: SettingsKey.doubleSpacePeriodEnabled.rawValue) ?? false
            },
            documentContextBefore: { [weak self] in
                self?.textInputTarget?.documentContextBeforeInput
            },
            selectedText: { [weak self] in
                self?.textInputTarget?.selectedText
            },
            deleteBackward: { [weak self] in
                self?.textInputTarget?.deleteBackward()
            },
            sentenceTerminator: AutoCapitalization.sentenceTerminator(for: definition.locale)
        ))

        // 5. Basic text input (commitText, deleteBackward, space, newline, moveCursor)
        middlewares.append(TextInputMiddleware(
            target: { [weak self] in self?.textInputTarget }
        ))

        // 6. View controller actions (globe, dismiss)
        middlewares.append(ViewControllerActionMiddleware(
            onAdvanceToNextInputMode: { [weak self] in self?.onAdvanceToNextInputMode?() },
            onDismissKeyboard: { [weak self] in self?.onDismissKeyboard?() }
        ))

        // 7. Auto-capitalization
        middlewares.append(AutoCapitalizationMiddleware(
            evaluate: { [weak self] in self?.evaluateAutoCapitalization() },
            onCapitalize: { [weak self] in self?.engageAutoCapitalization() },
            onReleaseCapitalize: { [weak self] in
                // Mirror `refreshAutoCapitalization`: only an *auto-engaged*
                // shift may be released when the context stops calling for
                // capitalization. A manually tapped shift is one-shot and is
                // consumed exclusively by letters (via the shifted mode's
                // auto-transition) — never dropped by delete, symbols,
                // paste, or cut — matching iOS system shift behavior.
                guard let self, shiftEngagedByAutoCapitalization else { return }
                releaseAutoCapitalization()
            }
        ))

        // 8. Mode transitions (auto-transitions from key category)
        middlewares.append(ModeTransitionMiddleware(
            definition: definition,
            onModeChange: { [weak self] newMode in
                self?.switchToMode(newMode)
            }
        ))

        // Touch-offset learning: observe user `.deleteBackward` for the
        // acceptance-filter veto (§4.1) and the telemetry/A/B correction
        // counters (§13/§8). Inert unless the feature is on (telemetry A/B
        // counts always).
        middlewares.append(TouchLearningMiddleware(onUserDelete: { [weak self] in
            self?.touchLearning.recordUserDelete()
            self?.telemetry.recordUserDelete()
        }))

        pipeline = ActionPipeline(middlewares: middlewares)
    }

    // MARK: - Auto-Capitalization

    /// Re-evaluates auto-capitalization outside the key-action pipeline.
    /// Called from `KeyboardViewController` when the host text changes
    /// (keyboard appearance, field switch, caret relocation) so the shift
    /// state matches the new context. Idempotent: `switchToMode` ignores
    /// same-mode switches, so overlapping calls (e.g. `viewWillAppear` and
    /// `textDidChange` both firing on appearance) are harmless.
    func refreshAutoCapitalization() {
        switch evaluateAutoCapitalization() {
        case .some(true):
            engageAutoCapitalization()
        case .some(false):
            // Outside the key pipeline only an *auto-engaged* shift may be
            // released — a manually tapped shift must survive textDidChange
            // firing for caret moves or field switches.
            if shiftEngagedByAutoCapitalization {
                releaseAutoCapitalization()
            }
        case .none:
            break
        }
    }

    /// Returns whether the next key should be capitalized, or `nil` when
    /// auto-capitalization is inactive — either the definition does not
    /// support it for this language or the user disabled it in settings.
    func evaluateAutoCapitalization() -> Bool? {
        guard currentDefinition?.settings.autoCapitalize == true,
              sharedDefaults.bool(forKey: SettingsKey.autoCapitalizeEnabled.rawValue)
        else { return nil }
        let context = textInputTarget?.documentContextBeforeInput
        // The host field has the last word on what to capitalize. A field that
        // declares nothing gets sentences, which is also UIKit's default.
        switch textInputTarget?.autocapitalizationType ?? .sentences {
        case .none:
            // Not nil: a shift engaged for the previous field must be released.
            return false
        case .allCharacters:
            return true
        case .words where AutoCapitalization.isAtWordStart(context: context):
            return true
        default:
            break
        }
        // Sentence-opening punctuation (Spanish ¿/¡) capitalizes the letter
        // that immediately follows it, matching iOS system keyboards.
        if let last = context?.last,
           AutoCapitalization.shouldCapitalizeImmediately(after: String(last)) {
            return true
        }
        return AutoCapitalization.shouldCapitalize(context: context, locale: pipelineLocale)
    }

    /// Engages the shifted mode for the next key. Only fires from `main`:
    /// caps lock must survive sentence enders, and the numeric/symbol
    /// modes must not be hijacked into the letter modes.
    func engageAutoCapitalization() {
        guard activeModeName == ModeNames.main else { return }
        switchToMode(ModeNames.shifted)
        shiftEngagedByAutoCapitalization = activeModeName == ModeNames.shifted
    }

    /// Releases a pending auto-shift. Only fires from `shifted` so caps
    /// lock and non-letter modes are never demoted.
    func releaseAutoCapitalization() {
        guard activeModeName == ModeNames.shifted else { return }
        switchToMode(ModeNames.main)
    }

    // MARK: - Touch-Offset Learning Context

    /// Whether the learned touch-offset correction is enabled (§6.1).
    var isTouchOffsetEnabled: Bool {
        sharedDefaults.bool(forKey: SettingsKey.touchOffsetEnabled.rawValue)
    }

    /// The active learning regime: orientation × the user's declared posture
    /// (§3.1/§6.3). Posture is read fresh from `SharedDefaults` so a change in
    /// the host app takes effect on the next gesture without a keyboard restart.
    ///
    /// On this branch the keyboard renders a portrait arrangement in all
    /// orientations and the view model does not expose the physical orientation,
    /// so orientation is fixed to `.portrait` for v1. Add the orientation axis
    /// once the controller plumbs physical orientation through.
    var currentTouchRegime: TouchRegime {
        let posture = PostureClass(
            settingValue: sharedDefaults.string(forKey: SettingsKey.touchOffsetPosture.rawValue)
        )
        return TouchRegime(orientation: .portrait, posture: posture)
    }

    /// The per-key offsets to apply right now (§4.4, §5.4): the learned model's
    /// offsets for the current regime, gated by the toggle and the regime's
    /// maturity. Empty when off or not yet mature → no correction.
    func currentTouchCorrectionOffsets() -> [String: CGVector] {
        guard isTouchOffsetEnabled else { return [:] }
        let model = touchLearning.model(for: currentTouchRegime)
        guard model.maturity >= TouchOffsetConfiguration.default.applyOn else { return [:] }
        return model.allOffsets()
    }

    /// Normalized center position of a key in the current arrangement (`[0,1]²`),
    /// used as the reach-surface input (§5.2). `nil` if the key is not placed.
    func normalizedKeyPosition(_ keyId: String) -> CGPoint? {
        guard let arrangement = currentArrangement else { return nil }
        let cells = GridLayoutSolver.solve(arrangement)
        guard let cell = cells.first(where: { $0.keyId == keyId }) else { return nil }
        let columns = max(arrangement.columns, 1)
        let rows = max(GridLayoutSolver.rowCount(arrangement), 1)
        return CGPoint(
            x: (Double(cell.column) + Double(cell.columnSpan) / 2) / Double(columns),
            y: (Double(cell.row) + Double(cell.rowSpan) / 2) / Double(rows)
        )
    }

    // MARK: - Gesture Dispatch

    /// Central entry point for the data-driven gesture path.
    ///
    /// Returns whether the gesture resolved to a binding and was dispatched.
    /// The long-press path uses this to decide whether the touch is consumed:
    /// a key without a long-press binding (e.g. return, globe) must keep its
    /// normal tap on release instead of being swallowed by the failed hold.
    ///
    /// - Parameters:
    ///   - touchdown: the touchdown normalized to the key's frame (`[0,1]²`),
    ///     plumbed for offset learning (§4.1). `nil` from callers that don't
    ///     supply it (tests, internal slide-driven taps). Consumed in P5.
    ///   - features: discriminating gesture features for telemetry (§13).
    @discardableResult
    func handleGesture(
        _ gesture: GestureType,
        keyId: String,
        isReturn: Bool,
        touchdown: CGPoint? = nil,
        features: GestureFeatures? = nil
    ) -> Bool {
        guard let mode = activeModeFromDefinition else { return false }

        // Telemetry (§13) + A/B proxy metric (§8): record every classified
        // gesture (all classes, incl. circular below).
        telemetry.recordGesture(gesture, isReturn: isReturn, features: features)

        // Circular gestures: try requested direction, fall back to opposite.
        if gesture == .circularClockwise || gesture == .circularCounterclockwise {
            handleCircular(keyId: keyId, in: mode, gesture: gesture)
            return true
        }

        let chain = isReturn ? returnSwipeResolverChain : resolverChain
        guard let binding = chain?.resolve(keyId: keyId, gesture: gesture, in: mode) else { return false }

        // Touch-offset learning (§4.1): record real taps (with a touchdown) for
        // the acceptance filter. Swipes/returns are excluded; user deletes are
        // observed by TouchLearningMiddleware. Inert unless the feature is on.
        if gesture == .tap, !isReturn, let touchdown {
            touchLearning.recordTap(keyId: keyId, touchdown: touchdown)
            // Counterfactual benefit (§8): did the applied correction change which
            // key this tap hit? Uses the same offset that drove the assignment.
            if isTouchOffsetEnabled {
                let offset = currentTouchCorrectionOffsets()[keyId] ?? .zero
                telemetry.recordTapOutcome(
                    regimeKey: currentTouchRegime.key,
                    isFlip: TelemetryController.isFlip(touchdown: touchdown, offset: offset)
                )
            }
        }

        // Mode and language switches bypass the pipeline, so their
        // confirmation tick fires here instead of in the haptic middleware —
        // but only when the switch actually changed something (same-mode
        // taps and single-language globe swipes are silent no-ops).
        if case let .switchMode(targetMode) = binding.action {
            let previousMode = activeModeName
            handleSwitchMode(targetMode)
            if activeModeName != previousMode {
                feedbackStateChange()
                // Text typed on the digits or symbols may have ended a
                // sentence. Switches among the letter modes are the user's own
                // choice of case and stay as they are.
                if !Self.letterModes.contains(previousMode) {
                    refreshAutoCapitalization()
                }
            }
            return true
        }

        if case .switchToNextLanguage = binding.action {
            let previousLanguage = currentDefinition?.id
            switchToNextLanguage()
            if currentDefinition?.id != previousLanguage {
                feedbackStateChange()
                // The new definition starts in its default mode, whatever the
                // context calls for.
                refreshAutoCapitalization()
            }
            return true
        }

        let context = ActionContext(
            action: binding.action,
            binding: binding,
            mode: activeModeName
        )
        pipeline?.process(context)
        return true
    }

    /// Handles a long press according to the user's setting. Returns whether
    /// it typed anything; an unhandled press leaves the touch to its release,
    /// so holding a key without a letter still types what a tap would.
    func handleLongPress(_ key: KeyDefinition, type: LongPressType) -> Bool {
        switch type {
        case .off: false
        case .digit: handleGesture(.longPress, keyId: key.id, isReturn: false)
        case .uppercase: typeCapitalByHolding(keyId: key.id)
        }
    }

    /// Types the key's letter as a capital, resolved in the mode that is
    /// active now: the hold may have started before a mode switch. Where the
    /// capital is what a tap types anyway (caps lock, scripts without case),
    /// the hold must not consume the touch, or resting on the key would
    /// swallow the swipe that follows.
    private func typeCapitalByHolding(keyId: String) -> Bool {
        guard let key = activeModeFromDefinition?.key(for: keyId),
              let center = centerLetter(of: key), center.capital != center.letter
        else { return false }
        dispatchAction(.commitText(center.capital))
        return true
    }

    /// Handles a circular gesture. Checks for an explicit binding first
    /// (e.g. superscripts in numeric mode), then falls back to
    /// inserting the uppercase center character, then tries the opposite
    /// direction's binding.
    private func handleCircular(keyId: String, in mode: KeyboardMode, gesture: GestureType) {
        guard let key = mode.key(for: keyId) else { return }
        let opposite: GestureType = gesture == .circularClockwise
            ? .circularCounterclockwise : .circularClockwise

        // 1. Explicit binding for this direction
        if let binding = key.bindings[gesture] {
            dispatchBinding(binding)
            return
        }
        // 2. Uppercase of center character (letter keys)
        if tryUppercaseCenter(key: key) {
            return
        }
        // 3. Fallback to opposite direction's binding
        if let binding = key.bindings[opposite] {
            dispatchBinding(binding)
        }
    }

    /// Tries to insert the uppercase center character.
    private func tryUppercaseCenter(key: KeyDefinition) -> Bool {
        guard let center = centerLetter(of: key) else { return false }
        dispatchAction(.commitText(center.capital))
        return true
    }

    /// The letter a tap on the key types, and its capital. Nil for keys
    /// without a letter.
    private func centerLetter(of key: KeyDefinition) -> (letter: String, capital: String)? {
        guard let tapBinding = key.bindings[.tap],
              case let .commitText(text) = tapBinding.action,
              text.first?.isLetter == true
        else { return nil }
        let locale = pipelineLocale ?? Locale.current
        // keyboardUppercased (not plain uppercased) keeps ß → ẞ as a single
        // character, matching the shifted-mode generation in the definition
        // layer — a layout with ß on a tap position must not expand to "SS".
        return (text, text.keyboardUppercased(with: locale))
    }

    /// Modes that differ only in the case of the letters they type.
    private static let letterModes: Set<String> = [
        ModeNames.main, ModeNames.shifted, ModeNames.capsLock,
    ]

    /// Handles `.switchMode` actions.
    func handleSwitchMode(_ targetMode: String) {
        switchToMode(targetMode)
    }

    /// Switches to a named mode, updating published state.
    func switchToMode(_ modeName: String) {
        guard modeName != activeModeName,
              let definition = currentDefinition,
              definition.mode(modeName) != nil
        else { return }
        activeModeName = modeName
        // Any mode change invalidates a pending auto-shift; the auto-cap
        // engage path re-sets the flag right after switching.
        shiftEngagedByAutoCapitalization = false
    }

    /// Resets the active mode to the definition's default. Called by the
    /// controller on appearance so a keyboard hidden on the numeric or
    /// shifted mode reopens on letters. No-op (and publish-free) when the
    /// default mode is already active.
    func resetToDefaultMode() {
        guard let definition = currentDefinition else { return }
        switchToMode(definition.defaultMode)
    }

    // MARK: - Slide Gesture Handling

    /// Handles slide events from keys with `slideType != .none`.
    func handleSlide(_ key: KeyDefinition, phase: SlidePhase) {
        switch key.slideType {
        case .moveCursor:
            handleSpaceSlide(phase: phase, key: key)
        case .delete:
            handleDeleteSlide(phase: phase, key: key)
        case .none:
            break
        }
    }

    /// Cursor-movement type for the space-bar drag. Read per gesture (stable
    /// for the duration of a drag); defaults to `.continuous`.
    var cursorMovementType: CursorMovementType {
        let raw = sharedDefaults.string(forKey: SettingsKey.cursorMovementStyle.rawValue)
        return raw.flatMap(CursorMovementType.init(rawValue:)) ?? .continuous
    }

    func handleSpaceSlide(phase: SlidePhase, key: KeyDefinition) {
        switch phase {
        case .began:
            isSpaceDragging = true
            spaceDragResidual = 0
            spaceDragPeak = 0
            // Snapshot the type once so a mid-drag settings change can't switch
            // this gesture between discrete and continuous classification.
            spaceDragCursorType = cursorMovementType
        case let .changed(deltaX):
            guard isSpaceDragging, deltaX != 0 else { return }
            spaceDragResidual += deltaX
            if spaceDragCursorType == .discrete {
                // Track the peak; movement is deferred to `.ended` so the whole
                // swipe counts as a single discrete step.
                if abs(spaceDragResidual) > abs(spaceDragPeak) {
                    spaceDragPeak = spaceDragResidual
                }
            } else {
                stepContinuousCursor()
            }
        case .ended:
            if spaceDragCursorType == .discrete {
                finishDiscreteSpaceSlide()
            }
            isSpaceDragging = false
            spaceDragResidual = 0
            spaceDragPeak = 0
        case .cancelled:
            // System cancelled the touches mid-drag: discard the drag state
            // without committing a discrete move or a tap.
            isSpaceDragging = false
            spaceDragResidual = 0
            spaceDragPeak = 0
        case .tap:
            // May follow a `.began` whose slide never took a step.
            isSpaceDragging = false
            spaceDragResidual = 0
            spaceDragPeak = 0
            handleGesture(.tap, keyId: key.id, isReturn: false)
        case let .swipeUp(isReturn):
            // Only reported when the horizontal slide never activated, so
            // this cannot interfere with cursor movement in either style.
            toggleLabelVisibility(grouped: isReturn)
        case .holdRepeated:
            // The space bar does not repeat; `SlideGestureConfiguration`
            // never reports this for it. Only keeps the switch exhaustive.
            break
        }
    }

    /// MessagEase space-bar label toggles. A plain up-swipe flips the
    /// extra-symbol labels; a return-up swipe (`grouped`) toggles letter and
    /// standard-symbol labels together: only when both are hidden does it
    /// show them again, otherwise it hides both.
    private func toggleLabelVisibility(grouped: Bool) {
        if grouped {
            let hidden = isLabelHidden(.areLetterLabelsHidden) && isLabelHidden(.areStandardSymbolLabelsHidden)
            setLabelFlag(!hidden, forKey: .areLetterLabelsHidden)
            setLabelFlag(!hidden, forKey: .areStandardSymbolLabelsHidden)
        } else {
            let hidden = isLabelHidden(.areExtraSymbolLabelsHidden)
            setLabelFlag(!hidden, forKey: .areExtraSymbolLabelsHidden)
        }
        // Confirmation tick, not a second tap impact: the touch-down already
        // fired the tap haptic, and the toggle is a state change like a
        // mode switch.
        feedbackStateChange()
    }

    /// Writes only a value the store does not already hold. Every write fires
    /// `UserDefaults.didChangeNotification` (a full settings reload) and
    /// invalidates the `@AppStorage` bindings the grid renders from, so
    /// re-asserting a flag that already has the wanted value costs a keyboard
    /// round-trip for nothing — which the grouped toggle would otherwise do
    /// whenever the two flags start out of sync.
    private func setLabelFlag(_ hidden: Bool, forKey key: SettingsKey) {
        guard isLabelHidden(key) != hidden else { return }
        guard shouldPersistSettings else {
            overrideLabelFlag(hidden, forKey: key)
            return
        }
        sharedDefaults.set(hidden, forKey: key.rawValue)
    }

    /// Continuous (joystick) mode: emit one character move per `dragStep` of
    /// accumulated travel.
    ///
    /// The surrounding context is read once per drag update and then walked
    /// locally. `adjustTextPosition` reaches the host application
    /// asynchronously, so when a single update owes more than one step, the
    /// context read back for the second step can still describe the caret
    /// *before* the first move — measuring the same cluster twice and skipping
    /// a character or landing inside an emoji. Device-only: the mock target
    /// updates its context in place.
    private func stepContinuousCursor() {
        let step = KeyboardConstants.SpaceGestures.dragStep
        // A legitimate 120 Hz update owes one or two steps; the cap keeps a
        // corrupt residual (non-finite or absurd) from trapping the `Int`
        // conversion or emitting an unbounded burst. Whatever is left over
        // stays in the residual and is emitted by the following update.
        let raw = (spaceDragResidual / step).rounded(.towardZero)
        guard raw.isFinite, raw != 0 else { return }
        let steps = Int(min(max(raw, -Self.maxCursorStepsPerUpdate), Self.maxCursorStepsPerUpdate))
        let direction = steps < 0 ? -1 : 1
        let context = direction > 0
            ? textInputTarget?.documentContextAfterInput
            : textInputTarget?.documentContextBeforeInput
        for width in Self.clusterWidths(in: context ?? "", count: abs(steps), fromEnd: direction < 0) {
            dispatchAction(.moveCursor(offset: direction * width))
            feedbackDrag()
        }
        spaceDragResidual -= CGFloat(steps) * step
    }

    /// Upper bound on cursor steps emitted from one drag update.
    private static let maxCursorStepsPerUpdate: CGFloat = 32

    /// UTF-16 widths of the first `count` grapheme clusters of `context`,
    /// ordered away from the caret (`fromEnd` walks the text behind the caret
    /// backwards). Steps beyond the known context fall back to one code unit
    /// each — the same fallback `singleGraphemeOffset` uses when the host
    /// exposes no context at all.
    static func clusterWidths(in context: String, count: Int, fromEnd: Bool) -> [Int] {
        guard count > 0 else { return [] }
        let clusters = fromEnd
            ? Array(context.suffix(count).reversed())
            : Array(context.prefix(count))
        return (0 ..< count).map { $0 < clusters.count ? clusters[$0].utf16.count : 1 }
    }

    /// UTF-16 offset that moves the cursor across exactly one grapheme cluster
    /// in `direction` (+1 forward, -1 backward).
    ///
    /// `adjustTextPosition(byCharacterOffset:)` moves by UTF-16 code units, so
    /// multi-unit clusters (emoji, surrogate pairs, ZWJ sequences) need their
    /// full UTF-16 width; otherwise the caret lands inside the cluster. Falls
    /// back to 1 when no document context is available.
    private func singleGraphemeOffset(direction: Int) -> Int {
        let cluster: Character? = direction > 0
            ? textInputTarget?.documentContextAfterInput?.first
            : textInputTarget?.documentContextBeforeInput?.last
        return direction * (cluster?.utf16.count ?? 1)
    }

    /// Discrete (MessagEase) mode: classify the completed swipe.
    /// A regular swipe moves one character; a return swipe (finger returns
    /// toward the origin) moves one whole word in the swipe's direction.
    private func finishDiscreteSpaceSlide() {
        let peak = spaceDragPeak
        let finalX = spaceDragResidual
        // Ignore taps / tiny jitters that never travelled a full step.
        guard abs(peak) >= KeyboardConstants.SpaceGestures.dragStep else { return }

        let direction = peak < 0 ? -1 : 1
        let ratio = abs(finalX) / abs(peak)
        if ratio < KeyboardConstants.SpaceGestures.returnSwipeThreshold {
            moveCursorByWord(direction: direction)
        } else {
            dispatchAction(.moveCursor(offset: singleGraphemeOffset(direction: direction)))
        }
        feedbackDrag()
    }

    /// Moves the cursor by one word in `direction` (+1 forward, -1 backward)
    /// by computing the UTF-16 offset to the nearest word boundary from the
    /// surrounding document context.
    private func moveCursorByWord(direction: Int) {
        let offset: Int = direction > 0
            ? Self.forwardWordOffset(in: textInputTarget?.documentContextAfterInput ?? "")
            : -Self.backwardWordOffset(in: textInputTarget?.documentContextBeforeInput ?? "")
        guard offset != 0 else { return }
        dispatchAction(.moveCursor(offset: offset))
    }

    /// UTF-16 code units from the cursor to the end of the next word: skip
    /// leading whitespace, then the word itself. Iterates graphemes but sums
    /// their UTF-16 widths, matching `adjustTextPosition`'s unit.
    static func forwardWordOffset(in text: String) -> Int {
        var count = 0
        var seenWord = false
        for char in text {
            if char.isWhitespace {
                if seenWord {
                    break
                }
            } else {
                seenWord = true
            }
            count += char.utf16.count
        }
        return count
    }

    /// UTF-16 code units from the cursor back to the start of the previous
    /// word: skip trailing whitespace, then the word itself. Iterates graphemes
    /// but sums their UTF-16 widths, matching `adjustTextPosition`'s unit.
    static func backwardWordOffset(in text: String) -> Int {
        var count = 0
        var seenWord = false
        for char in text.reversed() {
            if char.isWhitespace {
                if seenWord {
                    break
                }
            } else {
                seenWord = true
            }
            count += char.utf16.count
        }
        return count
    }

    func handleDeleteSlide(phase: SlidePhase, key: KeyDefinition) {
        switch phase {
        case .began:
            isDeleteDragging = true
            deleteDragResidual = 0
            deleteDragDirection = 0
            hasDeleteDragStepped = false
        case let .changed(deltaX):
            guard isDeleteDragging, deltaX != 0 else { return }
            if deleteDragDirection == 0 { deleteDragDirection = deltaX }
            deleteDragResidual += deltaX
            let step = KeyboardConstants.DeleteGestures.dragStep
            while deleteDragResidual <= -step {
                dispatchAction(.deleteBackward)
                feedbackDrag()
                hasDeleteDragStepped = true
                deleteDragResidual += step
            }
            while deleteDragResidual >= step {
                dispatchAction(.deleteForward)
                feedbackDrag()
                hasDeleteDragStepped = true
                deleteDragResidual -= step
            }
        case .ended, .cancelled:
            // A flick that latched the slide but lifted before the first step
            // still asked for a deletion, on the side it set out to.
            if phase == .ended, isDeleteDragging, !hasDeleteDragStepped {
                dispatchAction(deleteDragDirection > 0 ? .deleteForward : .deleteBackward)
                feedbackDrag()
            }
            isDeleteDragging = false
            deleteDragResidual = 0
        case .holdRepeated:
            dispatchAction(.deleteBackward)
            feedbackDrag()
        case .tap:
            handleGesture(.tap, keyId: key.id, isReturn: false)
        case .swipeUp:
            // The delete key has no vertical gestures; label toggles are a
            // space-bar feature. `SlideGestureConfiguration.delete` never
            // classifies one, so this case only keeps the switch exhaustive.
            break
        }
    }

    /// Dispatches a raw action through the pipeline (no binding context).
    func dispatchAction(_ action: KeyAction) {
        let context = ActionContext(action: action, binding: nil, mode: activeModeName)
        pipeline?.process(context)
    }

    /// Dispatches a binding through the pipeline, preserving its category context.
    private func dispatchBinding(_ binding: KeyBinding) {
        let context = ActionContext(action: binding.action, binding: binding, mode: activeModeName)
        pipeline?.process(context)
    }
}
