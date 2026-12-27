//
//  MenuBarAXQueriesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
import ThawAXClient
import ThawAXCore
@testable import ThawAXProvider

struct MenuBarAXQueriesTests {
    private let overflow = MenuBarAgentWindow.Entry(
        ownerPID: 678,
        frame: CGRect(x: 979, y: 1, width: 18, height: 30),
        isOverflowIndicator: true
    )

    @Test("Only a helper that may not read sends the menu bar read back to the app; a slow app does not")
    func displayedMenuBarReplies() {
        let title = AXMenuBarChild(role: "AXMenuBarItem", frame: CGRect(x: 10, y: 0, width: 34, height: 30), isEnabled: true)
        #expect(MenuBarAXQueries.displayedMenuBar(from: .displayedMenuBar(children: [title], accessibilityTrusted: true)) == .children([title]))
        #expect(MenuBarAXQueries.displayedMenuBar(from: .displayedMenuBar(children: nil, accessibilityTrusted: true)) == .unreadable)
        #expect(MenuBarAXQueries.displayedMenuBar(from: .displayedMenuBar(children: nil, accessibilityTrusted: false)) == .noHelper)
        #expect(MenuBarAXQueries.displayedMenuBar(after: AXSubprocessError.helperUnavailable("missing")) == .noHelper)
        #expect(MenuBarAXQueries.displayedMenuBar(after: AXSubprocessError.helperExited) == .unreadable)
        #expect(MenuBarAXQueries.displayedMenuBar(after: CancellationError()) == .unreadable)
    }

