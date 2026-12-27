//
//  StyleSettingsView.swift
//  wurstfinger
//
//  Theme selection for the keyboard appearance.
//

import SwiftUI

/// What a theme card's menu offers. Built-ins cannot be deleted, only restored,
/// so the list is derived once (`StyleSettingsView.cardActions(for:)`) instead
/// of being re-decided by every control — one shared builder serves both
/// sections, which is exactly where a delete entry could otherwise leak onto a
/// built-in.
///
/// Selecting is deliberately not a case: the card itself is the select
/// control, and a menu entry for it would be a second, redundant route to the
/// tap the user already made to open the menu.
enum ThemeCardAction: CaseIterable {
    case edit
    case duplicate
    case restore
    case delete
}

struct StyleSettingsView: View {
    @AppStorage(SettingsKey.selectedThemeLight.rawValue, store: SharedDefaults.store)
    private var selectedThemeLight: String?

    @AppStorage(SettingsKey.selectedThemeDark.rawValue, store: SharedDefaults.store)
    private var selectedThemeDark: String?

    @AppStorage(SettingsKey.hasSeparateDarkTheme.rawValue, store: SharedDefaults.store)
    private var hasSeparateDarkTheme = false

    /// Which appearance the gallery draws every theme in, or nil while it
    /// follows the device.
    ///
    /// This is a **preview** control first and a slot selector second. It is
    /// shown unconditionally, so a user on a light device can see what a theme
    /// does in the dark without first switching the keyboard to a two-theme
    /// model — the gap the concept filed as UX H2 and which the earlier
    /// version reproduced by folding this switch into the split toggle.
    /// Nil rather than a device-seeded value because there is nothing to seed
    /// from before the first render, and `nil` already means "whatever the
    /// device says" everywhere it is passed on.
    @State private var previewAppearance: ColorScheme?

    /// The device appearance, used to seed the segmented control's selection
    /// while `previewAppearance` is still nil.
    @Environment(\.colorScheme) private var systemColorScheme

    /// The stored archive, observed rather than copied into `@State`. A copy
    /// goes stale: `SettingsView` builds this view once and keeps it, so with
    /// an SDK that evaluates `@State` initial values eagerly (Xcode 26) a
    /// reopened gallery showed — and an edit from it saved over — an old list.
    @AppStorage(SettingsKey.userThemes.rawValue, store: SharedDefaults.store)
    private var userThemesData: Data?

    private var userThemes: [KeyboardThemeDefinition] {
        ThemeStore.userThemes(from: userThemesData)
    }

    /// The built-ins as the user customized them.
    private var includedThemes: [KeyboardThemeDefinition] {
        ThemeStore.includedThemes(from: userThemesData)
    }

    /// The theme open in the editor sheet, if any.
    @State private var editSession: ThemeEditSession?

    /// The user theme the card menu's delete entry is asking about.
    @State private var themePendingDeletion: KeyboardThemeDefinition?

    /// The customized built-in the card menu's restore entry is asking about.
    @State private var themePendingRestore: KeyboardThemeDefinition?

    /// The card a save just created, so the gallery can scroll it into view.
    @State private var themeToRevealId: String?

    /// Whether the template chooser is up.
    @State private var isChoosingTemplate = false

    /// The template picked in the chooser, handed to the editor once the
    /// chooser has finished dismissing — presenting the second sheet from the
    /// first one's dismissal is what keeps the two from racing.
    @State private var pendingTemplate: KeyboardThemeDefinition?

    /// A theme handed to the editor. A duplicate is *not* persisted before the
    /// editor opens — Save creates it — so cancelling leaves no orphaned
    /// "… Copy" behind, and the editor needs to know which case it is in.
    struct ThemeEditSession: Identifiable, Equatable {
        var theme: KeyboardThemeDefinition
        var isNewTheme: Bool

        /// The appearance the editor opens in, or nil to follow the device.
        var appearance: ColorScheme?

