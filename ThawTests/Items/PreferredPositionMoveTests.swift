//
//  PreferredPositionMoveTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@MainActor
struct PreferredPositionMoveTests {
    private let item = ItemsFixture.item(
        "Mover", tag: MenuBarItemTag(namespace: .string("com.example.Mover"), title: "Mover", windowID: 1)
    )

    private func followUp(
        after verdict: MenuBarAgentLayoutWait.MoveVerdict,
        isRetry: Bool = false,
        nudgeRan: Bool = true,
        isCancelled: Bool = false,
        observedItems: [MenuBarItem] = []
    ) throws -> PreferredPositionMove.FollowUp {
        try PreferredPositionMove.followUp(
            after: verdict,
            isRetry: isRetry,
            nudgeRan: nudgeRan,
            isCancelled: isCancelled,
            item: item,
            observedItems: observedItems
        )
    }

    @Test("A crossing needs a section assignment or a transition to that section", arguments: [
        MenuBarSectionName?.none, .some(.alwaysHidden),
    ])
    func crossingNeedsAuthorization(transitionSection: MenuBarSectionName?) {
        let items = PreferredPositionMove.boundaryCrossingItems(
            for: item,
            into: .hidden,
            transitionSection: transitionSection,
            sameAppCluster: {
                Issue.record("An unauthorized crossing should not look up the cluster")
                return []
            },
            sectionOf: { _ in .visible }
        )
        #expect(items == nil)
    }

    @Test("An explicit transition only moves the requested item", arguments: [
        MenuBarSectionName.visible, .hidden,
    ])
    func explicitCrossingMovesOnlyTheRequestedItem(assignedSection: MenuBarSectionName) {
        let items = PreferredPositionMove.boundaryCrossingItems(
            for: item,
            into: .hidden,
            transitionSection: .hidden,
            sameAppCluster: {
                Issue.record("An explicit transition should not look up the cluster")
                return []
            },
            sectionOf: { _ in assignedSection }
        )
        #expect(items == [item])
    }

    @Test("A recorded section still authorizes a mismatched explicit transition")
    func mismatchedTransitionStillMovesOnlyTheRequestedItem() {
        let items = PreferredPositionMove.boundaryCrossingItems(
            for: item,
            into: .hidden,
            transitionSection: .alwaysHidden,
            sameAppCluster: {
                Issue.record("An explicit transition should not look up the cluster")
                return []
            },
            sectionOf: { _ in .hidden }
        )
        #expect(items == [item])
    }

    @Test("An assigned crossing moves only members of the section and keeps their order")
    func crossingKeepsAssignedClusterMembersInOrder() {
        let before = ItemsFixture.item("Before", bundle: "com.example.Mover", windowID: 2)
        let sibling = ItemsFixture.item(
            "Mover",
            tag: MenuBarItemTag(namespace: item.tag.namespace, title: item.tag.title, windowID: 3, instanceIndex: 1),
            windowID: 3
        )
        let after = ItemsFixture.item("After", bundle: "com.example.Mover", windowID: 4)
        let items = PreferredPositionMove.boundaryCrossingItems(
            for: item,
            into: .hidden,
            transitionSection: nil,
            sameAppCluster: { [before, sibling, item, after] },
            sectionOf: { $0 == sibling.uniqueIdentifier ? .visible : .hidden }
        )
        #expect(items == [before, item, after])
    }

    @Test("An assigned crossing falls back to the mover when no cluster member belongs to the section")
    func crossingFallsBackToTheMover() {
        let outside = ItemsFixture.item("Outside", bundle: "com.example.Mover", windowID: 2)
        let fromOutside = PreferredPositionMove.boundaryCrossingItems(
            for: item,
            into: .hidden,
            transitionSection: nil,
            sameAppCluster: { [outside] },
            sectionOf: { $0 == item.uniqueIdentifier ? .hidden : .visible }
        )
        let fromEmpty = PreferredPositionMove.boundaryCrossingItems(
            for: item,
            into: .hidden,
            transitionSection: nil,
            sameAppCluster: { [] },
            sectionOf: { _ in .hidden }
        )
        #expect(fromOutside == [item])
        #expect(fromEmpty == [item])
    }

    @Test("A verified move succeeds even after cancellation", arguments: [false, true])
    func verifiedWinsOverCancellation(isRetry: Bool) throws {
        #expect(try followUp(after: .verified, isRetry: isRetry) == .verified)
        #expect(try followUp(after: .verified, isRetry: isRetry, isCancelled: true) == .verified)
    }