    @Test("Settled check waits while entries are absent, unsettled, or missing the target PID")
    func waitsWithoutSettledTargetEntry() {
        let seatedOther = MenuBarAgentWindow.Entry(ownerPID: 200, frame: CGRect(x: 1100, y: 0, width: 32, height: 33))
        let seatedTarget = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 1140, y: 0, width: 32, height: 33))
        let departing = MenuBarAgentWindow.Entry(ownerPID: 100, frame: .zero, isDepartingPlaceholder: true)

        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: nil) == .waiting)
        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: [overflow, seatedOther]) == .waiting)
        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: [overflow, seatedTarget]) == .unfolded)
        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: [overflow, seatedTarget, departing]) == .waiting)
    }

    @Test("With no entries to read, the wait asks whether the agent draws the app at all")
    func unreadableEntriesFallBackToDrawnOwners() {
        let folded = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 953, y: 0, width: 43, height: 33))

        #expect(MenuBarAXQueries.seatState(for: 100, in: nil, expandPartiallyFolded: false) { true } == .unfolded)
        #expect(MenuBarAXQueries.seatState(for: 100, in: nil, expandPartiallyFolded: false) { false } == .waiting)
        #expect(MenuBarAXQueries.seatState(for: 100, in: [overflow, folded], expandPartiallyFolded: false) { true } == .folded)
    }

    @Test("Single-item owner reports folded while stacked behind native overflow and unfolded once seated")
    func singleItemFoldedVsUnfolded() {
        let foldedTarget = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 953, y: 0, width: 43, height: 33))
        let retainedLeftTarget = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 920, y: 0, width: 43, height: 33))
        let expandedTarget = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 580, y: 0, width: 43, height: 33))
        let expandedOverflow = MenuBarAgentWindow.Entry(
            ownerPID: 678,
            frame: CGRect(x: 979, y: 1, width: 18, height: 30),
            agentIdentifier: "menu-bar-overflow-indicator-expanded"
        )
        let seatedTarget = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 1100, y: 0, width: 43, height: 33))
        let transientPill = MenuBarAgentWindow.Entry(
            ownerPID: 678,
            frame: CGRect(x: 905, y: 0, width: 50, height: 33),
            agentIdentifier: "live-activity-pill-com.example.live"
        )

        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: [overflow, foldedTarget]) == .folded)
        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: [overflow, retainedLeftTarget]) == .folded)
        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: [expandedOverflow, expandedTarget]) == .unfolded)
        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: [seatedTarget]) == .unfolded)
        #expect(MenuBarAXQueries.revealedSeatState(for: 678, in: [overflow, transientPill]) == .unfolded)
        #expect(MenuBarAXQueries.revealedSeatState(for: 678, in: [expandedOverflow, transientPill]) == .waiting)
    }

    @Test("Multi-item owner triggers expansion when any sibling is folded and expandPartiallyFolded is enabled")
    func multiItemPartiallyFolded() {
        let seatedSibling = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 1004, y: 0, width: 60, height: 33))
        let foldedSibling = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 937, y: 0, width: 59, height: 33))
        let entries = [overflow, seatedSibling, foldedSibling]

        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: entries, expandPartiallyFolded: false) == .unfolded)
        #expect(MenuBarAXQueries.revealedSeatState(for: 100, in: entries, expandPartiallyFolded: true) == .folded)
    }

    @Test("MenuBarAgent overflow indicator is excluded from agent-owned entries")
    func overflowIndicatorExcludedFromAgentOwnedEntries() {
        let agentPID: pid_t = 678
        let seatedAgentItem = MenuBarAgentWindow.Entry(ownerPID: agentPID, frame: CGRect(x: 1050, y: 0, width: 30, height: 33))

        #expect(MenuBarAXQueries.revealedSeatState(for: agentPID, in: [overflow], expandPartiallyFolded: true) == .waiting)
        #expect(MenuBarAXQueries.revealedSeatState(for: agentPID, in: [overflow, seatedAgentItem], expandPartiallyFolded: true) == .unfolded)
    }

    @Test("A folded app counts as drawn only when no expansion can unfold it")
    func foldedCountsAsDrawnWithoutExpansion() {
        #expect(MenuBarAXQueries.countsAsDrawn(.folded, expandsOverflow: false))
        #expect(!MenuBarAXQueries.countsAsDrawn(.folded, expandsOverflow: true))
        #expect(MenuBarAXQueries.countsAsDrawn(.folded, expandsOverflow: true, expansionFailed: true))
        #expect(MenuBarAXQueries.countsAsDrawn(.unfolded, expandsOverflow: true))
        #expect(!MenuBarAXQueries.countsAsDrawn(.waiting, expandsOverflow: false))
    }

    @Test("Multi-Space seat aggregation stays folded until every Space is readable and unfolded")
    func multiSpaceSeatStateAggregation() {
        let foldedTarget = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 953, y: 0, width: 43, height: 33))
        let expandedTarget = MenuBarAgentWindow.Entry(ownerPID: 100, frame: CGRect(x: 910, y: 0, width: 43, height: 33))
        let expandedOverflow = MenuBarAgentWindow.Entry(
            ownerPID: 678,
            frame: CGRect(x: 979, y: 1, width: 18, height: 30),
            agentIdentifier: "menu-bar-overflow-indicator-expanded"
        )
        let space1Expanded = [expandedOverflow, expandedTarget]
        let space2Collapsed = [overflow, foldedTarget]

        // An inactive Space being unfolded must not mask another Space still being folded.
        #expect(MenuBarAXQueries.revealedSeatState(
            for: 100,
            across: [space1Expanded, space2Collapsed]
        ) == .folded)

        // An unreadable or unsettled Space prevents confirming unfolded until every Space settles.
        #expect(MenuBarAXQueries.revealedSeatState(
            for: 100,
            across: [space1Expanded, nil]
        ) == .waiting)

        // Once every Space is unfolded, the aggregate state is unfolded.
        #expect(MenuBarAXQueries.revealedSeatState(
            for: 100,
            across: [space1Expanded, space1Expanded]
        ) == .unfolded)

        #expect(MenuBarAXQueries.seatState(for: 100, across: nil, expandPartiallyFolded: false) { true } == .unfolded)
        #expect(MenuBarAXQueries.seatState(for: 100, across: nil, expandPartiallyFolded: false) { false } == .waiting)
    }
}
