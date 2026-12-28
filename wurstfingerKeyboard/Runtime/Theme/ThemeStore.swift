//
//  ThemeStore.swift
//  Wurstfinger
//
//  Theme lookup, user-theme persistence, and legacy migration.
//
//  Cross-process note: App-Group defaults do NOT deliver live updates between
//  host app and extension. The extension re-reads on every appearance (its
//  root view resolves per launch); only same-process observers (previews) are
//  live via @AppStorage.
//

import Foundation
import SwiftUI

enum ThemeStore {
    // MARK: - Persistence Format

    /// Envelope around the persisted themes: the user's own, and the built-ins
    /// the user has customized, stored under the built-in's id. `schemaVersion` starts at 1;
    /// this format doubles as the future export wire format, so encode with
    /// sorted keys and decode tolerantly.
    struct Archive: Equatable {
        var schemaVersion: Int
        var themes: [KeyboardThemeDefinition]

        static let currentSchemaVersion = 1
    }

    /// Just the envelope of a stored archive, so the write guard can read the
    /// schema version without decoding — and thereby discarding — the themes.
    private struct SchemaEnvelope: Decodable {
        var schemaVersion: Int?
    }

    /// The last decoded archive, keyed by the bytes it was decoded from.
    ///
    /// Keyed by the raw data rather than invalidated by the writers, because
    /// the host app and the keyboard extension are separate processes: a
    /// write-invalidated cache would go stale in whichever one did not perform
    /// the write. Re-reading `Data` from `UserDefaults` and comparing it is
    /// cheap; the `JSONDecoder` pass is the part worth skipping.
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var decodedArchive: (data: Data, themes: [KeyboardThemeDefinition])?

    /// The user's own themes. Lossy on purpose: a corrupt entry is skipped
    /// instead of destroying all user themes. Customized built-ins are left out,
    /// see `includedThemes(from:)`.
    static func userThemes(defaults: UserDefaults = SharedDefaults.store) -> [KeyboardThemeDefinition] {
        userThemes(from: defaults.data(forKey: SettingsKey.userThemes.rawValue))
    }

    /// Same, for a view that already observes the archive's bytes through
    /// `@AppStorage` — which is what makes it follow edits.
    static func userThemes(from data: Data?) -> [KeyboardThemeDefinition] {
        storedThemes(from: data).filter { !$0.isBuiltIn }
    }

    /// The built-ins in their fixed order, each as the user customized it.
    static func includedThemes(from data: Data?) -> [KeyboardThemeDefinition] {
        let stored = storedThemes(from: data)
        return BuiltInThemes.all.map { builtIn in
            stored.first { $0.id == builtIn.id } ?? builtIn
        }
    }

    private static func storedThemes(defaults: UserDefaults) -> [KeyboardThemeDefinition] {
        storedThemes(from: defaults.data(forKey: SettingsKey.userThemes.rawValue))
    }

    /// Everything in the archive, customized built-ins included. Every write
    /// starts from this list, or it would drop the entries it does not show.
    ///
    /// Called from render paths — the gallery list, and the keyboard's own root
    /// view through `theme(id:defaults:)` — so repeated calls with unchanged
    /// defaults must not re-decode.
    private static func storedThemes(from data: Data?) -> [KeyboardThemeDefinition] {
        guard let data else { return [] }
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let cached = decodedArchive, cached.data == data {
            return cached.themes
        }
        let archive = try? JSONDecoder().decode(Archive.self, from: data)
        let themes = archive?.themes ?? []
        decodedArchive = (data, themes)
        return themes
    }