        var id: String {
            theme.id
        }
    }

    /// The theme id the gallery currently reflects: the dark slot while the
    /// split is on *and* the gallery is showing dark, otherwise the light slot
    /// (the only slot the resolver reads while the split is off).
    ///
    /// Static, like the write side in `slots(selecting:…)`: this decides which
    /// card wears the checkmark, so getting the flag wrong here shows the user
    /// a theme they are not assigning. Note that previewing dark with the
    /// split off must still report the *light* slot — the preview switch may
    /// never silently retarget which slot the screen is about.
    ///
    /// `themes` is what the gallery lists: an assignment to a theme that is not
    /// among them falls back the way the keyboard does, so the checkmark is on
    /// the theme that renders.
    static func activeThemeId(
        light: String?,
        dark: String?,
        hasSeparateDarkTheme: Bool,
        previewAppearance: ColorScheme,
        themes: [KeyboardThemeDefinition]
    ) -> String {
        ThemeStore.theme(
            lightId: light,
            darkId: dark,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            for: previewAppearance,
            lookup: { id in themes.first { $0.id == id } }
        ).id
    }

    /// The appearance the editor should open `themeId` in: the one it is
    /// assigned to if that is unambiguous, otherwise whatever the gallery is
    /// showing. Without this a theme used only in dark mode opened in light,
    /// where its colors are never seen.
    static func editingAppearance(
        for themeId: String,
        light: String?,
        dark: String?,
        hasSeparateDarkTheme: Bool,
        previewAppearance: ColorScheme?,
        themes: [KeyboardThemeDefinition]
    ) -> ColorScheme? {
        guard hasSeparateDarkTheme else { return previewAppearance }
        func isActive(in appearance: ColorScheme) -> Bool {
            activeThemeId(
                light: light,
                dark: dark,
                hasSeparateDarkTheme: true,
                previewAppearance: appearance,
                themes: themes
            ) == themeId
        }
        switch (isActive(in: .light), isActive(in: .dark)) {
        case (true, false): return .light
        case (false, true): return .dark
        default: return previewAppearance
        }
    }

    /// The appearance the gallery draws in and the editor designs against.
    private var effectiveAppearance: ColorScheme {
        previewAppearance ?? systemColorScheme
    }

    private var activeThemeId: String {
        Self.activeThemeId(
            light: selectedThemeLight,
            dark: selectedThemeDark,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            previewAppearance: effectiveAppearance,
            themes: allThemes
        )
    }

    /// Everything the gallery lists, built-ins first.
    private var allThemes: [KeyboardThemeDefinition] {
        includedThemes + userThemes
    }

