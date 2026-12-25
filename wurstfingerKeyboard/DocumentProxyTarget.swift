//
//  DocumentProxyTarget.swift
//  Wurstfinger
//
//  Thin wrapper conforming to TextInputTarget that delegates to a
//  UITextDocumentProxy. Bridges UIKit's document proxy into the
//  middleware pipeline's protocol-based abstraction.
//

import UIKit

/// Adapts a `UITextDocumentProxy` to the `TextInputTarget` protocol used
/// by the middleware pipeline.
///
/// Holds a weak reference to the owning `UIInputViewController` so it can
/// access `textDocumentProxy` (which may change between input fields) and
/// `hasFullAccess` without extending the controller's lifetime.
final class DocumentProxyTarget: TextInputTarget {
    private weak var controller: UIInputViewController?

    init(controller: UIInputViewController) {
        self.controller = controller
    }

    private var proxy: UITextDocumentProxy? {
        controller?.textDocumentProxy
    }

    func insertText(_ text: String) {
        proxy?.insertText(text)
    }

    func deleteBackward() {
        proxy?.deleteBackward()
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        // Forwarded unchanged: `offset` is already in UTF-16 code units, which
        // is what `UITextDocumentProxy.adjustTextPosition` moves by in practice
        // (its "character offset" naming notwithstanding).
        proxy?.adjustTextPosition(byCharacterOffset: offset)
    }

    var documentContextBeforeInput: String? {
        proxy?.documentContextBeforeInput
    }

    var documentContextAfterInput: String? {
        proxy?.documentContextAfterInput
    }

    var documentIdentifier: UUID? {
        proxy?.documentIdentifier
    }

    var selectedText: String? {
        proxy?.selectedText
    }

    var isNumericField: Bool {
        proxy?.keyboardType?.isNumeric ?? false
    }

    var autocapitalizationType: UITextAutocapitalizationType? {
        proxy?.autocapitalizationType
    }

    var hasFullAccess: Bool {
        controller?.hasFullAccess ?? false
    }
}

extension UIKeyboardType {
    /// Whether the type asks for numbers rather than text. `namePhonePad` does
    /// not count: it opens on letters and takes a name as readily as a number.
    var isNumeric: Bool {
        switch self {
        case .numberPad, .decimalPad, .numbersAndPunctuation, .asciiCapableNumberPad, .phonePad: true
        default: false
        }
    }
}
