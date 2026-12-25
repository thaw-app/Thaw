//
//  ControlItemRepublishTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// The budget that keeps a status-item re-register bounded, and the
/// tag-to-section mapping that finds the item to re-register.
struct ControlItemRepublishTests {
    /// A host rejecting every registered window is a fault re-registering cannot fix, so the budget
    /// runs out instead of churning the bar. It re-arms after the cooldown rather than latching off.
    @Test(
        "The budget allows two attempts, then one fresh cycle per cooldown",
        arguments: [
            (0, nil, .republish(attempt: 1)),
            (1, nil, .republish(attempt: 2)),
            // Without a last attempt the cooldown cannot be evaluated, so the budget stays spent.
            (2, nil, .exhausted),
            (5, nil, .exhausted),
            (2, .seconds(59), .exhausted),
            (2, .seconds(60), .republish(attempt: 1)),
            // The re-arm starts a fresh cycle, not a continuation of the spent one.
            (5, .seconds(300), .republish(attempt: 1)),
        ] as [(Int, Duration?, ControlItem.RepublishDecision)]
    )
    func republishBudget(priorCount: Int, elapsed: Duration?, expected: ControlItem.RepublishDecision) {
        #expect(ControlItem.republishDecision(priorCount: priorCount, elapsedSinceLastAttempt: elapsed) == expected)
    }

    @Test("A custom ceiling and cooldown are honored")
    func customBudget() {
        #expect(ControlItem.republishDecision(priorCount: 2, ceiling: 3) == .republish(attempt: 3))
        #expect(ControlItem.republishDecision(priorCount: 3, ceiling: 3) == .exhausted)
        #expect(ControlItem.republishDecision(priorCount: 2, elapsedSinceLastAttempt: .seconds(5), rearmCooldown: .seconds(5)) == .republish(attempt: 1))
        #expect(ControlItem.republishDecision(priorCount: 2, elapsedSinceLastAttempt: .seconds(4), rearmCooldown: .seconds(5)) == .exhausted)
    }

    /// Only a switch read as off is a denial; an unreadable list must keep
    /// the re-register alive, since nothing says it cannot work.
    @Test("Only a switch read as off counts as a denial", arguments: [[], [CGRect(x: 0, y: 0, width: 20, height: 24)]])
    func placementBlockFollowsSwitch(overflowArrowFrames: [CGRect]) {
        #expect(ControlItem.placementBlock(systemAllowsThaw: false, overflowArrowFrames: overflowArrowFrames) == .deniedBySystem)
    }

    /// The reporter of #1766 had the switch on and macOS's overflow arrow showing.
    @Test("An allowed icon with no place on a full bar is blamed on the bar", arguments: [true, nil])
    func placementBlockNamesFullBar(systemAllowsThaw: Bool?) {
        let arrow = [CGRect(x: 0, y: 0, width: 20, height: 24)]
        #expect(ControlItem.placementBlock(systemAllowsThaw: systemAllowsThaw, overflowArrowFrames: arrow) == .menuBarFull)
        #expect(ControlItem.placementBlock(systemAllowsThaw: systemAllowsThaw, overflowArrowFrames: []) == .unknown)
    }

    /// The reporter of #1699 had Thaw in the home folder's Applications, and the ladder never gave up.
    @Test("A copy outside /Applications is named as the cause unless macOS has Thaw switched off")
    func folderIsNamedBeforeTheLadderIsSpent() {
        #expect(!ControlItem.isOutsideApplications(URL(filePath: "/Applications/Thaw.app")))
        #expect(ControlItem.isOutsideApplications(URL(filePath: "/Users/someone/Applications/Thaw.app")))
        #expect(ControlItem.blockToShow(nil, runsOutsideApplications: true) == .outsideApplications)
        #expect(ControlItem.blockToShow(.menuBarFull, runsOutsideApplications: true) == .outsideApplications)
        #expect(ControlItem.blockToShow(.deniedBySystem, runsOutsideApplications: true) == .deniedBySystem)
        #expect(ControlItem.blockToShow(.menuBarFull, runsOutsideApplications: false) == .menuBarFull)
    }

