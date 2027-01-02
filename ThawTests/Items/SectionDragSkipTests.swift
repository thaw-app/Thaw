//
//  SectionDragSkipTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@MainActor
@Suite("Section drag skip")
struct SectionDragSkipTests {
    private typealias Inputs = SectionDragSkip.Inputs

    private static func reason(_ inputs: Inputs) -> SectionDragSkip.Reason? {
        SectionDragSkip.firstReason(for: inputs)?.reason
    }

    // MARK: Each check alone

    @Test("A move that trips nothing goes ahead")
    func nothingFires() {
        #expect(SectionDragSkip.firstReason(for: Inputs()) == nil)
        #expect(SectionDragSkip.firstReason(for: Inputs(isUserInitiated: true)) == nil)
    }

    @Test("Each check skips for its own reason")
    func eachCheckAlone() {
        #expect(Self.reason(Inputs(isParked: true)) == .parked)
        #expect(Self.reason(Inputs(breakerTripped: true)) == .circuitBreaker)
        #expect(Self.reason(Inputs(hidingUnsupported: true)) == .hidingUnsupported)
        #expect(Self.reason(Inputs(agentOwned: true)) == .agentOwned)
        #expect(Self.reason(Inputs(backingOff: true)) == .recentlyFailed)
    }

    @Test("A user pass is exempt from the breaker, but not from the hiding-unsupported check or the backoff")
    func userPassExemptions() {
        #expect(Self.reason(Inputs(isUserInitiated: true, breakerTripped: true)) == nil)
        #expect(Self.reason(Inputs(isUserInitiated: true, hidingUnsupported: true)) == .hidingUnsupported)
        #expect(Self.reason(Inputs(isUserInitiated: true, backingOff: true)) == .recentlyFailed)
    }

    // MARK: Order

    @Test("When several checks fire the earliest in the list wins")
    func earliestWins() {
        // Each step turns on one more check, from the last in the order to the first.
        var inputs = Inputs(backingOff: true)
        #expect(Self.reason(inputs) == .recentlyFailed)
        inputs.agentOwned = true
        #expect(Self.reason(inputs) == .agentOwned)
        inputs.hidingUnsupported = true
        #expect(Self.reason(inputs) == .hidingUnsupported)
        inputs.breakerTripped = true
        #expect(Self.reason(inputs) == .circuitBreaker)
        inputs.isParked = true
        #expect(Self.reason(inputs) == .parked)
    }

    @Test("The breaker's exemption lets the next check in the order answer")
    func exemptBreakerFallsThrough() {
        let inputs = Inputs(
            isUserInitiated: true, breakerTripped: true, hidingUnsupported: true, agentOwned: true, backingOff: true
        )
        #expect(Self.reason(inputs) == .hidingUnsupported)
    }

    @Test("A parked item ends the loop; every other skip only skips its own move")
    func onlyParkedEndsTheLoop() {
        let parked = Inputs(isParked: true, breakerTripped: true, hidingUnsupported: true, agentOwned: true, backingOff: true)
        #expect(SectionDragSkip.firstReason(for: parked)?.endsMoveLoop == true)
        for inputs in [Inputs(breakerTripped: true), Inputs(hidingUnsupported: true), Inputs(agentOwned: true), Inputs(backingOff: true)] {
            #expect(SectionDragSkip.firstReason(for: inputs)?.endsMoveLoop == false)
        }
    }
}
