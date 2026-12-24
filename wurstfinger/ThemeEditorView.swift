//
//  ThemeEditorView.swift
//  wurstfinger
//
//  Edits a single user theme: name, the two surfaces, label colors, and the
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
    /// Everything that shows a color is judged in it, and a pick changes only
    /// this side of an adaptive color (`ThemeColor.replacing(_:in:)`). The
    /// segment above the preview switches it, because a theme that serves both
    /// appearances has to be checked in both.
    @State private var appearance: ColorScheme?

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

    /// The trail color only renders when the user has the trail switched on,
    /// so the editor discloses that instead of offering a control that
    /// silently does nothing.
    @AppStorage(SettingsKey.gestureTrailEnabled.rawValue, store: SharedDefaults.store)
    private var gestureTrailEnabled = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var showDeleteConfirmation = false
    @State private var showDiscardConfirmation = false
    @State private var showSaveError = false

    /// The border color the user last switched off, so switching the border
    /// back on restores it instead of the default.
    @State private var previousKeyBorder: ThemeColor?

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

    private var hasUnsavedChanges: Bool {
        theme != initialTheme
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // The real renderer, not a mock: it is the only way to
                    // preview glass on glass, and because it mounts the actual
                    // grid, swiping over it draws the trail in the edited color.
                    VStack(spacing: 12) {
                        appearancePicker
                        InteractiveKeyboardPreview(
                            aspectRatio: $previewAspectRatio,
                            width: $previewWidth,
                            position: $previewPosition,
                            appearanceOverride: editedAppearance,
                            themeOverride: theme
                        )
                    }
                    // No side insets, so the keyboard keeps its real width. The
                    // row is still clipped to the section's rounded corners;
                    // the segment on top and the inset below stay clear of it.
                    .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 16, trailing: 0))
                    .listRowBackground(Color.clear)
                }

                // Not auto-focused: the system keyboard that focus raises
                // covers the live preview, which is the one thing this screen
                // exists to show. A duplicate arrives with a usable name
                // already, so naming is a choice, not a gate.
                Section("Name") {
                    TextField("Theme name", text: $theme.name)
                }

                keysSection
                backgroundSection
                labelsSection
                gestureTrailSection
                deleteSection
            }
            // The theme's own name for an existing theme: it fits an inline
            // title between Cancel and Save, which "Edit Theme" does not in
            // every language, and it says *which* theme rather than repeating
            // what the sheet obviously is.
            .navigationTitle(isNewTheme ? Text("New Theme") : Text(theme.name))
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
        } header: {
            Text("Keys")
        } footer: {
            if theme.keySurface == .glass {
                // Split per OS: the border controls stay live on both, but only
                // the pre-iOS-26 fallback actually draws the border. Stating
                // that unconditionally told an iOS 26 user — a VoiceOver one in
                // particular — that three controls do something they do not.
                // The literals have to stay on one line each: a comment between
                // `Text(` and the string would hide the key from the
                // localization coverage test.
                // swiftlint:disable line_length
                if #available(iOS 26.0, *) {
                    Text(
                        "Glass keys take their color from what is behind the keyboard, so the key colors do not apply. Corner radius still shapes them. Liquid Glass draws no border, so the border settings only take effect if this theme is used on a device before iOS 26."
                    )
                } else {
                    Text(
                        "Glass keys take their color from what is behind the keyboard, so the key colors do not apply. Corner radius and border still apply: this system renders a simplified translucent style instead of Liquid Glass."
                    )
                }
                // swiftlint:enable line_length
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
            colorRow(title: "Trail color", color: $theme.gestureTrail)
        } header: {
            Text("Gesture Trail")
        } footer: {
            if !gestureTrailEnabled {
                Text("Turn on Gesture Trail in Settings to draw this color while you swipe.")
            }
        }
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
    /// to be looking at — and writes back to that appearance only.
    private func colorRow(title: LocalizedStringKey, color: Binding<ThemeColor>) -> some View {
        ColorPicker(
            title,
            selection: Binding(
                get: { color.wrappedValue.resolvedColor(in: editedAppearance) ?? .gray },
                set: { color.wrappedValue = color.wrappedValue.replacing($0, in: editedAppearance) }
            ),
            supportsOpacity: true
        )
    }

    @ViewBuilder private var borderRows: some View {
        // The coupled write (a border switched on needs a width to render)
        // lives in the model, so the rule is testable — see
        // `KeyboardThemeDefinition.setKeyBorder(_:)`.
        Toggle("Key border", isOn: Binding(
            get: { theme.keyBorder != nil },
            set: { isOn in
                if !isOn { previousKeyBorder = theme.keyBorder }
                theme.setKeyBorder(isOn, previousColor: previousKeyBorder)
            }
        ))

        if let border = theme.keyBorder {
            ColorPicker(
                "Border color",
                selection: Binding(
                    get: { border.resolvedColor(in: editedAppearance) ?? .gray },
                    set: { theme.keyBorder = border.replacing($0, in: editedAppearance) }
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