    @Test("Control item tags map to their sections")
    func controlTagsMapToSections() {
        #expect(MoveTargeting.controlItemSectionName(for: .visibleControlItem) == .visible)
        #expect(MoveTargeting.controlItemSectionName(for: .hiddenControlItem) == .hidden)
        #expect(MoveTargeting.controlItemSectionName(for: .alwaysHiddenControlItem) == .alwaysHidden)
    }

    /// Only Thaw's own items can be re-registered; anything else must fall
    /// through to the ordinary move recovery.
    @Test("Foreign tags do not map to a section")
    func foreignTagsDoNotMap() {
        #expect(MoveTargeting.controlItemSectionName(for: .audioVideoModule) == nil)
    }

    /// Escalate by cost: position refresh, visibility toggle, then full status-item registration.
    @Test("Off-band recovery escalates cheapest rung first")
    func offBandLadderOrder() {
        #expect(ControlItem.offBandRecoveryAction(takenInCycle: 0, cycle: 0) == .nudge)
        #expect(ControlItem.offBandRecoveryAction(takenInCycle: 1, cycle: 0) == .toggleVisibility)
        #expect(ControlItem.offBandRecoveryAction(takenInCycle: 2, cycle: 0) == .republishStatusItem)
    }

    /// A fresh cycle after a re-register starts back at the cheapest rung.
    @Test("Ladder restarts at the nudge in a new cycle")
    func ladderRestartsPerCycle() {
        #expect(ControlItem.offBandRecoveryAction(takenInCycle: 0, cycle: 1) == .nudge)
        #expect(ControlItem.offBandRecoveryAction(takenInCycle: 2, cycle: 1) == .republishStatusItem)
    }

    /// Two full cycles is the session budget: beyond that the host is
    /// rejecting every placement and more attempts would only churn the bar.
    @Test("Ladder exhausts at the cycle ceiling")
    func ladderExhausts() {
        #expect(ControlItem.offBandRecoveryAction(takenInCycle: 0, cycle: 2) == .exhausted)
        #expect(ControlItem.offBandRecoveryAction(takenInCycle: 2, cycle: 5) == .exhausted)
    }

    /// A 1920×1080 main display with a 1728×1117 display to its left, in
    /// AppKit coordinates.
    private static let screens = [
        CGRect(x: 0, y: 0, width: 1920, height: 1080),
        CGRect(x: -1728, y: -37, width: 1728, height: 1117),
    ]

    /// Every real frame on a display left of the main one has a negative x;
    /// reading that as off-band runs the recovery ladder on a seated item.
    @Test("A seat on a display left of the main one is not off-band")
    @MainActor
    func leftDisplaySeatIsNotOffBand() {
        let seat = CGRect(x: -588, y: 1047, width: 1, height: 33)
        #expect(!ControlItem.isDegenerateMenuBarFrame(seat, screenFrames: Self.screens))
    }

    @Test("An added item with no window counts as off-band")
    @MainActor
    func missingWindowIsOffBand() {
        // escalateIfStillOffBand stands a missing window in as an empty frame.
        #expect(ControlItem.isDegenerateMenuBarFrame(.zero, screenFrames: Self.screens))
    }

    @Test("Parked, empty, and off-screen frames are off-band")
    @MainActor
    func offBandFrames() {
        // The leading-edge sentinel sits inside the left display here, so it needs its own check.
        #expect(ControlItem.isDegenerateMenuBarFrame(CGRect(x: -1, y: 1047, width: 1, height: 33), screenFrames: Self.screens))
        #expect(ControlItem.isDegenerateMenuBarFrame(CGRect(x: 0, y: 0, width: 1, height: 0), screenFrames: Self.screens))
        #expect(ControlItem.isDegenerateMenuBarFrame(CGRect(x: -2000, y: 1047, width: 24, height: 33), screenFrames: Self.screens))
        #expect(!ControlItem.isDegenerateMenuBarFrame(CGRect(x: 1130, y: 1050, width: 24, height: 30), screenFrames: Self.screens))
    }
}
