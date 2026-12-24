//
//  TelexSyllable.swift
//  Wurstfinger
//

import Foundation

/// The vowel group before the cursor, its optional final consonants, and one
/// tone. Rebuilt from visible text on each key, so a cursor move or backspace
/// cannot leave a pending tone attached to the wrong word.
private struct TelexSyllable {
    private static let onsets: Set<String> = [
        "", "b", "c", "ch", "d", "đ", "g", "gh", "h", "k", "kh", "l", "m", "n", "ng", "ngh", "nh",
        "p", "ph", "q", "r", "s", "t", "th", "tr", "v", "x",
    ]
    private static let codas: Set<String> = ["", "c", "ch", "m", "n", "ng", "nh", "p", "t"]
    private static let shapedVowels: Set<String> = ["ă", "â", "ê", "ô", "ơ", "ư"]

    /// What `w` makes of a whole nucleus, keyed by its letters without hooks
    /// and circumflexes. A nucleus missing here has no hooked spelling.
    private static let hookedNuclei: [String: String] = [
        "a": "ă", "o": "ơ", "u": "ư", "oa": "oă", "oi": "ơi", "ua": "ưa", "ui": "ưi", "uo": "ươ", "uu": "ưu",
        "uoi": "ươi", "uou": "ươu",
    ]
    /// Final consonants a hooked nucleus can precede, checked when `w` is
    /// typed behind them: `hoangw` is `hoăng`, but `runw` has no hooked form.
    private static let hookedCodas: [String: Set<String>] = [
        "ă": ["c", "m", "n", "ng", "p", "t"], "oă": ["c", "m", "n", "ng", "p", "t"],
        "ơ": ["m", "n", "p", "t"], "ư": ["c", "m", "ng", "t"], "ươ": ["c", "m", "n", "ng", "p", "t"],
    ]
    /// After these onsets an open `uo` hooks only its o: `thuở`, `huơ`, `khuơ`.
    private static let openUoOnsets: Set<String> = ["h", "kh", "th"]
    /// Onsets that can precede `ư`, including `gi`, whose i is no nucleus.
    static let hornOnsets = onsets.subtracting(["gh", "k", "ngh", "q"]).union(["gi"])

    let onset: String
    var vowels: [String]
    var coda: String
    var tone: String?

    init?(_ word: [String]) {
        let bases = word.map { ComposeEngine.telexToneReverseMap[$0]?.base ?? $0 }
        func isVowel(_ letter: String) -> Bool {
            ComposeEngine.vietnameseBaseVowels.contains(letter.lowercased())
        }
        guard let first = bases.firstIndex(where: isVowel) else { return nil }
        let group = bases[first...].prefix(while: isVowel)
        onset = bases[..<first].joined().lowercased()
        vowels = Array(group)
        coda = bases[group.endIndex...].joined()
        let tones = word[group.indices].compactMap { ComposeEngine.telexToneReverseMap[$0]?.trigger }
        guard Self.onsets.contains(onset), Self.codas.contains(coda.lowercased()), tones.count <= 1 else { return nil }
        tone = tones.first
    }

    /// In `quá` and `già`, u/i belong to the initial consonant. The i in `gìn`
    /// is different: without another vowel it carries the tone itself.
    private var nucleus: ArraySlice<String> {
        let initial = onset + vowels[0].lowercased()
        return vowels.dropFirst(vowels.count > 1 && (initial == "qu" || initial == "gi") ? 1 : 0)
    }

    private var toneIndex: Int? {
        let group = nucleus
        guard (1 ... 3).contains(group.count) else { return nil }
        if let shaped = group.lastIndex(where: { Self.shapedVowels.contains($0.lowercased()) }) { return shaped }
        // Traditional open oa/oe/uy (hòa, khỏe, thủy); a coda moves the tone
        // onto the second vowel (hoàn). Three-vowel groups use the middle.
        return group.startIndex + (group.count == 3 || (group.count == 2 && !coda.isEmpty) ? 1 : 0)
    }

    /// Returns the new vowel group + coda (not the unchanged onset).
    mutating func typing(_ key: String) -> String? {
        let lower = key.lowercased()
        var literal = ""
        if ComposeEngine.telexToneMap[lower] != nil {
            if tone == lower { literal = key }
            tone = literal.isEmpty ? lower : nil
        } else if lower == "z" {
            guard tone != nil else { return nil }
            tone = nil
        } else if lower == "w" {
            guard let escaped = applyHook(key) else { return nil }
            literal = escaped
        } else {
            guard coda.isEmpty else { return nil }
            if let escaped = applyCircumflex(key) {
                literal = escaped
            } else if ComposeEngine.vietnameseBaseVowels.contains(lower) {
                vowels.append(key)
            } else if Self.codas.contains(lower) {
                coda = key
            } else {
                return nil
            }
            completeHorns()
        }

        guard let index = toneIndex else { return nil }
        if let tone, let toned = ComposeEngine.composeTelex(previous: vowels[index], trigger: tone) { vowels[index] = toned }
        return vowels.joined() + coda + literal
    }

