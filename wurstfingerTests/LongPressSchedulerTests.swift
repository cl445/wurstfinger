//
//  LongPressSchedulerTests.swift
//  WurstfingerTests
//
//  Tests for the shared LongPressScheduler extracted from KeyGestureRecognizer
//  and SlideGestureHandler: the synchronous fire/consume core plus the
//  DispatchWorkItem timer wiring. `runFire` is synchronous so the guard path
//  is testable without a real 0.7 s timer.
//

import Foundation
import Testing
@testable import WurstfingerApp

@MainActor
@Suite(.serialized)
struct LongPressSchedulerTests {
    @Test func runFireWithPassingGuardConsumesTouch() {
        let scheduler = LongPressScheduler()
        scheduler.runFire { true }
        #expect(scheduler.consumedTouch)
        #expect(!scheduler.isScheduled)
    }

    @Test func runFireWithFailingGuardDoesNotConsume() {
        let scheduler = LongPressScheduler()
        scheduler.runFire { false }
        #expect(!scheduler.consumedTouch)
    }

    @Test func clearConsumedResetsFlag() {
        let scheduler = LongPressScheduler()
        scheduler.runFire { true }
        #expect(scheduler.consumedTouch)
        scheduler.clearConsumed()
        #expect(!scheduler.consumedTouch)
    }

    @Test func scheduleSetsIsScheduledAndCancelClearsIt() {
        let scheduler = LongPressScheduler()
        // Long delay so the timer never fires during the test — assert only on
        // the synchronous `isScheduled` bookkeeping.
        scheduler.schedule(after: 5) { true }
        #expect(scheduler.isScheduled)
        scheduler.cancel()
        #expect(!scheduler.isScheduled)
    }

    @Test func scheduledWorkItemFiresGuardAndConsumes() async {
        await confirmation { confirmed in
            let scheduler = LongPressScheduler()
            scheduler.schedule(after: 0.02) {
                confirmed()
                return true
            }
            try? await Task.sleep(for: .milliseconds(200))
            #expect(scheduler.consumedTouch)
            #expect(!scheduler.isScheduled)
        }
    }

    @Test func cancelledWorkItemNeverFiresItsGuard() async {
        await confirmation(expectedCount: 0) { fired in
            let scheduler = LongPressScheduler()
            scheduler.schedule(after: 0.02) {
                fired()
                return true
            }
            scheduler.cancel()
            try? await Task.sleep(for: .milliseconds(200))
            #expect(!scheduler.consumedTouch)
            #expect(!scheduler.isScheduled)
        }
    }

    /// Both halves matter: a teardown that only cancels the timer leaves the
    /// consumed flag set, and the next touch on the key produces no tap.
    @Test func abandonDropsTheArmedItemAndTheConsumedFlag() async {
        await confirmation(expectedCount: 0) { fired in
            let scheduler = LongPressScheduler()
            scheduler.runFire { true }
            #expect(scheduler.consumedTouch)
            scheduler.schedule(after: 0.02) {
                fired()
                return true
            }
            scheduler.abandon()
            try? await Task.sleep(for: .milliseconds(200))
            #expect(!scheduler.isScheduled)
            #expect(!scheduler.consumedTouch)
        }
    }

    @Test func repeatingItemFiresUntilItsGuardFails() async {
        let scheduler = LongPressScheduler()
        var fires = 0
        scheduler.scheduleRepeating(after: 0.01, every: 0.01) {
            fires += 1
            return fires < 4
        }
        try? await Task.sleep(for: .milliseconds(500))
        #expect(fires == 4)
        #expect(scheduler.consumedTouch)
        #expect(!scheduler.isScheduled)
    }

    @Test func cancelStopsARepeatThatIsAlreadyRunning() async {
        let scheduler = LongPressScheduler()
        var fires = 0
        scheduler.scheduleRepeating(after: 0.01, every: 0.01) {
            fires += 1
            return true
        }
        try? await Task.sleep(for: .milliseconds(200))
        scheduler.cancel()
        let firesAtCancel = fires
        #expect(firesAtCancel > 1)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(fires == firesAtCancel)
        // The release still has to see that the hold owned this touch.
        #expect(scheduler.consumedTouch)
    }

    @Test func repeatingItemWithFailingGuardLeavesTheTouchAlone() async {
        let scheduler = LongPressScheduler()
        scheduler.scheduleRepeating(after: 0.01, every: 0.01) { false }
        try? await Task.sleep(for: .milliseconds(200))
        #expect(!scheduler.consumedTouch)
        #expect(!scheduler.isScheduled)
    }

    @Test func repeatAbandonedFromItsOwnFireStaysAbandoned() async {
        let scheduler = LongPressScheduler()
        var fires = 0
        scheduler.scheduleRepeating(after: 0.01, every: 0.01) {
            fires += 1
            scheduler.abandon()
            return true
        }
        try? await Task.sleep(for: .milliseconds(200))
        #expect(fires == 1)
        #expect(!scheduler.consumedTouch)
        #expect(!scheduler.isScheduled)
    }

    @Test func rescheduleCancelsThePreviouslyArmedItem() async {
        await confirmation(expectedCount: 0) { superseded in
            await confirmation { fired in
                let scheduler = LongPressScheduler()
                scheduler.schedule(after: 0.02) {
                    superseded()
                    return true
                }
                scheduler.schedule(after: 0.05) {
                    fired()
                    return true
                }
                try? await Task.sleep(for: .milliseconds(300))
                #expect(scheduler.consumedTouch)
            }
        }
    }
}
