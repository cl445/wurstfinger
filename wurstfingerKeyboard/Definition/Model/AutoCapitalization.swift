//
//  AutoCapitalization.swift
//  wurstfingerKeyboard
//
//  Sentence punctuation: what ends a sentence (auto-capitalization) and what
//  a keyboard inserts to end one (the double-space shortcut).
//

import Foundation

enum AutoCapitalization {
    /// Punctuation that ends a sentence and triggers capitalization after space/newline.
    static let sentenceEnders: Set<Character> = [
        ".", "!", "?", // Standard Western punctuation
        "…", // Ellipsis
        "。", "！", "？", // CJK punctuation
        "।", // Devanagari danda
        "۔", // Arabic full stop (Urdu)
    ]

    /// Sentence enders of a single language, keyed by language code. Greek writes
    /// its question mark as `;`. U+037E needs no entry: `Character` compares by
    /// canonical equivalence, which makes the two equal.
    static let localSentenceEnders: [String: Set<Character>] = [
        "el": [";"],
    ]

    /// CJK sentence-ending punctuation. CJK text has no inter-sentence spaces,
    /// so these trigger capitalization even without trailing whitespace.
    static let cjkSentenceEnders: Set<Character> = [
        "。", "！", "？",
    ]

    /// Punctuation that opens a sentence and triggers immediate capitalization.
    static let sentenceOpeners: Set<Character> = [
        "¿", "¡", // Spanish inverted punctuation
    ]

    /// Sentence terminator for the scripts that write the Western full stop.
    static let defaultSentenceTerminator = ". "

    /// Sentence terminators that differ from `defaultSentenceTerminator`, keyed
    /// by language code. Each carries the trailing space its script writes
    /// after the mark — the full-width CJK stop takes none.
    ///
    /// Keyed by language rather than script on purpose: Arabic, Persian and
    /// Urdu all write the Arabic script, but only Urdu ends a sentence with
    /// `"۔"`; the other two use the Western full stop and fall through to the
    /// default.
    static let sentenceTerminators: [String: String] = [
        "hi": "। ", // Devanagari danda
        "ja": "。", // Ideographic full stop, written without a following space
        "ur": "۔ ", // Arabic full stop
    ]

    /// The text a keyboard for `locale` inserts to end a sentence: the mark
    /// plus the trailing space its script writes after it.
    static func sentenceTerminator(for locale: Locale) -> String {
        guard let language = locale.language.languageCode?.identifier else {
            return defaultSentenceTerminator
        }
        return sentenceTerminators[language] ?? defaultSentenceTerminator
    }

    /// Opening marks for each mark that can close a quotation. Several per mark
    /// where languages disagree: `»` closes `«` in French, but `»` in Finnish.
    private static let quotationOpeners: [Character: Set<Character>] = [
        "\"": ["\""], "'": ["'"],
        "”": ["“", "”", "„"], "“": ["„"], "’": ["‘", "’", "‚"], "‘": ["‚"],
        "»": ["«", "»"], "«": ["»"], "›": ["‹", "›"], "‹": ["›"],
        "」": ["「"], "』": ["『"],
    ]

    private static let bracketOpeners: [Character: Set<Character>] = [
        ")": ["("], "]": ["["], "}": ["{"], "）": ["（"],
    ]

    /// Determines if the next character should be capitalized based on context.
    /// Returns true at the start of text or after sentence-ending punctuation
    /// followed by whitespace, with or without closing quotes and brackets in
    /// between. `locale` adds the enders only that language uses.
    static func shouldCapitalize(context: String?, locale: Locale? = nil) -> Bool {
        // At start of text field
        guard let context else { return true }

        // Only whitespace (or nothing) means start of input
        var text = trimmingTrailingWhitespace(context[...])
        guard !text.isEmpty else { return true }
        let isFollowedByWhitespace = text.endIndex != context.endIndex

        var innermostClosingMark: Character?
        while let last = text.last, quotationOpeners[last] != nil || bracketOpeners[last] != nil {
            innermostClosingMark = last
            text.removeLast()
            // French sets a space inside its guillemets: « Stop. »
            if last == "»" || last == "›" {
                text = trimmingTrailingWhitespace(text)
            }
        }

        // A Western ender only triggers when actually followed by whitespace,
        // so "e.g" does not capitalize the "g" (the ender has no trailing
        // space) while "Hello. " does. CJK enders need no space.
        guard let ender = text.last, isSentenceEnder(ender, locale: locale),
              isFollowedByWhitespace || cjkSentenceEnders.contains(ender)
        else { return false }

        guard let innermostClosingMark else { return true }
        switch ender {
        case ".": return isSentence(text.dropLast(), closedBy: innermostClosingMark)
        case "…": return false
        default: return true
        }
    }

    private static func isSentenceEnder(_ character: Character, locale: Locale?) -> Bool {
        if sentenceEnders.contains(character) { return true }
        guard let language = locale?.language.languageCode?.identifier else { return false }
        return localSentenceEnders[language]?.contains(character) == true
    }

    private static func trimmingTrailingWhitespace(_ text: Substring) -> Substring {
        var trimmed = text
        while trimmed.last?.isWhitespace == true {
            trimmed.removeLast()
        }
        return trimmed
    }

    /// Whether the text between a closing mark and its opening one reads as a
    /// sentence, so that the period in front of the closing mark ends it. An
    /// abbreviation there — (e.g.), (usw.), "U.S." — or the last dot of an
    /// ellipsis does not. In brackets a single word is taken for an
    /// abbreviation too: (Jan.), (Inc.). In doubt the answer is no, which costs
    /// a missing capital rather than a wrong one.
    ///
    /// - Parameters:
    ///   - text: Everything before the period.
    ///   - closingMark: The mark directly after the period.
    private static func isSentence(_ text: Substring, closedBy closingMark: Character) -> Bool {
        let isBracket = bracketOpeners[closingMark] != nil
        let openers = bracketOpeners[closingMark] ?? quotationOpeners[closingMark] ?? []
        // Preceded by a letter it is an apostrophe, not an opening mark.
        let opening = text.indices.last { index in
            openers.contains(text[index])
                && (index == text.startIndex || !text[text.index(before: index)].isLetter)
        }
        // The host may cut the context off before the opening quote.
        guard opening != nil || !isBracket else { return false }
        let enclosed = opening.map { text[text.index(after: $0)...] } ?? text

        let words = enclosed.split(whereSeparator: \.isWhitespace)
        guard let lastWord = words.last, words.count > 1 || !isBracket else { return false }
        return enclosed.first(where: \.isLetter)?.isUppercase == true
            && !lastWord.contains(".")
            && lastWord.count(where: { $0.isLetter || $0.isNumber }) > 1
    }

    /// Whether the cursor stands where a new word begins: at the start of the
    /// text or behind whitespace. For fields that capitalize every word.
    static func isAtWordStart(context: String?) -> Bool {
        context?.last?.isWhitespace ?? true
    }

    /// Determines if the next character should be capitalized immediately (without space).
    /// This is used for Spanish inverted punctuation (¿ and ¡).
    static func shouldCapitalizeImmediately(after character: String) -> Bool {
        // Only check single characters
        guard let char = character.first, character.count == 1 else { return false }
        return sentenceOpeners.contains(char)
    }
}
