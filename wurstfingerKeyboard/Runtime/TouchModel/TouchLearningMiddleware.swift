//
//  TouchLearningMiddleware.swift
//  Wurstfinger
//
//  Reports every user action in the ActionPipeline to the acceptance filter
//  (spec §4.1). The pipeline is the single chokepoint for user-initiated edits
//  (key taps and slides both call `pipeline.process`); compose/Telex internal
//  edits call the text target directly and bypass this — exactly as required.
//

import Foundation

struct TouchLearningMiddleware: ActionMiddleware {
    let onAction: (KeyAction) -> Void

    func process(_ context: ActionContext, next: (ActionContext) -> Void) {
        onAction(context.action)
        next(context)
    }
}
