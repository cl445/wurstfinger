//
//  KeyboardViewModel+LabelVisibility.swift
//  Wurstfinger
//
//  Resolves the label-visibility flags for keyboards that share the store
//  with the real keyboard but must not write to it.
//

import Foundation

/// A label-visibility flag held in memory by a preview, together with the
/// stored value it was toggled from.
struct LabelFlagOverride: Equatable {
    let isHidden: Bool
    let storedValue: Bool
}

extension KeyboardViewModel {
    /// Whether the labels governed by `key` are hidden on this keyboard.
    func isLabelHidden(_ key: SettingsKey) -> Bool {
        isLabelHidden(key, stored: sharedDefaults.bool(forKey: key.rawValue))
    }

    /// Resolves `key` against a stored value the caller already observes. An
    /// override applies only while the stored value it was toggled from is
    /// still in place: a change in the settings wins over a tried-out gesture.
    func isLabelHidden(_ key: SettingsKey, stored: Bool) -> Bool {
        guard let override = labelFlagOverrides[key], override.storedValue == stored else { return stored }
        return override.isHidden
    }

    func overrideLabelFlag(_ isHidden: Bool, forKey key: SettingsKey) {
        labelFlagOverrides[key] = LabelFlagOverride(
            isHidden: isHidden,
            storedValue: sharedDefaults.bool(forKey: key.rawValue)
        )
    }

    /// Forgets overrides whose stored value has changed, so that changing it
    /// back does not bring them back.
    func dropOutdatedLabelFlagOverrides() {
        let current = labelFlagOverrides.filter { key, override in
            override.storedValue == sharedDefaults.bool(forKey: key.rawValue)
        }
        if current != labelFlagOverrides {
            labelFlagOverrides = current
        }
    }
}
