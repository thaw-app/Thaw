//
//  DisplaySettingsManagerSpacingGateTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@MainActor
@Suite("Display settings manager spacing gate", .serialized)
struct DisplaySettingsManagerSpacingGateTests {
    // MARK: - Predicate

    @Test("Matching display UUIDs skip the spacing apply")
    func predicateSkipsWhenUUIDsMatch() {
        #expect(DisplaySettingsManager.shouldSkipSpacingApply(
            currentActiveDisplayUUID: "UUID-A",
            lastAppliedActiveDisplayUUID: "UUID-A"
        ))
    }

    @Test("Differing display UUIDs do not skip the spacing apply")
    func predicateDoesNotSkipWhenUUIDsDiffer() {
        #expect(!DisplaySettingsManager.shouldSkipSpacingApply(
            currentActiveDisplayUUID: "UUID-B",
            lastAppliedActiveDisplayUUID: "UUID-A"
        ))
    }

    @Test("The first apply is never skipped")
    func predicateDoesNotSkipOnFirstApply() {
        #expect(!DisplaySettingsManager.shouldSkipSpacingApply(
            currentActiveDisplayUUID: "UUID-A",
            lastAppliedActiveDisplayUUID: nil
        ))
    }

    @Test("A nil current UUID skips the spacing apply (#1180)")
    func predicateSkipsWhenCurrentBecomesNil() {
        #expect(DisplaySettingsManager.shouldSkipSpacingApply(
            currentActiveDisplayUUID: nil,
            lastAppliedActiveDisplayUUID: "UUID-A"
        ))
    }

    @Test("Two nil UUIDs skip the spacing apply")
    func predicateSkipsWhenBothNil() {
        #expect(DisplaySettingsManager.shouldSkipSpacingApply(
            currentActiveDisplayUUID: nil,
            lastAppliedActiveDisplayUUID: nil
        ))
    }

    @Test("The predicate answers the same way on repeated calls")
    func predicateIsStableAcrossRepeatedCalls() {
        for _ in 0 ..< 10 {
            #expect(DisplaySettingsManager.shouldSkipSpacingApply(
                currentActiveDisplayUUID: "UUID-A",
                lastAppliedActiveDisplayUUID: "UUID-A"
            ))
        }
    }

    // MARK: - Field semantics

    @Test("A fresh manager has no last-applied display UUID")
    func freshManagerHasNilLastAppliedUUID() {
        let manager = DisplaySettingsManager()
        #expect(manager.lastAppliedActiveDisplayUUID == nil)
    }

    @Test("The seeded field drives the predicate")
    func seededFieldDrivesPredicate() {
        let manager = DisplaySettingsManager()
        manager.lastAppliedActiveDisplayUUID = "UUID-A"

        #expect(DisplaySettingsManager.shouldSkipSpacingApply(
            currentActiveDisplayUUID: "UUID-A",
            lastAppliedActiveDisplayUUID: manager.lastAppliedActiveDisplayUUID
        ))
        #expect(!DisplaySettingsManager.shouldSkipSpacingApply(
            currentActiveDisplayUUID: "UUID-B",
            lastAppliedActiveDisplayUUID: manager.lastAppliedActiveDisplayUUID
        ))
    }

    // MARK: - Display changes

    @Test("A display change never relaunches apps (#2017)")
    func displayChangeOnlyWritesSpacing() {
        #expect(!DisplaySettingsManager.spacingApplyRelaunchesApps(reason: DisplaySettingsManager.displayChangeReason))
    }

    @Test("A spacing edit still relaunches apps")
    func spacingEditRelaunchesApps() {
        #expect(DisplaySettingsManager.spacingApplyRelaunchesApps(reason: "configurationsChanged"))
    }

    // MARK: - Relaunch confirmation

    @Test("An automatic apply that relaunches asks first")
    func automaticRelaunchNeedsConfirmation() {
        #expect(DisplaySettingsManager.needsSpacingRelaunchConfirmation(
            isUserInitiated: false,
            confirmationsEnabled: true,
            willRelaunch: true
        ))
    }

    @Test("A Displays pane commit is not asked about twice")
    func userCommitSkipsConfirmation() {
        #expect(!DisplaySettingsManager.needsSpacingRelaunchConfirmation(
            isUserInitiated: true,
            confirmationsEnabled: true,
            willRelaunch: true
        ))
    }

    @Test("Turning confirmations off applies without asking")
    func disabledConfirmationsSkipPrompt() {
        #expect(!DisplaySettingsManager.needsSpacingRelaunchConfirmation(
            isUserInitiated: false,
            confirmationsEnabled: false,
            willRelaunch: true
        ))
    }

    @Test("An apply that relaunches nothing never asks")
    func noRelaunchSkipsPrompt() {
        #expect(!DisplaySettingsManager.needsSpacingRelaunchConfirmation(
            isUserInitiated: false,
            confirmationsEnabled: true,
            willRelaunch: false
        ))
    }

    @Test("Don't ask again on Apply turns confirmations off")
    func suppressedApplyDisablesConfirmations() throws {
        try withScratchDefaults { _ in
            let manager = DisplaySettingsManager()
            manager.rememberSpacingRelaunchAnswer(approved: true)

            #expect(!manager.confirmSpacingRelaunch)
            #expect(manager.spacingApplyMode == .relaunchApps)
        }
    }

    @Test("Don't ask again on Cancel stops relaunching, so the prompt stays away")
    func suppressedCancelStopsRelaunching() throws {
        try withScratchDefaults { _ in
            let manager = DisplaySettingsManager()
            manager.rememberSpacingRelaunchAnswer(approved: false)

            #expect(manager.spacingApplyMode == .writeOnly)
            #expect(manager.confirmSpacingRelaunch, "a decline must never allow an unasked relaunch")
            #expect(DisplaySettingsManager().spacingApplyMode == .writeOnly, "the choice must survive a relaunch")
        }
    }

    @Test("A user spacing change is flagged only while it runs")
    func userSpacingChangeFlagIsScoped() {
        let manager = DisplaySettingsManager()
        var flaggedInside = false
        manager.performUserSpacingChange {
            flaggedInside = manager.isCommittingUserSpacingChange
        }
        #expect(flaggedInside)
        #expect(!manager.isCommittingUserSpacingChange)
    }

    @Test("A suspended spacing reaction is flagged only while it runs")
    func spacingReactionSuspensionIsScoped() {
        let manager = DisplaySettingsManager()
        var flaggedInside = false
        manager.withSpacingReactionSuspended {
            flaggedInside = manager.isSpacingReactionSuspended
        }
        #expect(flaggedInside)
        #expect(!manager.isSpacingReactionSuspended)
    }
}
