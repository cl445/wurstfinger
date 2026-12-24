//
//  KeyboardDefinition.swift
//  Wurstfinger
//
//  Complete definition of a keyboard with all modes and settings.
//

import Foundation

/// Complete definition of a keyboard with all modes and settings.
struct KeyboardDefinition: Codable, Equatable {
    /// Display name (e.g. "Deutsch MessagEase")
    let title: String

    /// Unique ID (e.g. "de_messagease")
    let id: String

    /// Locale identifier as String for Codable (e.g. "de_DE")
    let localeIdentifier: String

    /// Computed: Locale for uppercase logic, auto-capitalization, etc.
    var locale: Locale {
        Locale(identifier: localeIdentifier)
    }

    /// All available modes, accessible by name.
    /// Arbitrarily many modes possible: "main", "shifted", "numeric", "emoji", ...
    let modes: [String: KeyboardMode]

    /// Which mode is active at start (normally "main")
    let defaultMode: String

    /// Keyboard-specific settings
    let settings: KeyboardDefinitionSettings

    /// Label for the numeric mode's "back to alphabet" key (e.g. "abc",
    /// "אבג", "абв"). Retained on the definition so the numeric mode can be
    /// rebuilt at load time (e.g. when switching the numpad style) without
    /// re-deriving the per-language label.
    let numericBackToAlphaLabel: String

    /// Digit set (indexed by value 0–9) for the numeric mode. Retained on the
    /// definition — like `numericBackToAlphaLabel` — so a numpad-style swap
    /// rebuilds the numeric mode with the correct script digits instead of
    /// falling back to Western ASCII. Defaults to `NumericLayouts.westernDigits`.
    let numericDigits: [String]

    init(
        title: String,
        id: String,
        localeIdentifier: String,
        modes: [String: KeyboardMode],
        defaultMode: String,
        settings: KeyboardDefinitionSettings,
        numericBackToAlphaLabel: String = NumericLayouts.defaultBackToAlphaLabel,
        numericDigits: [String] = NumericLayouts.westernDigits
    ) {
        self.title = title
        self.id = id
        self.localeIdentifier = localeIdentifier
        self.modes = modes
        self.defaultMode = defaultMode
        self.settings = settings
        self.numericBackToAlphaLabel = numericBackToAlphaLabel
        self.numericDigits = numericDigits
    }

    /// Convenience: Mode lookup
    func mode(_ name: String) -> KeyboardMode? {
        modes[name]
    }

    /// Returns a copy that types `digits` everywhere a digit comes from: the
    /// numeric mode (in phone order) and the hold on the space bar of every
    /// other mode. A hold on a letter key resolves to the numeric mode's digit.
    func replacingDigits(with digits: [String]) -> KeyboardDefinition {
        guard digits != numericDigits else { return self }
        let spacebar = CommonKeys.spacebar(zeroDigit: digits[0])
        var updated = modes.mapValues { $0.replacingKey(spacebar) }
        updated[ModeNames.numeric] = NumericLayouts.phone(
            digits: digits, backToAlphaLabel: numericBackToAlphaLabel
        )
        return KeyboardDefinition(
            title: title, id: id, localeIdentifier: localeIdentifier,
            modes: updated, defaultMode: defaultMode, settings: settings,
            numericBackToAlphaLabel: numericBackToAlphaLabel,
            numericDigits: digits
        )
    }

    /// Returns a copy with `name`'s mode replaced. Used to swap the numeric
    /// mode (phone/classic) at load time based on user settings.
    func replacingMode(_ name: String, with mode: KeyboardMode) -> KeyboardDefinition {
        var updated = modes
        updated[name] = mode
        return KeyboardDefinition(
            title: title, id: id, localeIdentifier: localeIdentifier,
            modes: updated, defaultMode: defaultMode, settings: settings,
            numericBackToAlphaLabel: numericBackToAlphaLabel,
            numericDigits: numericDigits
        )
    }
}

