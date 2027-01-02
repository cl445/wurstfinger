//
//  DeletedTextBuffer.swift
//  Wurstfinger
//
//  Remembers what a delete slide removed, so that sliding back restores it.
//

import Foundation

/// The text removed by the current delete slide, newest deletion last.
///
/// `UITextDocumentProxy` does not say what a deletion removed, and its context
/// can lag behind. The buffer therefore records the context in front of each
/// deletion and only hands text back once the current context confirms what is
/// missing. When in doubt it restores nothing rather than the wrong character.
struct DeletedTextBuffer {
    /// The document the text was deleted from, the only one it may return to.
    let documentIdentifier: UUID?
    /// Context before the cursor as it was in front of each deletion.
    private var contexts: [String] = []
    /// Context the last restoration must lead to, until the next deletion.
    private var restoredContext: String?
    /// Whether a deletion ran while the host reported no text. That is the
    /// start of the field, or a line break the host does not show.
    private var hasDeletedUnseenText = false

    init(documentIdentifier: UUID? = nil) {
        self.documentIdentifier = documentIdentifier
    }

    var isEmpty: Bool {
        contexts.isEmpty
    }

    /// Call right before deleting backward.
    mutating func recordDeletion(context: String?, selectedText: String?) {
        // A selection goes as one unit, and hosts shorten long ones.
        guard selectedText?.isEmpty ?? true else {
            self = DeletedTextBuffer(documentIdentifier: documentIdentifier)
            return
        }
        let current = settledContext(context ?? "")
        restoredContext = nil
        guard !current.isEmpty else {
            hasDeletedUnseenText = true
            return
        }
        if hasDeletedUnseenText {
            // There was text after all, so what is recorded does not connect.
            self = DeletedTextBuffer(documentIdentifier: documentIdentifier)
        }
        contexts.append(current)
    }

    /// Returns the text to insert to undo the newest deletion and forgets that
    /// deletion, or `nil` while the context does not confirm what is missing.
    mutating func takeRestorableText(context: String?) -> String? {
        let current = context ?? ""
        guard let target = contexts.last, !contexts.contains(current) else { return nil }
        if let restoredContext, !current.hasSuffix(restoredContext) { return nil }
        if hasDeletedUnseenText {
            guard current.isEmpty else {
                self = DeletedTextBuffer(documentIdentifier: documentIdentifier)
                return nil
            }
            hasDeletedUnseenText = false
        }
        guard let missing = Self.missingText(from: current, to: target) else { return nil }
        contexts.removeLast()
        restoredContext = target
        return missing
    }

    /// The context to record, corrected where the host still reports a state
    /// from before the latest deletion or restoration.
    private func settledContext(_ context: String) -> String {
        if let restoredContext, !context.hasSuffix(restoredContext) { return restoredContext }
        if let last = contexts.last, contexts.contains(context) { return String(last.dropLast()) }
        return context
    }

    private static func missingText(from current: String, to target: String) -> String? {
        let remainder = target.dropLast()
        let currentScalars = current.unicodeScalars
        let targetScalars = target.unicodeScalars
        // Some scripts lose one mark at a time instead of the whole character.
        if currentScalars.count >= remainder.unicodeScalars.count, targetScalars.starts(with: currentScalars) {
            return String(targetScalars.dropFirst(currentScalars.count))
        }
        // The host may show more text again after a line or sentence is gone.
        return current.hasSuffix(remainder) ? target.last.map(String.init) : nil
    }
}