    /// Two columns on a phone, more on an iPad. The minimum is the width at
    /// which a `ThemeMiniature` still reads as a keyboard rather than a
    /// texture; below it the card would be back to being a swatch.
    private static let cardColumns = [GridItem(.adaptive(minimum: 132), spacing: 16)]

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    appearanceSection
                    builtInSection
                    userThemesSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
            }
            // A theme saved from the editor is appended to "My Themes", which
            // on a phone can sit below the fold: without this the only visible
            // result of New Theme → Save is a checkmark leaving the card it
            // was copied from.
            .onChange(of: themeToRevealId) { _, id in
                guard let id else { return }
                withAnimation { scrollProxy.scrollTo(id, anchor: .center) }
                themeToRevealId = nil
            }
        }
        .navigationTitle("Themes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isChoosingTemplate = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New Theme")
            }
        }
        // Opening the editor from the chooser's dismissal rather than
        // alongside it: two sheets swapped in the same run-loop pass leave the
        // second one unpresented on iOS.
        .sheet(isPresented: $isChoosingTemplate, onDismiss: openEditorForPendingTemplate) {
            ThemeTemplateChooser(appearance: effectiveAppearance) { template in
                pendingTemplate = template
                isChoosingTemplate = false
            }
        }
        .sheet(item: $editSession) { session in
            ThemeEditorView(
                theme: session.theme,
                isNewTheme: session.isNewTheme,
                // The editor designs for one appearance and has to render in
                // it — otherwise a theme meant for the dark slot is judged
                // against a light board, and every color picked there is wrong
                // where it lands.
                initialAppearance: session.appearance,
                onSave: { updated in save(updated, isNewTheme: session.isNewTheme) },
                onDelete: { id in delete(id: id) }
            )
        }
        // `presenting:` rather than reading `themePendingDeletion` back inside
        // the action: the derived `isPresented` binding nils the state, and
        // nothing defines whether SwiftUI writes it before or after the button
        // runs. Captured payload, no ordering assumption.
        .confirmationDialog(
            "Delete this theme?",
            isPresented: Binding(
                get: { themePendingDeletion != nil },
                set: { if !$0 { themePendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: themePendingDeletion
        ) { theme in
            Button(String(localized: "Delete \(theme.displayName)"), role: .destructive) {
                delete(id: theme.id)
            }
        }
        .confirmationDialog(
            "Discard your changes to this theme?",
            isPresented: Binding(
                get: { themePendingRestore != nil },
                set: { if !$0 { themePendingRestore = nil } }
            ),
            titleVisibility: .visible,
            presenting: themePendingRestore
        ) { theme in
            Button("Restore Default", role: .destructive) {
                ThemeStore.restoreBuiltInTheme(id: theme.id)
            }
        }
    }

    // MARK: - Sections

    /// The light/dark segment and the switch that decides what it means: a
    /// pure preview control while one theme serves both appearances, and the
    /// choice of slot once dark has a theme of its own. The two sit together
    /// so that the switch visibly acts on something.
    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Editing appearance", selection: Binding(
                get: { effectiveAppearance },
                set: { previewAppearance = $0 }
            )) {
                Label("Light Mode", systemImage: "sun.max").tag(ColorScheme.light)
                Label("Dark Mode", systemImage: "moon").tag(ColorScheme.dark)
            }
            .pickerStyle(.segmented)

            Toggle("Use a different theme in Dark Mode", isOn: $hasSeparateDarkTheme)
                .onChange(of: hasSeparateDarkTheme) { _, isOn in
                    // The dark slot is left exactly as it is: the resolver
                    // ignores it while the flag is off
                    // (`ThemeStore.theme(lightId:darkId:hasSeparateDarkTheme:for:)`),
                    // so collapsing it into the light id would buy nothing and
                    // cost the user their dark assignment on a single tap.
                    guard isOn else { return }
                    // The first time there is no dark assignment yet. Pin it
                    // to the current theme, so nothing changes until the user
                    // picks — and so picking a light theme next does not drag
                    // the dark one along.
                    selectedThemeDark = selectedThemeDark ?? selectedThemeLight ?? BuiltInThemes.defaultTheme.id
                    // Switching the split on is a statement about the dark
                    // slot, so show it — otherwise the toggle appears to do
                    // nothing at all on a light device.
                    previewAppearance = .dark
                }

            // Two whole sentences for the slots rather than one with the mode
            // interpolated: the segment's own labels are bare adjectives in
            // most languages ("Hell", "Clair"), and "applies to Hell" is not a
            // sentence in any of them.
            Group {
                if !hasSeparateDarkTheme {
                    Text("One theme applies to both appearances. The selection at the top only changes the preview.")
                } else if effectiveAppearance == .dark {
                    Text("Your choice applies to Dark Mode")
                } else {
                    Text("Your choice applies to Light Mode")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    /// The compiled-in themes, each as the user customized it.
    private var builtInSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Included")
                .font(.headline)

            LazyVGrid(columns: Self.cardColumns, spacing: 16) {
                ForEach(includedThemes) { theme in
                    themeCard(theme)
                }
            }

            // Keyed off the resolved surface style, not the built-in id: a user
            // copy with glass keys hits the same fallback.
            if activeTheme.resolved().hasGlassKeys {
                if #unavailable(iOS 26.0) {
                    Text("Liquid Glass is designed for iOS 26 and later. On earlier versions a simplified translucent style is used.")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }
        }
    }

    /// User-created themes plus the tile that creates one. The tile lives here
    /// rather than in the toolbar alone so the section is never empty: a
    /// heading with nothing below it would not say what belongs there.
    private var userThemesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("My Themes")
                .font(.headline)

            LazyVGrid(columns: Self.cardColumns, spacing: 16) {
                ForEach(userThemes) { theme in
                    themeCard(theme)
                }
                newThemeCard
            }
        }
    }

    /// The theme the gallery currently shows as selected.
    private var activeTheme: KeyboardThemeDefinition {
        allThemes.first { $0.id == activeThemeId } ?? BuiltInThemes.defaultTheme
    }

    // MARK: - Cards

    /// The menu entries a card offers for `theme`. A built-in has no delete;
    /// once it is customized it offers the way back to the original instead.
    static func cardActions(for theme: KeyboardThemeDefinition) -> [ThemeCardAction] {
        guard theme.isBuiltIn else { return [.edit, .duplicate, .delete] }
        return theme.isCustomized ? [.edit, .duplicate, .restore] : [.edit, .duplicate]
    }

    /// One theme card: a miniature of the board in that theme, its name, and a
    /// single menu button. The miniature is what carries the choice — it shows
    /// the letter and utility label colors, the board between the keys, the
    /// corner radius and the border at once, which is why this screen no
    /// longer needs a full-size preview pinned above the list.
    private func themeCard(_ theme: KeyboardThemeDefinition) -> some View {
        let isSelected = activeThemeId == theme.id
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                select(theme)
            } label: {
                miniature(theme, isSelected: isSelected)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(theme.displayName)
            // The ring and the badge are purely visual; VoiceOver needs the trait.
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])

            HStack(spacing: 4) {
                Button {
                    select(theme)
                } label: {
                    cardName(theme, isSelected: isSelected)
                }
                .buttonStyle(.plain)
                // The miniature above already is this button for VoiceOver.
                .accessibilityHidden(true)

                cardMenu(for: theme)
            }
        }
        // Scroll anchor for a freshly saved theme (see `themeToRevealId`).
        .id(theme.id)
    }

    private func cardName(_ theme: KeyboardThemeDefinition, isSelected: Bool) -> some View {
        HStack(spacing: 4) {
            // Beside the name rather than on the miniature: every corner of the
            // miniature is a key, so a badge there sits on top of the very
            // rendering the card exists to show.
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            Text(theme.displayName)
                .font(.subheadline)
                .foregroundColor(.primary)
                .lineLimit(2)

            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func miniature(_ theme: KeyboardThemeDefinition, isSelected: Bool) -> some View {
        // Forced into the previewed appearance: a miniature resolves the
        // theme's semantic colors against its own trait, so on a light device
        // showing dark it would otherwise draw the light rendering of the very
        // theme the segment says is dark. Only the miniature is overridden —
        // the card's name is app chrome and follows the device.
        ThemeMiniature(theme: theme)
            .environment(\.colorScheme, effectiveAppearance)
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.12),
                        lineWidth: isSelected ? 3 : 0.5
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }

    /// The dashed tile that starts a new theme. It opens the same chooser as
    /// the toolbar's "+", so the discoverable route to an editable theme is a
    /// labelled control rather than a duplicate glyph on somebody else's card
    /// plus a footnote.
    private var newThemeCard: some View {
        Button {
            isChoosingTemplate = true
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                // `Color.clear` carries the square, not the content: applying
                // `.aspectRatio` to a stack of intrinsically-sized views asks
                // it to fit *its* content into the ratio, which is not the same
                // as claiming a square cell — and the tile would end up shorter
                // than the miniatures beside it.
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Image(systemName: "plus")
                            .font(.title2)
                            .foregroundStyle(Color.accentColor)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(
                                Color.accentColor.opacity(0.6),
                                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                            )
                    }

                // Same slot as a card's name, so the tile lines up with the
                // miniatures beside it instead of floating a name-row short.
                Text("New Theme")
                    .font(.subheadline)
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(2)
                    .frame(height: 44, alignment: .center)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New Theme")
    }

    /// Every action a card offers, behind one control.
    ///
    /// A menu rather than icon buttons in the row: those would push the name
    /// onto a second line and put delete a finger's width from the control you
    /// tap to select. It also gets the labels for free, so the destructive
    /// entry is a word rather than a red glyph.
    private func cardMenu(for theme: KeyboardThemeDefinition) -> some View {
        Menu {
            ForEach(Self.cardActions(for: theme), id: \.self) { action in
                menuButton(action, for: theme)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body)
                // A menu label has no default hit area of its own; 44 pt is
                // the minimum target and the row is laid out around it.
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        // Without the theme's name the rotor lists one identical "More
        // options" per card. Same pattern as `LanguageSelectionView`.
        .accessibilityLabel(String(localized: "Options for \(theme.displayName)"))
    }

    @ViewBuilder private func menuButton(
        _ action: ThemeCardAction,
        for theme: KeyboardThemeDefinition
    ) -> some View {
        switch action {
        case .edit:
            Button {
                editSession = ThemeEditSession(
                    theme: theme,
                    isNewTheme: false,
                    appearance: Self.editingAppearance(
                        for: theme.id,
                        light: selectedThemeLight,
                        dark: selectedThemeDark,
                        hasSeparateDarkTheme: hasSeparateDarkTheme,
                        previewAppearance: previewAppearance,
                        themes: allThemes
                    )
                )
            } label: {
                // "Customize" says that the original stays recoverable.
                Label(theme.isBuiltIn ? "Customize" : "Edit", systemImage: "pencil")
            }
        case .duplicate:
            Button {
                duplicate(theme)
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
        case .restore:
            Button(role: .destructive) {
                themePendingRestore = theme
            } label: {
                Label("Restore Default", systemImage: "arrow.counterclockwise")
            }
        case .delete:
            Button(role: .destructive) {
                themePendingDeletion = theme
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Theme actions

    /// The editor session a Duplicate tap opens: a user-owned copy of `theme`
    /// that is **not** written to `defaults`. Save creates it, so cancelling
    /// leaves no orphaned "… Copy" behind.
    ///
    /// Static and defaults-injected so that promise is actually testable — the
    /// instance method below is unreachable from a test, and asserting on
    /// `ThemeStore.duplicate` instead only proves that a pure function is pure.
    static func editSession(
        duplicating theme: KeyboardThemeDefinition,
        defaults: UserDefaults = SharedDefaults.store
    ) -> ThemeEditSession {
        ThemeEditSession(
            theme: ThemeStore.duplicate(theme, existing: ThemeStore.userThemes(defaults: defaults)),
            isNewTheme: true
        )
    }

    private func duplicate(_ theme: KeyboardThemeDefinition) {
        var session = Self.editSession(duplicating: theme)
        // Not the source's assignment: a new theme lands in the slot the
        // gallery is showing.
        session.appearance = previewAppearance
        editSession = session
    }

    private func openEditorForPendingTemplate() {
        guard let template = pendingTemplate else { return }
        pendingTemplate = nil
        duplicate(template)
    }

    /// Returns whether the theme was stored. When it was not, the selection
    /// must stay put — it would point at a theme that does not exist — and the
    /// editor stays open with the user's work.
    private func save(_ theme: KeyboardThemeDefinition, isNewTheme: Bool) -> Bool {
        guard ThemeStore.saveTheme(theme) else { return false }
        applySlots(Self.slots(
            afterSaving: theme.id,
            isNewTheme: isNewTheme,
            light: selectedThemeLight,
            dark: selectedThemeDark,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            previewAppearance: effectiveAppearance
        ))
        themeToRevealId = theme.id
        return true
    }

    private func delete(id: String) {
        ThemeStore.deleteUserTheme(id: id)
    }

    /// Assigns the theme to the slot the gallery is about.
    private func select(_ theme: KeyboardThemeDefinition) {
        applySlots(Self.slots(
            selecting: theme.id,
            light: selectedThemeLight,
            dark: selectedThemeDark,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            previewAppearance: effectiveAppearance
        ))
    }

    private func applySlots(_ slots: (light: String?, dark: String?)) {
        selectedThemeLight = slots.light
        selectedThemeDark = slots.dark
    }

    /// The two slot ids after assigning `themeId` to the slot being shown.
    ///
    /// With the split off only the light slot is written — **including while
    /// the gallery previews dark**. That is the invariant that lets the
    /// segment double as a preview control: looking at a theme in the dark
    /// must never change which slot the next tap lands in.
    ///
    /// Mirroring into the dark slot would render identically — the resolver
    /// ignores the dark slot in that state — but it would destroy a stored
    /// dark assignment on a tap, which is the same data loss the toggle itself
    /// was stopped from doing. Leaving the slot alone means switching the
    /// toggle back on restores the user's earlier dark choice instead of
    /// whatever was selected last, so a round trip through the toggle is
    /// lossless from either side.
    static func slots(
        selecting themeId: String,
        light: String?,
        dark: String?,
        hasSeparateDarkTheme: Bool,
        previewAppearance: ColorScheme
    ) -> (light: String?, dark: String?) {
        guard hasSeparateDarkTheme else { return (themeId, dark) }
        return previewAppearance == .dark ? (light, themeId) : (themeId, dark)
    }

    /// The two slot ids after saving. A new theme is always a fresh duplicate,
    /// and selecting it is the only visible result creating one has — but an
    /// edit must leave the selection alone, or editing a theme parked in the
    /// dark slot would silently steal the light one.
    static func slots(
        afterSaving themeId: String,
        isNewTheme: Bool,
        light: String?,
        dark: String?,
        hasSeparateDarkTheme: Bool,
        previewAppearance: ColorScheme
    ) -> (light: String?, dark: String?) {
        guard isNewTheme else { return (light, dark) }
        return slots(
            selecting: themeId,
            light: light,
            dark: dark,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            previewAppearance: previewAppearance
        )
    }
}

/// Picks the built-in a new theme starts from.
///
/// A separate step rather than "duplicate the one you happen to have
/// selected": creating a theme is a different intent from copying a specific
/// one. The templates are the originals, whatever the user customized.
struct ThemeTemplateChooser: View {
    /// The appearance the gallery is showing, so a template is judged in the
    /// same light the card that led here was.
    let appearance: ColorScheme
    let onPick: (KeyboardThemeDefinition) -> Void

    @Environment(\.dismiss) private var dismiss

    /// Wide enough that the miniature still reads as a keyboard in a list row.
    private static let miniatureWidth: CGFloat = 76

    var body: some View {
        NavigationStack {
            List {
                Section("Start from") {
                    ForEach(BuiltInThemes.all) { theme in
                        Button {
                            onPick(theme)
                        } label: {
                            row(theme)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("New Theme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            // Three rows do not need a full-height sheet, and a half sheet
            // keeps the gallery it came from in view.
            .presentationDetents([.medium, .large])
        }
    }

    private func row(_ theme: KeyboardThemeDefinition) -> some View {
        HStack(spacing: 12) {
            ThemeMiniature(theme: theme)
                .frame(width: Self.miniatureWidth)
                .environment(\.colorScheme, appearance)

            VStack(alignment: .leading, spacing: 2) {
                Text(theme.displayName)
                    .font(.body)
                    .foregroundColor(.primary)

                if let description = theme.displayDescription {
                    Text(description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

#Preview {
    NavigationStack {
        StyleSettingsView()
    }
}
