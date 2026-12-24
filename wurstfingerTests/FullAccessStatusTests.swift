//
//  FullAccessStatusTests.swift
//  wurstfingerTests
//
//  Without Full Access the extension cannot write to the app group, so the
//  host app only ever receives positive reports and has to judge their age.
//

import Foundation
import Testing
@testable import WurstfingerApp

struct FullAccessStatusTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    private func status(in defaults: UserDefaults, at date: Date) -> FullAccessStatus {
        FullAccessStatus(
            wasGranted: defaults.bool(forKey: SettingsKey.keyboardFullAccess.rawValue),
            confirmedAt: defaults.double(forKey: SettingsKey.keyboardFullAccessConfirmedAt.rawValue),
            now: date
        )
    }

    @Test func withoutAnyReportFullAccessIsProbablyOff() {
        #expect(status(in: InMemoryUserDefaults(), at: now) == .probablyOff)
    }

    @Test func aReportWithFullAccessConfirmsItUntilItAges() {
        let defaults = InMemoryUserDefaults()
        FullAccessStatus.report(hasFullAccess: true, to: defaults, now: now)

        #expect(status(in: defaults, at: now) == .confirmed)
        #expect(status(in: defaults, at: now + 6 * day) == .confirmed)
        // Aged out, but it was on once: uncertain, not "off".
        #expect(status(in: defaults, at: now + 8 * day) == .unconfirmed)
    }

    /// Installs that granted Full Access before the timestamp existed hold
    /// only the flag. They must not be told that Full Access is off.
    @Test func aFlagWithoutATimestampIsUnconfirmed() {
        let defaults = InMemoryUserDefaults()
        defaults.set(true, forKey: "keyboardFullAccess")

        #expect(status(in: defaults, at: now) == .unconfirmed)
    }

    /// A clock set back leaves a timestamp in the future; it must neither
    /// count as confirmation forever nor block the next report.
    @Test func aFarFutureTimestampIsUnconfirmedAndGetsReplaced() {
        let defaults = InMemoryUserDefaults()
        FullAccessStatus.report(hasFullAccess: true, to: defaults, now: now + 90 * day)
        #expect(status(in: defaults, at: now) == .unconfirmed)

        FullAccessStatus.report(hasFullAccess: true, to: defaults, now: now)
        #expect(status(in: defaults, at: now) == .confirmed)
    }

    /// Every shared-defaults write triggers a settings reload in the keyboard,
    /// so repeated appearances must not write each time.
    @Test func reportsAreRenewedAtMostDaily() {
        let defaults = InMemoryUserDefaults()
        let key = SettingsKey.keyboardFullAccessConfirmedAt.rawValue
        FullAccessStatus.report(hasFullAccess: true, to: defaults, now: now)
        FullAccessStatus.report(hasFullAccess: true, to: defaults, now: now + 0.5 * day)
        #expect(defaults.double(forKey: key) == now.timeIntervalSince1970)

        FullAccessStatus.report(hasFullAccess: true, to: defaults, now: now + 2 * day)
        #expect(defaults.double(forKey: key) == (now + 2 * day).timeIntervalSince1970)
    }

    /// Where the store is writable without Full Access (the Simulator), a
    /// revocation is reported and honoured.
    @Test func aReportWithoutFullAccessTurnsTheStatusOff() {
        let defaults = InMemoryUserDefaults()
        FullAccessStatus.report(hasFullAccess: true, to: defaults, now: now)
        FullAccessStatus.report(hasFullAccess: false, to: defaults, now: now)
        #expect(status(in: defaults, at: now) == .probablyOff)
    }

    @Test func persistedKeysAreStable() {
        #expect(SettingsKey.keyboardFullAccess.rawValue == "keyboardFullAccess")
        #expect(SettingsKey.keyboardFullAccessConfirmedAt.rawValue == "keyboardFullAccessConfirmedAt")
    }
}
