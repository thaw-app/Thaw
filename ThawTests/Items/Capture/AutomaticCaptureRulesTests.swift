//
//  AutomaticCaptureRulesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("Automatic capture rules")
struct AutomaticCaptureRulesTests {
    private typealias Rules = AutomaticCaptureRules
    private typealias Conditions = AutomaticCaptureRules.Conditions

    @Test("A pass starts once the setting is on, a picture is missing and the Mac is left alone")
    func startsWhenNothingHolds() {
        #expect(Rules.hold(for: Conditions()) == nil)
        #expect(Rules.hold(for: Conditions(secondsSinceInput: Rules.quietInterval)) == nil)
    }

    @Test("Each obstacle holds the pass", arguments: [
        (Conditions(isEnabled: false), Rules.Hold.off),
        (Conditions(usesAppIcons: true), .appIcons),
        (Conditions(mayReveal: false), .noScreenRecording),
        (Conditions(hasUntriedItems: false), .nothingToCapture),
        (Conditions(displaysAwake: false), .displaysAsleep),
        (Conditions(isCaptureRunning: true), .captureRunning),
        (Conditions(isScreenLocked: true), .screenLocked),
        (Conditions(isPanelOpen: true), .panelOpen),
        (Conditions(isZenModeActive: true), .zenMode),
        (Conditions(isMenuBarHidden: true), .menuBarHidden),
        (Conditions(isMenuBarFull: true), .menuBarFull),
        (Conditions(untilEarliestPass: .seconds(1)), .tooSoon),
        (Conditions(secondsSinceInput: Rules.quietInterval - 1), .inUse),
    ])
    func holds(conditions: AutomaticCaptureRules.Conditions, hold: AutomaticCaptureRules.Hold) {
        #expect(Rules.hold(for: conditions) == hold)
    }

    @Test("A hold that only a setting or the items can lift comes before one that time lifts")
    func standingHoldsComeFirst() {
        let busy = Conditions(isEnabled: false, isScreenLocked: true, secondsSinceInput: 0)
        #expect(Rules.hold(for: busy) == .off)
        #expect(!Rules.Hold.off.liftsWithTime && !Rules.Hold.nothingToCapture.liftsWithTime)
        #expect(Rules.Hold.inUse.liftsWithTime && Rules.Hold.panelOpen.liftsWithTime)
    }

    @Test("Only input that arrived after the pass began ends it")
    func inputInterrupts() {
        #expect(!Rules.inputInterrupts(secondsSinceInput: 31, secondsSinceStart: 1))
        #expect(Rules.inputInterrupts(secondsSinceInput: 0.2, secondsSinceStart: 1))
    }
}
