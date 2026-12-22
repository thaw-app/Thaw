//
//  PermissionPollingBudgetTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// Characterization for the ungranted-poll budget on Permission: a
/// permission the user has declined must stop waking on a timer after a
/// bounded run of "no" answers, a grant on any tick must stop the poll for
/// good, and a poll spent to its budget must re-arm only through
/// Permission.resumePollingIfNeeded(), never on its own. The first
/// check runs inside configureCancellables, before the subscription
/// exists, so the budget accounting below always starts one tick in.
@Suite("Permission ungranted-poll budget")
@MainActor
struct PermissionPollingBudgetTests {
    @Test("a granted permission never arms the poll")
    func grantedNeverPolls() {
        let probe = PermissionProbe()
        probe.granted = true
        let permission = makePermission(probe: probe, budget: 10)
        #expect(permission.hasPermission)
        #expect(!permission.isPolling)
    }

    @Test("the poll stops itself once the ungranted budget is spent")
    func budgetStopsThePoll() {
        let probe = PermissionProbe()
        // The immediate first tick in init already counts, so a budget of
        // 3 leaves two driven ticks before the poll must stop.
        let permission = makePermission(probe: probe, budget: 3)
        #expect(permission.isPolling)

        permission.handlePollTick()
        #expect(permission.isPolling)

        permission.handlePollTick()
        #expect(!permission.isPolling)
    }

    @Test("a grant on any tick stops the poll and publishes the transition")
    func grantOnTickStopsThePoll() {
        let probe = PermissionProbe()
        let permission = makePermission(probe: probe, budget: 10)
        #expect(permission.isPolling)

        probe.granted = true
        permission.handlePollTick()
        #expect(permission.hasPermission)
        #expect(!permission.isPolling)
    }

    @Test("a late grant is caught after the budget via resume")
    func resumeCatchesLateGrant() {
        let probe = PermissionProbe()
        let permission = makePermission(probe: probe, budget: 1)
        // Budget 1 is spent by the immediate first check inside
        // configureCancellables.
        #expect(!permission.isPolling)

        probe.granted = true
        permission.resumePollingIfNeeded()
        // Resume's immediate check catches the grant, publishes it, and
        // leaves nothing armed.
        #expect(permission.hasPermission)
        #expect(!permission.isPolling)
    }

    @Test("resume does not re-arm a granted permission")
    func resumeSkipsGranted() {
        let probe = PermissionProbe()
        probe.granted = true
        let permission = makePermission(probe: probe, budget: 10)
        permission.resumePollingIfNeeded()
        #expect(!permission.isPolling)
    }
}