/// Well-known mode names as constants (extensible without code change)
enum ModeNames {
    static let main = "main"
    static let shifted = "shifted"
    static let capsLock = "capsLock"
    static let numeric = "numeric"
    static let symbols = "symbols"
    static let emoji = "emoji"
}

/// Identifies which text input method is applied to committed characters.
///
/// Most languages commit characters directly. A few need a stateful
/// transformation over recent document context — Vietnamese Telex being
/// the first real example. Making this a data-driven enum on the keyboard
/// definition keeps language activation out of view-controller locale checks.
enum InputMethodType: String, Codable, Equatable {
    /// Characters are committed verbatim. Default.
    case direct

    /// Vietnamese syllable tones, letter shaping, and the standalone w shortcut.
    /// Handled by `TelexInputMiddleware`.
    case telex

    /// Korean Hangul: jamo → syllable composition handled by
    /// `SequentialCompositionMiddleware` driven by the `HangulComposer`
    /// automaton (resolved via `sequentialCombiner`).
    case hangul
}

/// Keyboard-specific settings for a KeyboardDefinition.
struct KeyboardDefinitionSettings: Codable, Equatable {
    /// Auto-capitalization enabled
    let autoCapitalize: Bool

    /// Language-specific compose rule overrides.
    /// Merged with global base rules at runtime: an override wins over the
    /// global rule for the same trigger + base character; all other global
    /// rules stay available.
    /// nil = only use global rules (sufficient for most languages).
    let composeRuleOverrides: ComposeRuleSet?

    /// Which input method to apply to committed characters. Defaults to
    /// `.direct`; set to `.telex` for Vietnamese Telex composition.
    let inputMethod: InputMethodType

    /// Sequential-combine rules (`trigger → base → result`) applied by
    /// `SequentialCompositionMiddleware` (via `sequentialCombiner`): when the
    /// just-typed character (`trigger`) follows a matching `base` already in the
    /// document, both collapse to `result`.
    /// Used by scripts that build characters from a base plus a following mark
    /// — Devanagari vowel lengthening (इ + इ → ई), Japanese kana voicing.
    /// nil = no sequential combine (the default for most languages).
    let combineRuleSet: ComposeRuleSet?

    init(
        autoCapitalize: Bool,
        composeRuleOverrides: ComposeRuleSet?,
        inputMethod: InputMethodType = .direct,
        combineRuleSet: ComposeRuleSet? = nil
    ) {
        self.autoCapitalize = autoCapitalize
        self.composeRuleOverrides = composeRuleOverrides
        self.inputMethod = inputMethod
        self.combineRuleSet = combineRuleSet
    }
}

extension KeyboardDefinitionSettings {
    /// The single sequential-combine strategy for this definition, or `nil`
    /// when the definition does not compose base + following characters.
    ///
    /// Resolving this here — rather than branching inside the pipeline builder
    /// — keeps the choice between a static rule table and an algorithmic
    /// composer in one place: a new algorithmic input method (like Hangul) is
    /// added by extending this switch, and a definition that declares *both* a
    /// `combineRuleSet` and an algorithmic `inputMethod` can no longer silently
    /// drop its table (the assertion below fires loudly in debug instead).
    ///
    /// Feeds `SequentialCompositionMiddleware.composeSingle`.
    var sequentialCombiner: ((_ previous: String, _ trigger: String) -> String?)? {
        // A static rule table wins; the assertion catches a definition that
        // also declares an algorithmic input method so its table can never be
        // silently dropped.
        if let combineRuleSet {
            assert(
                inputMethod != .hangul,
                "A definition must not declare both a combineRuleSet and an algorithmic combiner (\(inputMethod))"
            )
            return { previous, trigger in combineRuleSet.rules[trigger]?[previous] }
        }

        switch inputMethod {
        case .hangul:
            return { previous, trigger in HangulComposer.combine(previous: previous, jamo: trigger) }
        case .direct, .telex:
            // Telex needs the whole syllable, not this single-lookback combiner.
            return nil
        }
    }
}
