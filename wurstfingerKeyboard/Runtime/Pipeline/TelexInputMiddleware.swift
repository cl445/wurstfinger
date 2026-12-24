//
//  TelexInputMiddleware.swift
//  Wurstfinger
//

import Foundation

/// `w` and `uw` both display `ư`, but repeating the key must restore `w`
/// and `uw` respectively. Only the standalone shortcut needs keystroke state:
/// a first `w` types `ư`, a second replaces it with `w`, and a third directly
/// after that types out the whole run, so `www` stays `www`.
final class TelexInputMiddleware: ActionMiddleware {
    private let target: () -> TextInputTarget?
    private let composition: SequentialCompositionMiddleware
    /// The run of `w` keys so far, and the cursor behind its visible text.
    private var pending: (keys: String, cursor: Cursor, pressed: TimeInterval)?
    /// Set after a letter was typed and the host still reports no context.
    /// An empty field reports none either, but not once it holds a letter.
    private var withheldContext: WithheldContext?
    /// Clock for `telexRepeatWindow`, injected so tests can drive it.
    private let now: () -> TimeInterval

    private struct WithheldContext: Equatable {
        let document: UUID?
    }

    /// Check that the next press still follows our insertion, not an unrelated
    /// `ư` after a field switch or caret move. Keep only a small cursor window.
    private struct Cursor: Equatable {
        let document: UUID?
        let before: String
        let after: String

        init(_ target: TextInputTarget, inserting text: String = "") {
            document = target.documentIdentifier
            let window = 8
            let prefix = target.documentContextBeforeInput?.suffix(window) ?? ""
            before = String((prefix + text).suffix(window))
            after = String(target.documentContextAfterInput?.prefix(window) ?? "")
        }

        private init(document: UUID?, before: String, after: String) {
            self.document = document
            self.before = before
            self.after = after
        }

        func replacingLast(with text: String) -> Cursor {
            Cursor(document: document, before: before.dropLast() + text, after: after)
        }
    }

    init(
        target: @escaping () -> TextInputTarget?,
        now: @escaping () -> TimeInterval = { Date().timeIntervalSinceReferenceDate }
    ) {
        self.target = target
        self.now = now
        composition = SequentialCompositionMiddleware(
            isActive: { true },
            documentContextBefore: { target()?.documentContextBeforeInput },
            deleteBackward: { target()?.deleteBackward() },
            selectedText: { target()?.selectedText },
            composeSuffix: ComposeEngine.composeTelexSyllable,
            composeSingle: { _, _ in nil } // composeTelexSyllable covers single letters
        )
    }

    func process(_ context: ActionContext, next: (ActionContext) -> Void) {
        guard let target = target() else {
            pending = nil
            next(context)
            return
        }
        let document = WithheldContext(document: target.documentIdentifier)
        if withheldContext != document || Self.reportsContext(target) {
            withheldContext = nil
        }
        compose(context, target: target, next: next)
        if case let .commitText(text) = context.action, text.last?.isLetter == true, !Self.reportsContext(target) {
            withheldContext = document
        }
    }

    private static func reportsContext(_ target: TextInputTarget) -> Bool {
        target.documentContextBeforeInput?.isEmpty == false
    }

    /// Whether the caret still stands behind the pending run. Without context
    /// it cannot be compared; the document is the same and every other key has
    /// cleared the run, so only a caret move is left, which takes time.
    private func stillFollows(_ cursor: Cursor, pressed: TimeInterval, in target: TextInputTarget) -> Bool {
        guard withheldContext != nil else { return cursor == Cursor(target) }
        return (0 ... KeyboardConstants.TextInput.telexRepeatWindow).contains(now() - pressed)
    }

    private func compose(_ context: ActionContext, target: TextInputTarget, next: (ActionContext) -> Void) {
        let previous = pending
        pending = nil
        guard case let .commitText(key) = context.action, key == "w" || key == "W",
              target.selectedText?.isEmpty != false
        else {
            composition.process(context, next: next)
            return
        }

        func commit(_ text: String) {
            var rewritten = context
            rewritten.action = .commitText(text)
            next(rewritten)
        }

        if let previous, stillFollows(previous.cursor, pressed: previous.pressed, in: target) {
            if previous.keys.count == 1 {
                target.deleteBackward()
                pending = (previous.keys + key, previous.cursor.replacingLast(with: previous.keys), now())
                commit(previous.keys)
            } else {
                commit(previous.keys.dropFirst() + key)
            }
            return
        }

        // Shape (or undo) the preceding nucleus first: aw, ow, uw and uow.
        // Only an unconsumed w starts a shortcut, including at an empty caret.
        composition.process(context) { resolved in
            guard resolved.action == context.action, withheldContext == nil,
                  ComposeEngine.canStartTelexHorn(after: target.documentContextBeforeInput ?? "")
            else {
                next(resolved)
                return
            }
            let vowel = key == "w" ? "ư" : "Ư"
            pending = (key, Cursor(target, inserting: vowel), now())
            commit(vowel)
        }
    }
}
