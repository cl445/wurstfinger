//
//  AcceptanceTracker.swift
//  Wurstfinger
//
//  Self-labeling acceptance filter (spec §4.1): holds the most recent input in
//  a small veto window. A user delete vetoes the input whose character it
//  removes; input that ages out of the window is "accepted" and returned. Only
//  user deletes (the `.deleteBackward` KeyAction in the pipeline) reach this —
//  compose/Telex internal deletes bypass the pipeline and are correctly ignored.
//

import Foundation

/// How a key action affects input that still awaits acceptance.
enum AcceptanceEffect: Equatable {
    /// Puts this many characters in front of the cursor.
    case typed(characterCount: Int)
    /// Removes the character in front of the cursor.
    case deleted
    /// Afterwards the text in front of the cursor no longer is what the
    /// pending input typed, so a delete says nothing about it.
    case displaced
    case none
}

extension KeyAction {
    /// Counted per action, not in the document: the proxy reports its context
    /// late on a device. An action that replaces a character (compose, Telex)
    /// counts as typing one. A delete may then veto an input too few or too
    /// late, which costs a sample but never relabels one.
    var acceptanceEffect: AcceptanceEffect {
        switch self {
        case let .commitText(text): .typed(characterCount: text.count)
        case .compose, .space, .newline: .typed(characterCount: 1)
        case .deleteBackward: .deleted
        case .moveCursor, .paste, .cut, .cutAll: .displaced
        default: .none
        }
    }
}

/// Ring of pending input with a veto window. Not thread-safe (main-thread use).
final class AcceptanceTracker<Sample> {
    /// Input that typed something nobody samples (a space, say) has no sample.
    /// It still takes its place, or a delete would hit the input before it.
    private struct Entry {
        var sample: Sample?
        var characterCount: Int
    }

    /// How many of the most recent entries remain vetoable.
    private let window: Int
    private var pending: [Entry] = []

    init(window: Int) {
        self.window = max(1, window)
    }

    /// Records input and returns the samples that are accepted now. Input that
    /// typed nothing cannot be deleted, so it is accepted at once.
    func record(_ sample: Sample?, characterCount: Int) -> [Sample] {
        guard characterCount > 0 else { return [sample].compactMap(\.self) }
        pending.append(Entry(sample: sample, characterCount: characterCount))
        let overflow = max(pending.count - window, 0)
        defer { pending.removeFirst(overflow) }
        return pending.prefix(overflow).compactMap(\.sample)
    }

    /// A user deleted one character. Returns the sample this vetoes, once, even
    /// if the input typed more characters that are deleted later.
    func recordUserDelete() -> Sample? {
        guard var entry = pending.popLast() else { return nil }
        let vetoed = entry.sample
        entry.sample = nil
        entry.characterCount -= 1
        if entry.characterCount > 0 { pending.append(entry) }
        return vetoed
    }

    /// Forgets the pending input without accepting it.
    func discard() {
        pending.removeAll()
    }

    /// Accepts everything still pending.
    func flush() -> [Sample] {
        defer { pending.removeAll() }
        return pending.compactMap(\.sample)
    }
}
