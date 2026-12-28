//
//  KeyboardShowcaseView.swift
//  wurstfinger
//
//  Keyboard showcase view for automated screenshots
//

import SwiftUI

/// Captures pipeline actions for UI testing.
///
/// Always counts actions (for dead-zone testing). When `capturesText` is set
/// it models a minimal document — text split into `before` and `after` the
/// cursor — so typing UI tests can assert the actual output, including
/// cursor-aware behaviour (space-drag moves the insertion point) and
/// context-dependent actions (compose / capitalize).
private class ActionCountTarget: TextInputTarget, ObservableObject {
    @Published var count: Int = 0
    @Published private var before: String = ""
    @Published private var after: String = ""

    private let capturesText: Bool

    init(capturesText: Bool = false) {
        self.capturesText = capturesText
    }

    /// Full captured text (before + after the cursor).
    var typedText: String {
        before + after
    }

    var documentContextBeforeInput: String? {
        capturesText ? before : nil
    }

    var documentContextAfterInput: String? {
        capturesText ? after : nil
    }

    var selectedText: String? {
        nil
    }

    var hasFullAccess: Bool {
        false
    }

    func insertText(_ text: String) {
        count += 1
        if capturesText { before += text }
    }

    func deleteBackward() {
        count += 1
        if capturesText, !before.isEmpty { before.removeLast() }
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        count += 1
        guard capturesText, offset != 0 else { return }
        if offset > 0 {
            let n = min(offset, after.count)
            before += after.prefix(n)
            after.removeFirst(n)
        } else {
            let n = min(-offset, before.count)
            after = String(before.suffix(n)) + after
            before.removeLast(n)
        }
    }
}

struct KeyboardShowcaseView: View {
    @StateObject private var viewModel = KeyboardViewModel(shouldPersistSettings: false)
    @StateObject private var actionTarget = ActionCountTarget(
        capturesText: ProcessInfo.processInfo.environment["TYPING_TEST"] != nil
    )
    @State private var colorScheme: ColorScheme?

    private let isDeadZoneTest = ProcessInfo.processInfo.environment["DEAD_ZONE_TEST"] != nil
    private let isTypingTest = ProcessInfo.processInfo.environment["TYPING_TEST"] != nil

    /// Resolves the showcase's language id. A `FORCE_LANGUAGE` override (UI
    /// tests) wins verbatim — it may name an id not in the registry, so it must
    /// NOT be routed through the registry-validating helper. Otherwise the
    /// stored id is resolved via `LanguageSettings.resolvedLanguageId`, which
    /// falls back to the detected system language when the stored id is stale.
    static func resolvedShowcaseLanguageId(forceLanguage: String?, storedId: String?) -> String {
        forceLanguage ?? LanguageSettings.resolvedLanguageId(storedId)
    }

    /// Explicit theme injection for screenshots: FORCE_THEME names a theme id
    /// ("classic", "liquid-glass", "dark-gold", "black-yellow"). Defaults to the default theme so
    /// leftover simulator state can never recolor screenshot output.
    private let forcedTheme: KeyboardThemeDefinition = ProcessInfo.processInfo
        .environment["FORCE_THEME"]
        .flatMap { BuiltInThemes.theme(id: $0) } ?? BuiltInThemes.defaultTheme

    var body: some View {
        VStack(spacing: 0) {
            DataDrivenKeyboardRootView(viewModel: viewModel, themeOverride: forcedTheme)
                .frame(maxWidth: .infinity)
                .background(Color.keyboardBackdropStandIn)
                // `.contain` promotes the per-key accessibilityIdentifiers into
                // a queryable container so UI tests can find keys by slot id.
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("showcaseKeyboard")
                .padding(.vertical, 8)

            if isDeadZoneTest {
                Text("\(actionTarget.count)")
                    .accessibilityIdentifier("actionCount")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if isTypingTest {
                // Visible placeholder keeps the element present when empty;
                // the exact text (incl. empty / trailing spaces) is exposed
                // via accessibilityValue and read by tests as `.value`.
                Text(actionTarget.typedText.isEmpty ? "—" : actionTarget.typedText)
                    .accessibilityIdentifier("typedText")
                    .accessibilityValue(actionTarget.typedText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .background(Color(.systemBackground))
        .preferredColorScheme(colorScheme)
        .statusBar(hidden: true)
        .onAppear {
            // Wire up the capturing target for dead-zone and typing tests
            if isDeadZoneTest || isTypingTest {
                viewModel.bindTextInputTarget(actionTarget)
            }

            // Load the definition for the forced language (UI tests) or the
            // stored selection. The forced id is applied to the view model
            // only — the showcase must never persist into the real shared
            // app-group store (`shouldPersistSettings: false`).
            let languageId = Self.resolvedShowcaseLanguageId(
                forceLanguage: ProcessInfo.processInfo.environment["FORCE_LANGUAGE"],
                storedId: SharedDefaults.store.string(forKey: SettingsKey.selectedLanguageId.rawValue)
            )
            viewModel.loadDefinition(for: languageId)

            // Set keyboard mode from environment if specified (for UI tests)
            if let forcedMode = ProcessInfo.processInfo.environment["FORCE_LAYER"] {
                switch forcedMode {
                case "numbers":
                    viewModel.switchToMode(ModeNames.numeric)
                case "symbols":
                    viewModel.switchToMode(ModeNames.symbols)
                case "upper":
                    viewModel.switchToMode(ModeNames.shifted)
                case "lower":
                    viewModel.switchToMode(ModeNames.main)
                default:
                    break
                }
            }

            // Set appearance from environment if specified (for UI tests)
            if let forcedAppearance = ProcessInfo.processInfo.environment["FORCE_APPEARANCE"] {
                switch forcedAppearance {
                case "dark":
                    colorScheme = .dark
                case "light":
                    colorScheme = .light
                default:
                    colorScheme = nil
                }
            }
        }
    }
}

#Preview {
    KeyboardShowcaseView()
}