    /// Writes the archive and returns whether it did. It refuses when defaults
    /// already hold one from a schema this build does not understand. Such a blob reads as "no themes"
    /// (`Archive.init(from:)`), so writing this build's list over it would
    /// delete exactly the themes that read-side guard is protecting. The two
    /// guards only work as a pair.
    ///
    /// An archive that is merely undecodable also reads as "no themes", but
    /// refusing there would lock the user out of saving for good. Its bytes are
    /// set aside under `userThemesBackup` instead.
    @discardableResult
    static func writeThemes(
        _ themes: [KeyboardThemeDefinition],
        defaults: UserDefaults = SharedDefaults.store
    ) -> Bool {
        guard !storedArchiveIsFromANewerSchema(defaults: defaults) else { return false }
        let archive = Archive(schemaVersion: Archive.currentSchemaVersion, themes: themes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(archive) else { return false }
        if let stored = defaults.data(forKey: SettingsKey.userThemes.rawValue),
           (try? JSONDecoder().decode(Archive.self, from: stored)) == nil {
            defaults.set(stored, forKey: SettingsKey.userThemesBackup.rawValue)
        }
        defaults.set(data, forKey: SettingsKey.userThemes.rawValue)
        return true
    }

    private static func storedArchiveIsFromANewerSchema(defaults: UserDefaults) -> Bool {
        guard let data = defaults.data(forKey: SettingsKey.userThemes.rawValue),
              let envelope = try? JSONDecoder().decode(SchemaEnvelope.self, from: data),
              let version = envelope.schemaVersion else {
            return false
        }
        return version > Archive.currentSchemaVersion
    }

    // MARK: - Lookup

    /// The stored theme with this id, which for a built-in is the user's
    /// customized version, else the built-in itself. Without an archive nothing
    /// is decoded on extension launch.
    static func theme(id: String, defaults: UserDefaults = SharedDefaults.store) -> KeyboardThemeDefinition? {
        storedThemes(defaults: defaults).first { $0.id == id } ?? BuiltInThemes.theme(id: id)
    }

    /// Resolves the theme for the given appearance from the two stored
    /// assignments, applying the fallback cascade: assigned theme → the other
    /// assignment → the default theme. This is the single source of truth for the
    /// selection; the keyboard (`DataDrivenKeyboardRootView`), its backdrop and
    /// the settings row all call it, so the tested path is the rendered path.
    ///
    /// Both ids are optional because "never assigned" is a state of its own. An
    /// absent dark id means "same as light", never the default: the user has not
    /// chosen a dark theme yet, and rendering one they never picked would look
    /// like a bug. An absent light id is filled in by
    /// `unassignedThemeId(defaults:)`.
    ///
    /// `hasSeparateDarkTheme` is what makes the dark assignment *mean*
    /// anything: with it off that id is ignored and both appearances render the
    /// light one. That is the whole reason the flag is honoured here rather
    /// than collapsed into the stored ids by the settings screen — overwriting
    /// the dark id would destroy the user's dark assignment on one toggle tap,
    /// while ignoring it keeps the assignment intact for when the flag comes
    /// back on.
    static func theme(
        lightId: String?,
        darkId: String?,
        hasSeparateDarkTheme: Bool,
        for colorScheme: ColorScheme,
        defaults: UserDefaults = SharedDefaults.store
    ) -> KeyboardThemeDefinition {
        theme(
            lightId: lightId ?? unassignedThemeId(defaults: defaults),
            darkId: darkId,
            hasSeparateDarkTheme: hasSeparateDarkTheme,
            for: colorScheme,
            lookup: { theme(id: $0, defaults: defaults) }
        )
    }

    /// The fallback cascade itself, over any source of themes: the settings
    /// row already holds the decoded user themes and must name the theme the
    /// keyboard renders.
    static func theme(
        lightId: String?,
        darkId: String?,
        hasSeparateDarkTheme: Bool,
        for colorScheme: ColorScheme,
        lookup: (String) -> KeyboardThemeDefinition?
    ) -> KeyboardThemeDefinition {
        let defaultId = BuiltInThemes.defaultTheme.id
        let lightId = lightId ?? defaultId
        // The default is looked up too: the user may have customized it.
        guard hasSeparateDarkTheme else {
            return lookup(lightId) ?? lookup(defaultId) ?? BuiltInThemes.defaultTheme
        }
        let darkId = darkId ?? lightId
        let (primary, secondary) = colorScheme == .dark ? (darkId, lightId) : (lightId, darkId)
        return lookup(primary) ?? lookup(secondary) ?? lookup(defaultId) ?? BuiltInThemes.defaultTheme
    }

    /// The theme for the given appearance, reading both assignments and the
    /// flag from defaults. For callers outside SwiftUI; a view observes the
    /// three values itself and passes them in.
    static func selectedTheme(
        for colorScheme: ColorScheme,
        defaults: UserDefaults = SharedDefaults.store
    ) -> KeyboardThemeDefinition {
        theme(
            lightId: defaults.string(forKey: SettingsKey.selectedThemeLight.rawValue),
            darkId: defaults.string(forKey: SettingsKey.selectedThemeDark.rawValue),
            hasSeparateDarkTheme: defaults.bool(forKey: SettingsKey.hasSeparateDarkTheme.rawValue),
            for: colorScheme,
            defaults: defaults
        )
    }

    /// Whether the keyboard needs the system backdrop behind it: only a board
    /// that lets something through shows it. Both appearances count, so a
    /// light/dark change while the keyboard is open never finds it missing.
    static func needsBackdrop(defaults: UserDefaults = SharedDefaults.store) -> Bool {
        [ColorScheme.light, .dark].contains {
            selectedTheme(for: $0, defaults: defaults).isBoardTranslucent
        }
    }

    // MARK: - Editing

    /// A user-owned copy of any theme: a fresh UUID id, an un-taken " Copy"
    /// name, and the source's colors. Built-in status is derived from the id,
    /// so the copy is automatically editable and deletable.
    static func duplicate(
        _ source: KeyboardThemeDefinition,
        existing: [KeyboardThemeDefinition]
    ) -> KeyboardThemeDefinition {
        var copy = source
        copy.id = UUID().uuidString
        copy.name = uniqueCopyName(base: source.displayName, existing: existing)
        return copy
    }

    /// "<name> Copy", disambiguated with a numeric suffix if that name is
    /// already taken, so duplicating twice never yields two identical names.
    private static func uniqueCopyName(base: String, existing: [KeyboardThemeDefinition]) -> String {
        let taken = Set(existing.map(\.name))
        let first = String(format: String(localized: "%@ Copy"), base)
        guard taken.contains(first) else { return first }
        var index = 2
        while taken.contains(String(format: String(localized: "%@ Copy %lld"), base, index)) {
            index += 1
        }
        return String(format: String(localized: "%@ Copy %lld"), base, index)
    }

    /// Replaces the theme with the same id, or appends it. A built-in that
    /// equals its original is removed instead: it is not customized, and a
    /// stored copy would keep it from following a later app version.
    static func upsert(
        _ theme: KeyboardThemeDefinition,
        into list: [KeyboardThemeDefinition]
    ) -> [KeyboardThemeDefinition] {
        if theme.isBuiltIn, !theme.isCustomized {
            return list.filter { $0.id != theme.id }
        }
        var list = list
        if let index = list.firstIndex(where: { $0.id == theme.id }) {
            list[index] = theme
        } else {
            list.append(theme)
        }
        return list
    }

    /// Stores a user theme or a customized built-in. Returns whether it did,
    /// see `writeThemes(_:defaults:)`.
    @discardableResult
    static func saveTheme(
        _ theme: KeyboardThemeDefinition,
        defaults: UserDefaults = SharedDefaults.store
    ) -> Bool {
        writeThemes(upsert(theme, into: storedThemes(defaults: defaults)), defaults: defaults)
    }

    /// Drops the user's customized version of a built-in. Slots that select the
    /// theme keep doing so and show the original again.
    static func restoreBuiltInTheme(id: String, defaults: UserDefaults = SharedDefaults.store) {
        guard BuiltInThemes.ids.contains(id) else { return }
        writeThemes(storedThemes(defaults: defaults).filter { $0.id != id }, defaults: defaults)
    }

    /// Removes a user theme and every slot's reference to it, so a deleted
    /// theme never leaves a slot resolving to nothing. The light slot goes back
    /// to the default. The dark one is cleared, which means "same as light": the
    /// slot may be out of use, and the default would then turn up as a dark theme
    /// nobody chose once the split is switched on again.
    static func deleteUserTheme(id: String, defaults: UserDefaults = SharedDefaults.store) {
        writeThemes(storedThemes(defaults: defaults).filter { $0.id != id }, defaults: defaults)
        if defaults.string(forKey: SettingsKey.selectedThemeLight.rawValue) == id {
            defaults.set(BuiltInThemes.defaultTheme.id, forKey: SettingsKey.selectedThemeLight.rawValue)
        }
        if defaults.string(forKey: SettingsKey.selectedThemeDark.rawValue) == id {
            defaults.removeObject(forKey: SettingsKey.selectedThemeDark.rawValue)
        }
    }

    // MARK: - Migration

    /// The theme to show while none is assigned: the one the legacy
    /// `keyboardStyle` names, Classic on an install that predates themes, the
    /// default on a new one.
    ///
    /// Classic was the only look for anyone who never touched the style, so an
    /// update keeps it. Such an install is recognized by what it has stored,
    /// see `preThemeKeys`. That holds only until this version stores one of
    /// these settings itself, so the answer is settled before: by
    /// `migrateIfNeeded` in the app, by `recordUnassignedTheme` in the extension.
    ///
    /// Also consulted when *reading* the selection, not just by the migration:
    /// without Full Access the extension may not write to the app group, and
    /// the keyboard may well open before the host app does.
    static func unassignedThemeId(defaults: UserDefaults = SharedDefaults.store) -> String {
        if let legacyId = legacyThemeId(defaults: defaults) {
            return legacyId
        }
        // Looked up before the record: the extension writes that one first, so
        // whoever sees a language the extension has just stored sees the record.
        let predatesThemes = preThemeKeys.contains { defaults.object(forKey: $0.rawValue) != nil }
        if let recordedId = defaults.string(forKey: SettingsKey.unassignedTheme.rawValue) {
            return recordedId
        }
        return predatesThemes ? BuiltInThemes.classic.id : BuiltInThemes.defaultTheme.id
    }

    /// Settings whose presence marks an install from before themes. Versions
    /// from 1.3 on store the language on first use. Older ones store it only
    /// when the user picks one, but report Full Access (1.2) and keep whatever
    /// else the user changed. Aspect ratio and position are left out: the host
    /// app registers defaults for them, so they are present on every install.
    /// The tap intensity is what `HapticSettings` replaces `hapticEnabled` with.
    static let preThemeKeys: [SettingsKey] = [
        .selectedLanguageId, .keyboardFullAccess, .keyboardScale, .utilityColumnLeading, .hapticEnabled,
        .hapticIntensityTap,
    ]

    /// The theme a stored legacy `keyboardStyle` corresponds to, or nil when
    /// there is none.
    private static func legacyThemeId(defaults: UserDefaults) -> String? {
        guard let legacy = defaults.string(forKey: SettingsKey.keyboardStyle.rawValue) else {
            return nil
        }
        return switch legacy {
        case "liquidGlass": BuiltInThemes.liquidGlass.id
        // "darkGold" never shipped as a keyboardStyle value; kept so an
        // unreleased dev build's stored value still migrates sensibly.
        case "darkGold": BuiltInThemes.darkGold.id
        default: BuiltInThemes.classic.id
        }
    }

    /// Assigns the light theme once, so what `unassignedThemeId(defaults:)`
    /// reads from the state of the install is decided for good. The dark one
    /// stays absent: the user never chose it, and absent already renders as
    /// "same as light".
    ///
    /// Run by the host app on every launch, before anything stores one of
    /// `preThemeKeys`. A second run finds an assignment and does nothing.
    static func migrateIfNeeded(defaults: UserDefaults = SharedDefaults.store) {
        // Only seed the selection if none exists yet; if another run (or the
        // user) already set one, leave it and just drop the stale legacy key.
        if defaults.string(forKey: SettingsKey.selectedThemeLight.rawValue) == nil {
            defaults.set(unassignedThemeId(defaults: defaults), forKey: SettingsKey.selectedThemeLight.rawValue)
        }
        if defaults.object(forKey: SettingsKey.keyboardStyle.rawValue) != nil {
            defaults.removeObject(forKey: SettingsKey.keyboardStyle.rawValue)
        }
    }

    /// The extension's counterpart to `migrateIfNeeded`, for a keyboard that
    /// opens before the app does. It leaves the assignment itself alone: only
    /// the app writes that, so the two processes can never overwrite a theme
    /// the user has just picked.
    static func recordUnassignedTheme(defaults: UserDefaults = SharedDefaults.store) {
        guard defaults.string(forKey: SettingsKey.selectedThemeLight.rawValue) == nil,
              defaults.string(forKey: SettingsKey.unassignedTheme.rawValue) == nil
        else { return }
        defaults.set(unassignedThemeId(defaults: defaults), forKey: SettingsKey.unassignedTheme.rawValue)
    }
}

extension ThemeStore.Archive: Codable {
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, themes
    }

    /// Wrapper that swallows per-element decode failures.
    private struct FailableTheme: Decodable {
        let value: KeyboardThemeDefinition?

        init(from decoder: Decoder) {
            value = try? KeyboardThemeDefinition(from: decoder)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion)
            ?? Self.currentSchemaVersion
        // A blob from a future schema may give the same field names different
        // meanings. Decoding it field by field would yield a plausible but
        // wrong theme, so drop the themes wholesale instead. What keeps the
        // originals safe is the matching write guard in
        // `ThemeStore.writeThemes`, which refuses to overwrite the blob;
        // dropping them here alone would only hide them until the next save.
        guard schemaVersion <= Self.currentSchemaVersion else {
            themes = []
            return
        }
        let raw = try container.decodeIfPresent([FailableTheme].self, forKey: .themes) ?? []
        themes = raw.compactMap(\.value)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(themes, forKey: .themes)
    }
}
