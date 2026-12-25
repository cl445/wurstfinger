//
//  LanguageSelection.swift
//  Wurstfinger
//
//  The language the keyboard extension shows, with and without Full Access.
//

import Foundation

/// Resolves and records the language of the keyboard extension.
///
/// The selection lives in the shared defaults, where the host app reads and
/// writes it too. Without Full Access that store is read-only for the
/// extension, so a language switched to on the keyboard is recorded in the
/// extension's own defaults instead. The record notes which host selection it
/// was made on top of and applies only while that selection stands: once the
/// user picks a language in the host app, the host app wins again.
///
/// Everything in the extension that needs to know the language asks
/// `languageId`, so the loaded layout, the language reported to iOS and the
/// definition kept in memory cannot disagree.
struct LanguageSelection {
    let sharedDefaults: UserDefaults
    let extensionDefaults: UserDefaults

    /// Key of the record in `extensionDefaults`. One dictionary rather than
    /// two keys, so that its halves are always written together.
    static let recordKey = "lastUsedLanguage"

    private enum RecordField {
        static let languageId = "languageId"
        static let hostSelection = "hostSelection"
    }

    /// The language to show, always one that exists in the registry.
    var languageId: String {
        let state = LanguageSettings.loadNormalizedState(from: sharedDefaults)
        return recordedLanguageId(in: state) ?? state.selected
    }

    /// Records a language the user switched to on the keyboard.
    ///
    /// Without Full Access the shared store is left alone: the write would be
    /// refused, but this process might still read its own value back and
    /// mistake it for a choice made in the host app.
    func record(_ languageId: String, hasFullAccess: Bool) {
        if hasFullAccess {
            sharedDefaults.set(languageId, forKey: SettingsKey.selectedLanguageId.rawValue)
            extensionDefaults.removeObject(forKey: Self.recordKey)
        } else {
            var record = [RecordField.languageId: languageId]
            record[RecordField.hostSelection] = hostSelection
            extensionDefaults.set(record, forKey: Self.recordKey)
        }
    }

    /// Applies the startup preference on a cold start: a pinned language wins
    /// over the last-used one. A record left from a time without Full Access
    /// moves to the shared store as soon as that is writable.
    func applyStartupLanguage(hasFullAccess: Bool) {
        discardOutdatedRecord()
        let state = LanguageSettings.loadNormalizedState(from: sharedDefaults)
        if hasFullAccess {
            if let recorded = recordedLanguageId(in: state) {
                record(recorded, hasFullAccess: true)
            }
            LanguageSettings(userDefaults: sharedDefaults).applyStartupLanguage()
        } else if let pinned = state.pinned, pinned != languageId {
            record(pinned, hasFullAccess: false)
        }
    }

    /// Drops a record the host app has overruled. Without this, a user who
    /// changes the selection there and later changes it back would get the
    /// recorded language again.
    func discardOutdatedRecord() {
        guard extensionDefaults.object(forKey: Self.recordKey) != nil else { return }
        let state = LanguageSettings.loadNormalizedState(from: sharedDefaults)
        if recordedLanguageId(in: state) == nil {
            extensionDefaults.removeObject(forKey: Self.recordKey)
        }
    }

    private var hostSelection: String? {
        sharedDefaults.string(forKey: SettingsKey.selectedLanguageId.rawValue)
    }

    /// The recorded language, or nil when there is none, the host selection
    /// has changed since, or the language is no longer enabled.
    private func recordedLanguageId(in state: LanguageSettings.NormalizedState) -> String? {
        guard let record = extensionDefaults.object(forKey: Self.recordKey) as? [String: String],
              let languageId = record[RecordField.languageId],
              record[RecordField.hostSelection] == hostSelection,
              state.enabled.contains(languageId)
        else { return nil }
        return languageId
    }
}
