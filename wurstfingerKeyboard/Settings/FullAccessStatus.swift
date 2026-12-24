//
//  FullAccessStatus.swift
//  Wurstfinger
//
//  What the host app can conclude about the keyboard's Full Access.
//

import Foundation

/// The host app cannot query Full Access; it depends on reports the extension
/// leaves in the app group. On a device the extension can only write there
/// *while* it has Full Access, so a missing or revoked permission is never
/// reported — it shows only as reports that are absent or grow old. Old
/// reports are ambiguous (revoked, or the keyboard was simply not used), hence
/// a state of its own instead of "off".
enum FullAccessStatus: Equatable {
    /// Reported recently.
    case confirmed
    /// Reported at some point, but not recently.
    case unconfirmed
    /// Never reported, or explicitly reported as off.
    case probablyOff

    /// How long a report counts as recent. A revocation shows in the host app
    /// after this time at the latest.
    private static let confirmationLifetime: TimeInterval = 7 * 24 * 60 * 60
    /// Minimum age before a report is renewed. Every shared-defaults write
    /// makes the keyboard reload its settings, so not every appearance writes.
    private static let renewalInterval: TimeInterval = 24 * 60 * 60

    /// - Parameter confirmedAt: Seconds since 1970, 0 when there is no
    ///   timestamp. Distance rather than age is compared, so a timestamp from
    ///   a clock that was set back later does not stay valid indefinitely.
    init(wasGranted: Bool, confirmedAt: Double, now: Date = Date()) {
        guard wasGranted else {
            self = .probablyOff
            return
        }
        let distance = abs(now.timeIntervalSince1970 - confirmedAt)
        self = distance <= Self.confirmationLifetime ? .confirmed : .unconfirmed
    }

    /// Called by the extension on each appearance.
    static func report(hasFullAccess: Bool, to defaults: UserDefaults, now: Date = Date()) {
        let grantedKey = SettingsKey.keyboardFullAccess.rawValue
        if defaults.bool(forKey: grantedKey) != hasFullAccess {
            // Without Full Access this lands only where the store is writable
            // anyway, as in the Simulator.
            defaults.set(hasFullAccess, forKey: grantedKey)
        }
        guard hasFullAccess else { return }
        let confirmedAtKey = SettingsKey.keyboardFullAccessConfirmedAt.rawValue
        let timestamp = now.timeIntervalSince1970
        if abs(timestamp - defaults.double(forKey: confirmedAtKey)) >= renewalInterval {
            defaults.set(timestamp, forKey: confirmedAtKey)
        }
    }
}
