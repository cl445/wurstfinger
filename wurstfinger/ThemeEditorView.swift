//
//  ThemeEditorView.swift
//  wurstfinger
//
//  Edits a single theme: name (user themes only), the two surfaces, label colors, and the
//  gesture-trail color. Works on a local copy and calls back on Save/Delete,
//  so the gallery owns persistence. The live preview is the real keyboard
//  renderer, driven by the working copy through `themeOverride`.
//

import SwiftUI

struct ThemeEditorView: View {
    /// Working copy. Edits stay local until Save.
    @State private var theme: KeyboardThemeDefinition

    /// The theme as it was handed in, to tell whether there is work to lose.
    private let initialTheme: KeyboardThemeDefinition

    /// Whether Save *creates* the theme. A new theme is an unpersisted
    /// duplicate: Cancel has to leave no trace, and there is nothing to delete
    /// yet. A `Bool` rather than a `…Mode` enum — the glossary reserves that
    /// word for keyboard state.
    let isNewTheme: Bool

    /// The appearance being edited, or nil while it follows the device.
    /// Everything that shows a color is judged in it. The segment below the
    /// preview switches it, because a theme that serves both appearances has
    /// to be checked in both.
    @State private var appearance: ColorScheme?

    /// Whether a pick changes only the appearance being edited. Off, one color
    /// serves both. Not stored: a theme that was picked apart shows it in its
    /// colors (`KeyboardThemeDefinition.hasSeparateAppearanceColors`).
    @State private var hasSeparateColors: Bool

    /// What switching the separation off reduced to one color per role, so
    /// switching it back on returns the other appearance's colors.
    @State private var themeBeforeMerge: (theme: KeyboardThemeDefinition, appearance: ColorScheme)?

    /// The user's real keyboard geometry, so the corner-radius slider is
    /// judged against the key size they actually type on.
    ///
    /// Read here rather than threaded in as bindings: the gallery no longer
    /// carries a preview of its own, and this screen only ever reads the
    /// geometry — `InteractiveKeyboardPreview` wants bindings, which is a
    /// property of that view, not a reason to put three parameters into this
    /// one's API.
    @AppStorage(SettingsKey.keyAspectRatio.rawValue, store: SharedDefaults.store)
    private var previewAspectRatio = DeviceLayout.defaultKeyAspectRatio

    @AppStorage(SettingsKey.keyboardWidthPoints.rawValue, store: SharedDefaults.store)
    private var previewWidth = DeviceLayout.defaultKeyboardWidth

    @AppStorage(SettingsKey.keyboardHorizontalPosition.rawValue, store: SharedDefaults.store)
    private var previewPosition = DeviceLayout.defaultKeyboardPosition

    /// Returns whether the theme was stored; the editor stays open if not.
    let onSave: (KeyboardThemeDefinition) -> Bool
    let onDelete: (String) -> Void

    /// The trail color only renders while the trail is switched on, so the
    /// editor carries the switch. It is the app-wide setting, not part of the
    /// theme: it applies at once and to every theme.
    @AppStorage(SettingsKey.gestureTrailEnabled.rawValue, store: SharedDefaults.store)
    private var gestureTrailEnabled = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @FocusState private var isNameFocused: Bool
    @State private var showDeleteConfirmation = false
    @State private var showDiscardConfirmation = false
    @State private var showSaveError = false

    /// The border color the user last switched off, so switching the border
    /// back on restores it instead of the default.
    @State private var previousKeyBorder: ThemeColor?

    /// The utility key colors last switched off, kept for the same reason.
    @State private var previousUtilityKeyColor: ThemeColor?
    @State private var previousUtilityKeyColorAlternate: ThemeColor?

    /// Whether the utility keys alternated when their own color was switched
    /// off. The kept second color alone does not tell: it may have been
    /// switched off earlier.
    @State private var wereUtilityKeysAlternating = false

    /// Whether the rarely-touched label roles are unfolded.
    @State private var areMoreColorsShown = false

