//
//  ComposeDataIntegrityTests.swift
//  WurstfingerTests
//
//  Data-integrity checks for the compose rules: every rule is well-formed,
//  the engine resolves every rule consistently, and every compose trigger
//  used by a layout actually has rules.
//

import Foundation
import Testing
@testable import WurstfingerApp

struct ComposeDataIntegrityTests {
    private let rules = ComposeRuleSet.global.rules

    @Test func everyRuleIsWellFormed() {
        for (trigger, map) in rules {
            #expect(!trigger.isEmpty, "Empty compose trigger key")
            #expect(!map.isEmpty, "Trigger '\(trigger)' has no entries")
            for (previous, result) in map {
                #expect(!previous.isEmpty, "Trigger '\(trigger)' has an empty previous-character key")
                #expect(!result.isEmpty, "Rule \(trigger)+\(previous) → empty result")
                #expect(
                    result.count == 1,
                    "Rule \(trigger)+\(previous) → '\(result)' is not a single grapheme"
                )
            }
        }
    }

    @Test func engineResolvesEveryRuleConsistently() {
        for (trigger, map) in rules {
            for (previous, result) in map {
                #expect(
                    ComposeEngine.shared.compose(previous: previous, trigger: trigger) == result,
                    "Engine disagrees with data for \(trigger)+\(previous): expected '\(result)'"
                )
            }
        }
    }

    /// A vowel that composes in lowercase has to compose as a capital too, or
    /// the accent key commits its bare trigger at every sentence start.
    /// Pairs without a single-scalar capital (ΰ, ẗ, j́) are exempt.
    @Test func everyLowercaseRuleHasItsUppercaseCounterpart() {
        let locale = Locale(identifier: "en_US")
        func capital(of character: String) -> String? {
            let uppercased = character.keyboardUppercased(with: locale)
            guard uppercased != character, uppercased.unicodeScalars.count == 1 else { return nil }
            return uppercased
        }
        for (trigger, map) in rules {
            for (previous, result) in map {
                guard let capitalPrevious = capital(of: previous), let capitalResult = capital(of: result) else { continue }
                #expect(
                    map[capitalPrevious] == capitalResult,
                    "\(trigger)+\(previous) → \(result), but \(trigger)+\(capitalPrevious) does not give \(capitalResult)"
                )
            }
        }
    }

    @Test func everyLayoutComposeTriggerHasRules() {
        var triggers = Set<String>()
        for info in KeyboardRegistry.available {
            guard let def = KeyboardRegistry.load(id: info.id) else { continue }
            for (_, mode) in def.modes {
                for (_, key) in mode.keys {
                    for (_, binding) in key.bindings {
                        if case let .compose(trigger) = binding.action {
                            triggers.insert(trigger)
                        }
                        if case let .compose(trigger)? = binding.returnAction {
                            triggers.insert(trigger)
                        }
                    }
                }
            }
        }

        #expect(!triggers.isEmpty, "Expected layouts to use compose triggers")
        for trigger in triggers {
            #expect(
                rules[trigger] != nil,
                "Layout uses compose trigger '\(trigger)' but ComposeRuleSet.global has no rules for it"
            )
        }
    }
}
