//
//  DataDrivenKeyboardRootView.swift
//  Wurstfinger
//
//  Root SwiftUI view that renders the data-driven keyboard using
//  KeyboardGridView. Replaces KeyboardRootView as the hosting target
//  in KeyboardViewController.
//

import SwiftUI

/// Root view for the data-driven keyboard path. Reads mode and arrangement
/// from the ViewModel and delegates all gesture callbacks back to it.
struct DataDrivenKeyboardRootView: View {
    @ObservedObject var viewModel: KeyboardViewModel

    /// Optional width override used by InteractiveKeyboardPreview.
    /// When nil, falls back to `viewModel.viewWidth`.
    var overrideWidth: CGFloat?

    /// Explicit theme for showcase/screenshot rendering. When set, the
    /// stored selection is bypassed entirely — screenshots can never be
    /// recolored by leftover simulator state.
    var themeOverride: KeyboardThemeDefinition?

    // Single read site for the per-key render settings: one observation per
    // setting for the whole keyboard rather than one per key view. The root
    // re-renders on changes and passes fresh values down. The unstored-value
    // defaults come from `KeyRenderSettings.stock`, so this site and the
    // snapshot type agree on what an untouched installation renders.
    @AppStorage(SettingsKey.cutAllEnabled.rawValue, store: SharedDefaults.store)
    private var isCutAllEnabled = KeyRenderSettings.stock.isCutAllEnabled

    @AppStorage(SettingsKey.areLetterLabelsHidden.rawValue, store: SharedDefaults.store)
    private var areLetterLabelsHidden = KeyRenderSettings.stock.areLetterLabelsHidden

    @AppStorage(SettingsKey.areStandardSymbolLabelsHidden.rawValue, store: SharedDefaults.store)
    private var areStandardSymbolLabelsHidden = KeyRenderSettings.stock.areStandardSymbolLabelsHidden

    @AppStorage(SettingsKey.areExtraSymbolLabelsHidden.rawValue, store: SharedDefaults.store)
    private var areExtraSymbolLabelsHidden = KeyRenderSettings.stock.areExtraSymbolLabelsHidden

    @AppStorage(SettingsKey.isLongPressDigitEnabled.rawValue, store: SharedDefaults.store)
    private var isLongPressDigitEnabled = false

    @AppStorage(SettingsKey.longPressType.rawValue, store: SharedDefaults.store)
    private var storedLongPressType: LongPressType?

    private var longPressType: LongPressType {
        .effective(stored: storedLongPressType, isLegacyDigitEnabled: isLongPressDigitEnabled)
    }

    // The theme selection is observed at the same single site, for the same
    // reason: the resolved theme is handed down through the environment
    // instead of being re-read by every key.
    @AppStorage(SettingsKey.selectedThemeLight.rawValue, store: SharedDefaults.store)
    private var selectedThemeLight: String?

    @AppStorage(SettingsKey.selectedThemeDark.rawValue, store: SharedDefaults.store)
    private var selectedThemeDark: String?

    /// Observed here rather than read once from defaults: the flag decides
    /// whether the dark slot is honoured at all, so the keyboard has to
    /// re-render when the settings screen flips it.
    @AppStorage(SettingsKey.hasSeparateDarkTheme.rawValue, store: SharedDefaults.store)
    private var hasSeparateDarkTheme = false

    /// The keyboard follows the system color scheme. A keyboard extension can
    /// also be asked for a specific appearance via
    /// `textDocumentProxy.keyboardAppearance`; wiring the slot selection to
    /// that instead of `colorScheme` is still open.
    @Environment(\.colorScheme) private var colorScheme

    private var renderSettings: KeyRenderSettings {
        KeyRenderSettings(
            isCutAllEnabled: isCutAllEnabled,
            areLetterLabelsHidden: viewModel.isLabelHidden(.areLetterLabelsHidden, stored: areLetterLabelsHidden),
            areStandardSymbolLabelsHidden: viewModel.isLabelHidden(.areStandardSymbolLabelsHidden, stored: areStandardSymbolLabelsHidden),
            areExtraSymbolLabelsHidden: viewModel.isLabelHidden(.areExtraSymbolLabelsHidden, stored: areExtraSymbolLabelsHidden),
            longPressType: longPressType
        )
    }