    /// Work on untoned vowels so `ees` and `ese` agree. On undo, keep the
    /// literal key separate: it belongs after any restored tone.
    private mutating func applyCircumflex(_ key: String) -> String? {
        let end = vowels.count - 1
        guard let result = ComposeEngine.composeTelex(previous: vowels[end], trigger: key), let first = result.first else { return nil }
        vowels[end] = String(first)
        return String(result.dropFirst())
    }

    /// Hooks the whole nucleus, or restores its plain letters if it already is
    /// hooked. Returns the literal text to type after it, or nil when `w`
    /// cannot shape this syllable.
    private mutating func applyHook(_ key: String) -> String? {
        let current = nucleus.joined().lowercased()
        let plain = nucleus.map { ComposeEngine.telexVowelReverseMap[$0.lowercased()]?.base ?? $0.lowercased() }.joined()
        if onset == "g", plain == "i", tone != nil, coda.isEmpty {
            // The i of a toned `gì` turns into part of the onset: giữ.
            vowels.append(key == "w" ? "ư" : "Ư")
            return ""
        }
        guard var hooked = Self.hookedNuclei[plain] else { return nil }
        if coda.isEmpty {
            if plain == "uo", Self.openUoOnsets.contains(onset) { hooked = "uơ" }
        } else if Self.hookedCodas[hooked]?.contains(coda.lowercased()) != true {
            return nil
        }
        let isUndo = current == hooked
        replaceNucleus(with: isUndo ? plain : hooked)
        return isUndo ? key : ""
    }

    /// `ưo` and `uơ` are complete only in an open syllable. A final consonant
    /// or third vowel needs both horns: đương, người, thương.
    private mutating func completeHorns() {
        let letters = nucleus.map { $0.lowercased() }
        guard ["ưo", "uơ"].contains(letters.prefix(2).joined()),
              letters.count == 2 ? !coda.isEmpty : ["i", "u"].contains(letters[2])
        else { return }
        replaceNucleus(with: "ươ" + letters.dropFirst(2).joined())
    }

    /// Swaps in lowercase letters one for one, keeping the case typed.
    private mutating func replaceNucleus(with letters: String) {
        for (index, letter) in zip(nucleus.indices, letters) {
            let isUppercase = vowels[index] != vowels[index].lowercased()
            vowels[index] = isUppercase ? letter.uppercased() : String(letter)
        }
    }
}

extension ComposeEngine {
    /// Return only the suffix that actually changed. A Vietnamese syllable has
    /// at most three onset letters, three vowels and two final consonants. Read
    /// one extra grapheme to reject longer tokens instead of rewriting a tail.
    ///
    /// Outside a Vietnamese syllable only the last letter is composed. A valid
    /// syllable that `w` cannot shape stays as it is.
    static func composeTelexSyllable(context: String, trigger: String) -> (String, Int)? {
        let word = telexWord(before: context)
        let single = context.last.flatMap { composeTelex(previous: String($0), trigger: trigger) }.map { ($0, 1) }
        guard word.count <= 8, var syllable = TelexSyllable(word) else { return single }
        let original = word.dropFirst(syllable.onset.count)
        guard let replacement = syllable.typing(trigger) else { return trigger.lowercased() == "w" ? nil : single }
        let common = zip(original, replacement).prefix { $0 == String($1) }.count
        // An ordinary appended key with no tone to move is already handled by
        // the text input target. Do not generate spurious delete/insert events.
        guard common < original.count else { return nil }
        return (String(replacement.dropFirst(common)), original.count - common)
    }

    /// Whether `ư` can start a syllable's vowel here: at the beginning of a
    /// word or right after a compatible onset.
    static func canStartTelexHorn(after context: String) -> Bool {
        let word = telexWord(before: context).joined().lowercased()
        return word.isEmpty || TelexSyllable.hornOnsets.contains(word)
    }

    private static func telexWord(before context: String) -> [String] {
        context.suffix(9).reversed().prefix(while: \.isLetter).reversed().map(String.init)
    }
}