    @Test("Cancellation stops either wait before acting on an unverified verdict", arguments: [false, true])
    func cancellationStopsEveryUnverifiedOutcome(isRetry: Bool) {
        let verdicts: [MenuBarAgentLayoutWait.MoveVerdict] = [.observationUnavailable, .agentIgnored, .unsatisfied]
        for verdict in verdicts {
            #expect(throws: CancellationError.self) {
                try followUp(after: verdict, isRetry: isRetry, isCancelled: true, observedItems: [item])
            }
        }
    }

    @Test("An unavailable observation stops either attempt", arguments: [false, true])
    func unavailableObservationStopsEitherAttempt(isRetry: Bool) throws {
        #expect(try followUp(after: .observationUnavailable, isRetry: isRetry) == .observationUnavailable)
        #expect(try followUp(after: .observationUnavailable, isRetry: isRetry, nudgeRan: false) == .observationUnavailable)
    }

    @Test("A frozen first wait is evidence only if the nudge ran", arguments: [false, true])
    func frozenFirstWaitOnlyRecordsEvidenceAfterANudge(nudgeRan: Bool) throws {
        #expect(try followUp(after: .agentIgnored, nudgeRan: nudgeRan) == .barDidNotMove(recordEvidence: nudgeRan))
        #expect(try followUp(after: .agentIgnored, isRetry: true, nudgeRan: nudgeRan) == .unverified)
    }

    @Test("The retry uses the first matching item even when its window ID changed")
    func retryUsesTheFirstMatchingRefreshedItem() throws {
        let unrelated = ItemsFixture.item("Other", windowID: 4)
        let sibling = ItemsFixture.item(
            "Mover",
            tag: MenuBarItemTag(namespace: item.tag.namespace, title: item.tag.title, windowID: 5, instanceIndex: 1),
            windowID: 5
        )
        let firstMatch = ItemsFixture.item(
            "Mover", tag: MenuBarItemTag(namespace: item.tag.namespace, title: item.tag.title, windowID: 2), windowID: 2
        )
        let secondMatch = ItemsFixture.item(
            "Mover", tag: MenuBarItemTag(namespace: item.tag.namespace, title: item.tag.title, windowID: 3), windowID: 3
        )
        #expect(try followUp(after: .unsatisfied, observedItems: [unrelated, sibling, firstMatch, secondMatch]) == .retry(firstMatch))
        #expect(try followUp(after: .unsatisfied, nudgeRan: false, observedItems: [firstMatch]) == .retry(firstMatch))
    }

    @Test("An unsatisfied wait stops if the mover was not seen or the retry was already used")
    func retryStopsWithoutARefreshedMoverOrAfterTheSecondWait() throws {
        let unrelated = ItemsFixture.item("Other")
        #expect(try followUp(after: .unsatisfied, observedItems: []) == .unverified)
        #expect(try followUp(after: .unsatisfied, observedItems: [unrelated]) == .unverified)
        #expect(try followUp(after: .unsatisfied, isRetry: true, observedItems: [item]) == .unverified)
    }

    @Test("Store-write gate allows closed breakers and skips only automatic writes while open")
    func storeWriteGate() {
        #expect(PreferredPositionMove.storeWriteGate(breakerOpen: false, isUserInitiated: false, itemLog: "A") == .allow)
        #expect(PreferredPositionMove.storeWriteGate(breakerOpen: false, isUserInitiated: true, itemLog: "A") == .allow)
        #expect(PreferredPositionMove.storeWriteGate(breakerOpen: true, isUserInitiated: false, itemLog: "A") == .skip(logMessage: "Move circuit breaker open; skipping store write for A"))
        #expect(PreferredPositionMove.storeWriteGate(breakerOpen: true, isUserInitiated: true, itemLog: "A") == .allowUserOverride(logMessage: "Move circuit breaker open; allowing the user's store write for A"))
    }

    @Test("Early-bail probe runs only on the initial wait, and verified messages distinguish retries")
    func earlyBailProbeAndVerifiedMessage() {
        #expect(PreferredPositionMove.earlyBailProbe(isRetry: false, probeWindow: .milliseconds(350)) == .milliseconds(350))
        #expect(PreferredPositionMove.earlyBailProbe(isRetry: true, probeWindow: .milliseconds(350)) == nil)
        #expect(PreferredPositionMove.verifiedLogMessage(isRetry: false, itemLog: "A", destinationLog: "left of B") == "Preferred-position move verified for A left of B")
        #expect(PreferredPositionMove.verifiedLogMessage(isRetry: true, itemLog: "A", destinationLog: "left of B") == "Preferred-position move verified after key-resolution retry for A left of B")
    }
}