    /// Resolved once here for the whole keyboard; key views read it from the
    /// environment. Slot selection uses the shared `ThemeStore` cascade so the
    /// rendered path is the one the tests exercise.
    private var resolvedTheme: ResolvedTheme {
        if let themeOverride {
            return themeOverride.resolved()
        }
        return ThemeStore.theme(
            lightId: selectedThemeLight,
            darkId: selectedThemeDark,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            for: colorScheme
        ).resolved()
    }

    var body: some View {
        let currentWidth = overrideWidth ?? viewModel.viewWidth
        // Single geometry source: the resolved metrics drive the keyboard
        // width here and the row/cell sizes in the grid, so they can never
        // desynchronize — which a second, `@AppStorage`-read source of row
        // heights would allow.
        let metrics = viewModel.layoutMetrics(forContainerWidth: currentWidth)
        let availableSpace = currentWidth - metrics.keyboardWidth
        let horizontalOffset = availableSpace * (viewModel.keyboardHorizontalPosition - 0.5)

        let theme = resolvedTheme
        ZStack {
            // The gaps between the keys are never fully transparent, whatever
            // the theme asks for: a keyboard extension only delivers touches over rendered
            // pixels and UIKit hit-testing ignores `alpha <= 0.01`, so a clear
            // board would drop every tap that lands in an inter-key gap (#198).
            // The resolver floors a color board to
            // `KeyboardThemeDefinition.minimumBoardOpacity`; a glass board
            // paints its fill behind the grid only (below) and stays clear out
            // here, where no key takes a touch, so nothing separates it from
            // the system's globe and dictation strip.
            //
            // It renders as a plain `Color`, matching the pre-engine board
            // exactly: `Color` and `Rectangle().fill` have different ideal
            // sizes, and in the height-free showcase layout that difference
            // would shift the whole keyboard.
            (theme.hasGlassBoard ? Color.clear : theme.boardBackground)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let mode = viewModel.activeModeFromDefinition,
               let arrangement = mode.arrangement(for: viewModel.currentContext) {
                KeyboardGridView(
                    arrangement: arrangement,
                    keys: mode.keys,
                    onGesture: { key, classification in
                        viewModel.handleGesture(
                            classification.gesture,
                            keyId: key.id,
                            isReturn: classification.isReturn,
                            touchdown: classification.touchdown,
                            features: classification.features
                        )
                    },
                    onTouchDown: {
                        viewModel.feedbackTap()
                    },
                    onSlide: { key, phase in
                        viewModel.handleSlide(key, phase: phase)
                    },
                    onLongPress: { key, type in
                        viewModel.handleLongPress(key, type: type)
                    },
                    languageLabel: viewModel.currentLanguageLabel,
                    isLanguageLabelShown: viewModel.hasMultipleLanguages,
                    renderSettings: renderSettings,
                    offsets: viewModel.currentTouchCorrectionOffsets(),
                    // The grid receives this width as its layout bounds (the
                    // outer frame minus the horizontal padding) — used for the
                    // visible Key-Target-Resizing compensation (§5.5).
                    availableWidth: metrics.keyboardWidth - 2 * KeyboardConstants.Layout.horizontalPadding,
                    metrics: metrics
                )
                // Before the paddings: exactly the area the touch cells tile.
                .background {
                    if theme.hasGlassBoard {
                        theme.boardBackground
                    }
                }
                .padding(.horizontal, KeyboardConstants.Layout.horizontalPadding)
                .padding(.top, KeyboardConstants.Layout.verticalPaddingTop)
                .padding(.bottom, KeyboardConstants.Layout.verticalPaddingBottom)
                .frame(width: metrics.keyboardWidth)
                .offset(x: horizontalOffset)
            }
        }
        .frame(maxWidth: .infinity)
        // Pin the entire keyboard render tree to physical LTR. Grid slot
        // positions, the horizontalOffset math above, and the atan2 gesture
        // classification are all physical/absolute, so this cannot affect
        // layout — it only stops the directional hint alignments/paddings
        // (which use semantic leading/trailing) from mirroring under an RTL
        // system language, keeping hints aligned with the physical swipe
        // directions. A lone hint glyph is direction-agnostic, so RTL text
        // still renders correctly. (Finding #4.)
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.keyboardTheme, theme)
    }
}
