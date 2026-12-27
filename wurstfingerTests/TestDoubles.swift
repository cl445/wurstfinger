//
//  TestDoubles.swift
//  WurstfingerTests
//
//  Stand-ins for the collaborators the pipeline talks to: the text target it
//  writes through, and the defaults store it reads settings from. Both record
//  or hold state in memory so a test can assert on it without a simulator.
//

import Foundation
import Testing
import UIKit
@testable import WurstfingerApp

/// Mock implementation of TextInputTarget for pipeline tests.
final class MockTextTarget: TextInputTarget {
    enum Event: Equatable {
        case insertText(String)
        case deleteBackward
        case adjustCursor(Int)
    }

    var events: [Event] = []
    var documentContextBeforeInput: String?
    var documentContextAfterInput: String?
    var documentIdentifier: UUID?
    var selectedText: String?
    var isNumericField: Bool = false
    var hasFullAccess: Bool = false
    var autocapitalizationType: UITextAutocapitalizationType?

    func insertText(_ text: String) {
        events.append(.insertText(text))
        // Model UIKit: inserting text replaces the active selection. Clearing
        // `selectedText` lets pipeline tests assert that a raw trigger (rather
        // than a lookback combine) replaced the selection.
        if selectedText != nil { selectedText = nil }
        documentContextBeforeInput = (documentContextBeforeInput ?? "") + text
    }

    func deleteBackward() {
        // Append the event FIRST (order-preserving: AdvancedTextMiddleware
        // cut asserts `events == [.deleteBackward]`), then model UIKit's
        // "delete removes the selection as one unit" — a selected range is
        // cleared without touching `documentContextBeforeInput`.
        events.append(.deleteBackward)
        if selectedText != nil {
            selectedText = nil
            return
        }
        if let ctx = documentContextBeforeInput, !ctx.isEmpty {
            documentContextBeforeInput = String(ctx.dropLast())
        }
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        events.append(.adjustCursor(offset))
        // Mirror UIKit: `adjustTextPosition(byCharacterOffset:)` moves by
        // UTF-16 code units, so apply the offset over the UTF-16 view of the
        // buffer. Landing inside a surrogate pair produces U+FFFD replacement
        // characters, which makes unit mismatches visible in test assertions.
        var before = Array((documentContextBeforeInput ?? "").utf16)
        var after = Array((documentContextAfterInput ?? "").utf16)
        if offset > 0 {
            let moved = min(offset, after.count)
            before.append(contentsOf: after.prefix(moved))
            after.removeFirst(moved)
        } else if offset < 0 {
            let moved = min(-offset, before.count)
            after.insert(contentsOf: before.suffix(moved), at: 0)
            before.removeLast(moved)
        }
        documentContextBeforeInput = String(decoding: before, as: UTF16.self)
        documentContextAfterInput = String(decoding: after, as: UTF16.self)
    }
}

/// Isolated, in-memory `UserDefaults` for tests.
///
/// Replaces the previous `UserDefaults(suiteName: "test.<UUID>")!` pattern,
/// which created a fresh on-disk suite per call. Under parallel test
/// execution that spammed the prefs directory and could return `nil`,
/// crashing on the force-unwrap. This backing store never touches disk,
/// never returns `nil`, and is fully isolated per instance.
///
/// `KeyboardSettings` reads/writes the injected store only via
/// `object(forKey:)` / `set(_:forKey:)` / `removeObject(forKey:)`; the typed
/// accessors are overridden too as a safety net.
class InMemoryUserDefaults: UserDefaults {
    private var storage: [String: Any] = [:]
    private let lock = NSLock()

    convenience init() {
        // suiteName nil backs `super` with the standard domain, but every
        // accessor below is overridden so that domain is never consulted.
        self.init(suiteName: nil)!
    }

    override func object(forKey defaultName: String) -> Any? {
        lock.lock(); defer { lock.unlock() }
        return storage[defaultName]
    }

    override func set(_ value: Any?, forKey defaultName: String) {
        lock.lock(); defer { lock.unlock() }
        storage[defaultName] = value
    }

    // Typed setters route into the in-memory storage as well: without these
    // overrides, a statically-typed call like `set(0.3, forKey:)` resolves to
    // the non-overridden `set(Double,forKey:)` and silently writes to the real
    // standard domain instead.
    override func set(_ value: Double, forKey defaultName: String) {
        set(value as NSNumber, forKey: defaultName)
    }

    override func set(_ value: Float, forKey defaultName: String) {
        set(value as NSNumber, forKey: defaultName)
    }

    override func set(_ value: Int, forKey defaultName: String) {
        set(value as NSNumber, forKey: defaultName)
    }

    override func set(_ value: Bool, forKey defaultName: String) {
        set(value as NSNumber, forKey: defaultName)
    }

    override func removeObject(forKey defaultName: String) {
        lock.lock(); defer { lock.unlock() }
        storage[defaultName] = nil
    }

    override func data(forKey defaultName: String) -> Data? {
        object(forKey: defaultName) as? Data
    }

    override func string(forKey defaultName: String) -> String? {
        object(forKey: defaultName) as? String
    }

    override func stringArray(forKey defaultName: String) -> [String]? {
        object(forKey: defaultName) as? [String]
    }

    override func bool(forKey defaultName: String) -> Bool {
        (object(forKey: defaultName) as? NSNumber)?.boolValue ?? false
    }

    override func integer(forKey defaultName: String) -> Int {
        (object(forKey: defaultName) as? NSNumber)?.intValue ?? 0
    }

    override func double(forKey defaultName: String) -> Double {
        (object(forKey: defaultName) as? NSNumber)?.doubleValue ?? 0
    }

    override func float(forKey defaultName: String) -> Float {
        (object(forKey: defaultName) as? NSNumber)?.floatValue ?? 0
    }
}
