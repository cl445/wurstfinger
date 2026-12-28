//
//  OnboardingSetupNeededTests.swift
//  wurstfingerTests
//

import Testing
@testable import WurstfingerApp

struct OnboardingSetupNeededTests {
    @Test func setupIsNeededWithoutAnySign() {
        #expect(OnboardingProgress.isSetupNeeded(isMarkedInstalled: false, fullAccessStatus: .probablyOff))
    }

    @Test func theUsersTickEndsTheSetup() {
        #expect(!OnboardingProgress.isSetupNeeded(isMarkedInstalled: true, fullAccessStatus: .probablyOff))
    }

    @Test(arguments: [FullAccessStatus.confirmed, .unconfirmed])
    func aReportFromTheKeyboardEndsTheSetup(status: FullAccessStatus) {
        #expect(!OnboardingProgress.isSetupNeeded(isMarkedInstalled: false, fullAccessStatus: status))
    }
}