    init(
        theme: KeyboardThemeDefinition,
        isNewTheme: Bool,
        initialAppearance: ColorScheme? = nil,
        onSave: @escaping (KeyboardThemeDefinition) -> Bool,
        onDelete: @escaping (String) -> Void
    ) {
        _theme = State(initialValue: theme)
        initialTheme = theme
        _appearance = State(initialValue: initialAppearance)
        _hasSeparateColors = State(initialValue: theme.hasSeparateAppearanceColors)
        self.isNewTheme = isNewTheme
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var trimmedName: String {
        theme.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var editedAppearance: ColorScheme {
        appearance ?? systemColorScheme
    }

    /// The appearance a restored color is reduced to, nil while light and dark
    /// keep their own. The one the merge used, like every other color shows,
    /// even if the preview has switched since; `restoringAppearanceColors` would
    /// take any other value for a pick.
    private var mergedAppearance: ColorScheme? {
        hasSeparateColors ? nil : themeBeforeMerge?.appearance ?? editedAppearance
    }

    private var hasUnsavedChanges: Bool {
        theme != initialTheme
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Above the form, so it stays in view while a color or a
                // slider further down is changed. Not while the name is being
                // typed: with the system keyboard up there is no room for both.
                if !isPreviewInline, !isNameFocused {
                    preview
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }

                Form {
                    if isPreviewInline {
                        Section {
                            preview
                                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                                .listRowBackground(Color.clear)
                        }
                    }

                    // Not auto-focused: the system keyboard that focus raises
                    // hides the live preview, which is the one thing this
                    // screen exists to show. A duplicate arrives with a usable
                    // name already, so naming is a choice, not a gate.
                    // A built-in keeps its localized name.
                    if !theme.isBuiltIn {
                        Section("Name") {
                            TextField("Theme name", text: $theme.name)
                                .focused($isNameFocused)
                                .submitLabel(.done)
                        }
                    }

                    separateColorsSection
                    keysSection
                    if theme.keySurface == .color {
                        utilityKeysSection
                    }
                    backgroundSection
                    labelsSection
                    gestureTrailSection
                    if theme.isCustomized {
                        restoreSection
                    } else if !theme.isBuiltIn {
                        deleteSection
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .background(Color(.systemGroupedBackground))
            .animation(.easeInOut(duration: 0.2), value: isNameFocused)
            // The theme's own name for an existing theme: it fits an inline
            // title between Cancel and Save, which "Edit Theme" does not in
            // every language, and it says *which* theme rather than repeating
            // what the sheet obviously is.
            .navigationTitle(isNewTheme ? Text("New Theme") : Text(theme.displayName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasUnsavedChanges {
                            showDiscardConfirmation = true
                        } else {
                            dismiss()
                        }
                    }
                    .confirmationDialog(
                        "Discard your changes?",
                        isPresented: $showDiscardConfirmation,
                        titleVisibility: .visible
                    ) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
            .confirmationDialog(
                "Delete this theme?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Theme", role: .destructive) {
                    onDelete(theme.id)
                    dismiss()
                }
            }
            .alert("This theme could not be saved", isPresented: $showSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your themes were last saved by a newer version of Wurstfinger. Update the app to change them.")
            }
            // Swiping the sheet away would drop the edits without a word;
            // Cancel asks first.
            .interactiveDismissDisabled(hasUnsavedChanges)
        }
    }

    private func save() {
        var saved = theme
        saved.name = trimmedName
        if onSave(saved) {
            dismiss()
        } else {
            showSaveError = true
        }
    }

    // MARK: - Preview

    /// A phone in landscape is too short to pin anything above the form.
    private var isPreviewInline: Bool {
        verticalSizeClass == .compact
    }

    /// Low enough that some keys stay visible above the system color picker,
    /// which covers the lower two thirds of the screen (on an iPhone SE, all
    /// of it).
    private static var previewHeight: CGFloat {
        max(180, DeviceLayout.screenBounds.height * 0.25)
    }

    /// The real renderer, not a mock: it is the only way to preview glass on
    /// glass, and because it mounts the actual grid, swiping over it draws the
    /// trail in the edited color. The segment sits below the keyboard, where
    /// the color picker may cover it but not the keys.
    private var preview: some View {
        VStack(spacing: 12) {
            InteractiveKeyboardPreview(
                aspectRatio: $previewAspectRatio,
                width: $previewWidth,
                position: $previewPosition,
                appearanceOverride: editedAppearance,
                themeOverride: theme,
                compactHeight: Self.previewHeight
            )
            // Inline it fills the screen, and a keyboard that takes swipes would
            // leave next to nothing to scroll the form with.
            .allowsHitTesting(!isPreviewInline)
            appearancePicker
        }
    }

    // MARK: - Sections

    private var appearancePicker: some View {
        Picker("Editing appearance", selection: Binding(
            get: { editedAppearance },
            set: { appearance = $0 }
        )) {
            Label("Light Mode", systemImage: "sun.max").tag(ColorScheme.light)
            Label("Dark Mode", systemImage: "moon").tag(ColorScheme.dark)
        }
        .pickerStyle(.segmented)
    }

    /// Whether light and dark get their own colors, and what a pick changes
    /// right now. Whole sentences per appearance, because the segment's labels
    /// do not fit into one in every language.
    private var separateColorsSection: some View {
        Section {
            Toggle("Separate colors for Light and Dark Mode", isOn: Binding(
                get: { hasSeparateColors },
                set: { setSeparateColors($0) }
            ))
        } footer: {
            if !hasSeparateColors {
                Text("Colors you pick apply to Light and Dark Mode.")
            } else if editedAppearance == .dark {
                Text("Colors you pick apply to Dark Mode only.")
            } else {
                Text("Colors you pick apply to Light Mode only.")
            }
        }
    }

    private func setSeparateColors(_ isOn: Bool) {
        hasSeparateColors = isOn
        if !isOn {
            // Switched-off colors count too: switched back on, they are
            // reduced like the visible ones. Without a previous color they
            // start from the ones `setUtilityKeyColor` and its counterpart take.
            var original = theme
            original.keyBorder = theme.keyBorder ?? previousKeyBorder
            original.utilityKeyColor = theme.utilityKeyColor ?? previousUtilityKeyColor ?? theme.keyColor
            original.utilityKeyColorAlternate = theme.utilityKeyColorAlternate
                ?? previousUtilityKeyColorAlternate ?? original.utilityKeyColor
            themeBeforeMerge = (original, editedAppearance)
            theme = theme.mergingAppearanceColors(in: editedAppearance)
        } else if let before = themeBeforeMerge {
            theme = theme.restoringAppearanceColors(of: before.theme, mergedIn: before.appearance)
            previousKeyBorder = previousKeyBorder?
                .restored(to: before.theme.keyBorder, mergedIn: before.appearance)
            previousUtilityKeyColor = previousUtilityKeyColor?
                .restored(to: before.theme.utilityKeyColor, mergedIn: before.appearance)
            previousUtilityKeyColorAlternate = previousUtilityKeyColorAlternate?
                .restored(to: before.theme.utilityKeyColorAlternate, mergedIn: before.appearance)
            themeBeforeMerge = nil
        }
    }

    /// Keys: the glass switch, the key colors it replaces, and the shape
    /// controls that apply either way.
    private var keysSection: some View {
        Section {
            Toggle("Liquid Glass", isOn: Binding(
                get: { theme.keySurface == .glass },
                set: { theme.setGlassKeys($0) }
            ))
            // Both surfaces carry the same visible label in different
            // sections; for VoiceOver the accessibility label is the only
            // thing that tells the two switches apart.
            .accessibilityLabel("Liquid Glass keys")

            // Hidden rather than disabled: a disabled color well still shows a
            // swatch and reads as a control that does something. The footer
            // carries the explanation, which VoiceOver reads with the section.
            if theme.keySurface == .color {
                colorRow(title: "Key", color: $theme.keyColor)
                colorRow(title: "Key (pressed)", color: $theme.keyColorActive)
            }

            // Border and radius stay visible in every state: the radius shapes
            // glass too, and the border is drawn on the pre-iOS-26 fallback.
            borderRows
            cornerRadiusRow
            keySpacingRow
        } header: {
            Text("Keys")
        } footer: {
            // swiftlint:disable line_length
            VStack(alignment: .leading, spacing: 8) {
                if theme.keySurface == .glass {
                    // Split per OS: the border controls stay live on both, but only
                    // the pre-iOS-26 fallback actually draws the border. Stating
                    // that unconditionally told an iOS 26 user — a VoiceOver one in
                    // particular — that three controls do something they do not.
                    // The literals have to stay on one line each: a comment between
                    // `Text(` and the string would hide the key from the
                    // localization coverage test.
                    if #available(iOS 26.0, *) {
                        Text(
                            "Glass keys take their color from what is behind the keyboard, so the key colors do not apply. Corner radius still shapes them. Liquid Glass draws no border, so the border settings only take effect if this theme is used on a device before iOS 26."
                        )
                    } else {
                        Text(
                            "Glass keys take their color from what is behind the keyboard, so the key colors do not apply. Corner radius and border still apply: this system renders a simplified translucent style instead of Liquid Glass."
                        )
                    }
                }
                Text(
                    "Key spacing changes only how large the keys are drawn. Every key stays in its place, and a tap in a gap still counts for the nearest key. For a surface without any gaps, also set the corner radius to 0."
                )
            }
            // swiftlint:enable line_length
        }
    }

    /// Function keys: one switch per optional color, because a color well alone
    /// could not lead back to "same as the other keys". Absent on glass keys,
    /// which have no color of their own.
    private var utilityKeysSection: some View {
        Section {
            Toggle("Own color", isOn: Binding(
                get: { theme.utilityKeyColor != nil },
                set: { isOn in
                    if !isOn {
                        previousUtilityKeyColor = theme.utilityKeyColor
                        // Keeps a second color that was switched off before.
                        previousUtilityKeyColorAlternate = theme.utilityKeyColorAlternate
                            ?? previousUtilityKeyColorAlternate
                        wereUtilityKeysAlternating = theme.utilityKeyColorAlternate != nil
                    }
                    theme.setUtilityKeyColor(isOn, previousColor: previousUtilityKeyColor, mergedIn: mergedAppearance)
                    if isOn, wereUtilityKeysAlternating {
                        theme.setUtilityKeyColorAlternate(
                            true,
                            previousColor: previousUtilityKeyColorAlternate,
                            mergedIn: mergedAppearance
                        )
                    }
                }
            ))

            if let color = theme.utilityKeyColor {
                colorRow(title: "Function key", color: Binding(
                    get: { color },
                    set: { theme.utilityKeyColor = $0 }
                ))

                Toggle("Alternate with a second color", isOn: Binding(
                    get: { theme.utilityKeyColorAlternate != nil },
                    set: { isOn in
                        if !isOn { previousUtilityKeyColorAlternate = theme.utilityKeyColorAlternate }
                        theme.setUtilityKeyColorAlternate(
                            isOn,
                            previousColor: previousUtilityKeyColorAlternate,
                            mergedIn: mergedAppearance
                        )
                    }
                ))
            }

            if let color = theme.utilityKeyColorAlternate {
                colorRow(title: "Second color", color: Binding(
                    get: { color },
                    set: { theme.utilityKeyColorAlternate = $0 }
                ))
            }
        } header: {
            Text("Function keys")
        } footer: {
            if theme.utilityKeyColor == nil {
                Text("Includes the space bar.")
            } else {
                Text("Includes the space bar. A second color goes to the 123 and return keys.")
            }
        }
    }

    /// Background: the board behind the keys, which is either a color or
    /// near-clear glass.
    private var backgroundSection: some View {
        Section {
            Toggle("Liquid Glass", isOn: Binding(
                get: { theme.boardSurface == .glass },
                set: { theme.setGlassBoard($0) }
            ))
            .accessibilityLabel("Liquid Glass background")

            if theme.boardSurface == .color {
                colorRow(title: "Keyboard background", color: $theme.boardColor)
            }
        } header: {
            Text("Background")
        } footer: {
            if theme.boardSurface == .glass {
                Text("A glass background lets the app behind the keyboard show through, so the background color does not apply.")
            }
        }
    }

    /// Labels: the two colors that decide how the keyboard reads, and behind a
    /// disclosure the four that fine-tune it.
    ///
    /// Six equally-weighted color wells named after model roles was the wrong
    /// shape for this: "Prominent icon" and "Subtle icon" name a prominence,
    /// not a thing on screen, so there was no way to tell from the row which
    /// glyphs it paints. The two that matter stay up front; the rest are named
    /// after the keys they actually colour.
    private var labelsSection: some View {
        Section("Labels") {
            colorRow(title: "Main letter", color: $theme.mainLabel)
            colorRow(title: "Function label", color: $theme.utilityLabel)

            DisclosureGroup(isExpanded: $areMoreColorsShown) {
                colorRow(title: "Hint letter", color: $theme.hintLetter)
                colorRow(title: "Hint symbol", color: $theme.hintSymbol)
                colorRow(title: "Globe and hide icons", color: $theme.hintIconProminent)
                colorRow(title: "Copy and paste icons", color: $theme.hintIconSubtle)
            } label: {
                Text("More colors")
            }
        }
    }

    private var gestureTrailSection: some View {
        Section {
            Toggle("Gesture Trail", isOn: $gestureTrailEnabled)
            if gestureTrailEnabled {
                colorRow(title: "Trail color", color: $theme.gestureTrail)
            }
        } header: {
            Text("Gesture Trail")
        } footer: {
            Text("The trail switch applies to all themes, right away.")
        }
    }

    /// Puts the built-in's original into the working copy, so the preview shows
    /// it and Cancel still brings the customized version back. That is why it
    /// asks no question, unlike the gallery's entry.
    private var restoreSection: some View {
        Section {
            Button {
                restoreOriginal()
            } label: {
                Label("Restore Default", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func restoreOriginal() {
        guard let original = BuiltInThemes.theme(id: theme.id) else { return }
        theme = original
        hasSeparateColors = original.hasSeparateAppearanceColors
        // None of these may bring a discarded color back.
        themeBeforeMerge = nil
        previousKeyBorder = nil
        previousUtilityKeyColor = nil
        previousUtilityKeyColorAlternate = nil
        wereUtilityKeysAlternating = false
    }

    /// Absent while the theme is new — there is nothing persisted to delete,
    /// and Cancel already discards it.
    @ViewBuilder private var deleteSection: some View {
        if !isNewTheme {
            Section {
                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete Theme", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: - Rows

    /// A color well for one theme role. Seeds from the color as it renders in
    /// the edited appearance — not as it renders in the sheet the user happens
    /// to be looking at — and writes back through `picked(_:for:)`.
    private func colorRow(title: LocalizedStringKey, color: Binding<ThemeColor>) -> some View {
        ColorPicker(
            title,
            selection: Binding(
                get: { color.wrappedValue.resolvedColor(in: editedAppearance) ?? .gray },
                set: { color.wrappedValue = picked($0, for: color.wrappedValue) }
            ),
            supportsOpacity: true
        )
    }

    /// The stored color after a pick: for the edited appearance alone, or one
    /// color for both.
    private func picked(_ color: Color, for original: ThemeColor) -> ThemeColor {
        hasSeparateColors ? original.replacing(color, in: editedAppearance) : .from(color)
    }

    @ViewBuilder private var borderRows: some View {
        // The coupled write (a border switched on needs a width to render)
        // lives in the model, so the rule is testable — see
        // `KeyboardThemeDefinition.setKeyBorder(_:)`.
        Toggle("Key border", isOn: Binding(
            get: { theme.keyBorder != nil },
            set: { isOn in
                if !isOn { previousKeyBorder = theme.keyBorder }
                theme.setKeyBorder(
                    isOn,
                    previousColor: previousKeyBorder,
                    mergedIn: mergedAppearance
                )
            }
        ))

        if let border = theme.keyBorder {
            ColorPicker(
                "Border color",
                selection: Binding(
                    get: { border.resolvedColor(in: editedAppearance) ?? .gray },
                    set: { theme.keyBorder = picked($0, for: border) }
                ),
                supportsOpacity: true
            )

            HStack {
                Text("Border width")
                Spacer()
                Text(theme.keyBorderWidth, format: .number.precision(.fractionLength(1)))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .accessibilityHidden(true)
            Slider(value: $theme.keyBorderWidth, in: KeyboardThemeDefinition.minimumKeyBorderWidth ... 4, step: 0.5)
                .accessibilityLabel("Border width")
                .accessibilityValue(Text(theme.keyBorderWidth, format: .number.precision(.fractionLength(1))))
        }
    }

    private var cornerRadiusRow: some View {
        VStack {
            HStack {
                Text("Corner radius")
                Spacer()
                Text(theme.cornerRadius, format: .number.precision(.fractionLength(0)))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .accessibilityHidden(true)
            Slider(value: $theme.cornerRadius, in: 0 ... 24, step: 1)
                .accessibilityLabel("Corner radius")
                .accessibilityValue(Text(theme.cornerRadius, format: .number.precision(.fractionLength(0))))
        }
    }

    /// The slider ends at what this keyboard size allows, so no part of it is
    /// without effect; a larger stored value is kept until it is moved.
    private var keySpacingRow: some View {
        let limit = Double(SettingsLayoutMetrics.maxKeySpacing(width: previewWidth, aspectRatio: previewAspectRatio))
        let spacing = Binding(get: { min(theme.keySpacing, limit) }, set: { theme.keySpacing = $0 })
        let label = "\(Int(spacing.wrappedValue.rounded())) pt"
        return VStack {
            HStack {
                Text("Key spacing")
                Spacer()
                Text(verbatim: label)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .accessibilityHidden(true)
            Slider(value: spacing, in: 0 ... limit, step: 1)
                .accessibilityLabel("Key spacing")
                .accessibilityValue(Text(verbatim: label))
        }
    }
}

#Preview {
    ThemeEditorView(
        theme: {
            var copy = BuiltInThemes.darkGold
            copy.id = "preview-user"
            copy.name = "My Theme"
            return copy
        }(),
        isNewTheme: false,
        onSave: { _ in true },
        onDelete: { _ in }
    )
}
