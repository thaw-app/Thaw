//
//  StoredWeightsTests.swift
//  Project: ThawTests
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Projecting items for position writes excludes stale concealed geometry")
struct StoredWeightsPositionWriteProjectionTests {
    private static func member(
        _ bundle: String,
        title: String = "Item-0",
        x: CGFloat,
        windowID: CGWindowID,
        ownerPID: pid_t = 200,
        sourcePID: pid_t? = 200,
        isOnScreen: Bool = true
    ) -> MenuBarItem {
        ItemsFixture.item(
            title,
            bundle: bundle,
            x: x,
            y: 4,
            width: 24,
            windowID: windowID,
            ownerPID: ownerPID,
            sourcePID: sourcePID,
            isOnScreen: isOnScreen
        )
    }

    @Test("Stale concealed snapshots that would flip the pairwise vote are excluded while live descending anchors win")
    func concealedSnapshotsCannotFlipDescendingAxis() {
        let concealedA = Self.member("com.example.hiddenA", x: 0, windowID: 1)
        let concealedB = Self.member("com.example.hiddenB", x: 20, windowID: 2)
        let concealedC = Self.member("com.example.hiddenC", x: 40, windowID: 3)
        let liveLeft = Self.member("com.example.liveA", x: 10, windowID: 4)
        let liveRight = Self.member("com.example.liveB", x: 30, windowID: 5)

        let weights: [String: Int] = [
            concealedA.uniqueIdentifier: 600,
            concealedB.uniqueIdentifier: 700,
            concealedC.uniqueIdentifier: 800,
            liveLeft.uniqueIdentifier: 500,
            liveRight.uniqueIdentifier: 400,
        ]
        let raw = [concealedA, concealedB, concealedC, liveLeft, liveRight]
        let rawMembers = raw.filter { !$0.isControlItem && $0.isOnScreen }.compactMap { item in
            weights[item.uniqueIdentifier].map { (x: item.bounds.midX, weight: $0) }
        }
        // Without demotion, the 3 stale snapshots outvote the 2 live descending anchors (6 vs 4).
        #expect(ControlItemSeating.axisAscends(members: rawMembers) == true)

        let concealed = Set([concealedA, concealedB, concealedC].map(\.canonicalIdentifier))
        let projected = StoredWeights.itemsForPositionWrite(raw, concealed: concealed)
        let projectedMembers = projected.filter { !$0.isControlItem && $0.isOnScreen }.compactMap { item in
            weights[item.uniqueIdentifier].map { (x: item.bounds.midX, weight: $0) }
        }
        #expect(ControlItemSeating.axisAscends(members: projectedMembers) == false)
        #expect(projected.map(\.uniqueIdentifier) == raw.map(\.uniqueIdentifier))
        #expect(projected.map(\.bounds) == raw.map(\.bounds))
    }

    @Test("Live ascending bars remain ascending, and PID-less snapshots or concealed controls behave safely")
    func ascendingAndSnapshotEdgeCases() {
        let liveLeft = Self.member("com.example.liveA", x: 100, windowID: 1)
        let liveRight = Self.member("com.example.liveB", x: 200, windowID: 2)
        let restoredSnapshot = Self.member("com.example.restored", x: 50, windowID: 3, ownerPID: 0, sourcePID: nil, isOnScreen: true)
        let alreadyOffScreen = Self.member("com.example.off", x: 300, windowID: 4, isOnScreen: false)
        let control = ItemsFixture.item(
            MenuBarItemTag.visibleControlItem.title,
            tag: .visibleControlItem,
            x: 250,
            windowID: 5,
            ownerPID: 100,
            sourcePID: 100,
            isOnScreen: true
        )

        let projected = StoredWeights.itemsForPositionWrite(
            [liveLeft, liveRight, restoredSnapshot, alreadyOffScreen, control],
            concealed: [control.canonicalIdentifier]
        )
        #expect(projected[0].isOnScreen)
        #expect(projected[1].isOnScreen)
        #expect(!projected[2].isOnScreen)
        #expect(!projected[3].isOnScreen)
        #expect(projected[4].isOnScreen)

        let ascending = ControlItemSeating.axisAscends(members: [(projected[0].bounds.midX, 100), (projected[1].bounds.midX, 200)])
        #expect(ascending == true)
    }

    @Test("Concealed items retain sibling identity and bounds while falling back to stored axis when fewer than two live items remain")
    func storedAxisFallbackWhenOnlyOneLiveItemRemains() {
        let siblingLive = Self.member("com.example.app", title: "Main", x: 100, windowID: 1)
        let siblingConcealed = Self.member("com.example.app", title: "Extra", x: 200, windowID: 2)
        let projected = StoredWeights.itemsForPositionWrite(
            [siblingLive, siblingConcealed],
            concealed: [siblingConcealed.canonicalIdentifier]
        )
        #expect(projected.count == 2)
        #expect(projected[0].isOnScreen)
        #expect(!projected[1].isOnScreen)
        #expect(projected[1].tag == siblingConcealed.tag)
        #expect(projected[1].bounds == siblingConcealed.bounds)

        let members = projected.filter { !$0.isControlItem && $0.isOnScreen }.map { ($0.bounds.midX, 500) }
        #expect(ControlItemSeating.axisAscends(members: members) == nil)
        let descendingPositions = [
            "status:com.stonerl.Thaw::Thaw.ControlItem.Hidden": 900,
            "status:com.stonerl.Thaw::Thaw.ControlItem.Visible": 100,
        ]
        #expect(StoredWeights.ascend(members: members, positions: descendingPositions) == false)
    }

    @Test("Newly revealed positive-PID apps absent from a fresh walk are completed off-screen and cannot flip the axis")
    func freshWalkCompletionExcludesUnansweredRevealedAppsFromAxisVote() {
        let staleA = Self.member("com.example.revealedA", x: 0, windowID: 1, ownerPID: 501, sourcePID: 501)
        let staleB = Self.member("com.example.revealedB", x: 20, windowID: 2, ownerPID: 502, sourcePID: 502)
        let staleC = Self.member("com.example.revealedC", x: 40, windowID: 3, ownerPID: 503, sourcePID: 503)
        let liveLeft = Self.member("com.example.liveA", x: 10, windowID: 4, ownerPID: 601, sourcePID: 601)
        let liveRight = Self.member("com.example.liveB", x: 30, windowID: 5, ownerPID: 602, sourcePID: 602)

        let weights: [String: Int] = [
            staleA.uniqueIdentifier: 600,
            staleB.uniqueIdentifier: 700,
            staleC.uniqueIdentifier: 800,
            liveLeft.uniqueIdentifier: 500,
            liveRight.uniqueIdentifier: 400,
        ]
        // Concealment has just ended (concealed is empty), and only liveLeft/liveRight answered the fresh walk.
        let completed = AuthoredOrder.completingPartialWalk(
            [liveLeft, liveRight],
            with: [staleA, liveLeft, staleB, liveRight, staleC]
        )
        let projected = StoredWeights.itemsForPositionWrite(completed, concealed: [])
        let voters = projected.filter { !$0.isControlItem && $0.isOnScreen }.compactMap { item in
            weights[item.uniqueIdentifier].map { (x: item.bounds.midX, weight: $0) }
        }
        #expect(voters.count == 2)
        #expect(ControlItemSeating.axisAscends(members: voters) == false)
    }

    @Test("Boundary reconciliation completes fresh walks from cache without letting cached apps vote while preserving dividers")
    func boundaryReconciliationCompletionPreservesDividersAndExcludesCachedAppVoters() {
        let hiddenDivider = ItemsFixture.item(
            MenuBarItemTag.hiddenControlItem.title,
            tag: .hiddenControlItem,
            x: 150,
            windowID: 10,
            ownerPID: 100,
            sourcePID: 100,
            isOnScreen: true
        )
        let alwaysHiddenDivider = ItemsFixture.item(
            MenuBarItemTag.alwaysHiddenControlItem.title,
            tag: .alwaysHiddenControlItem,
            x: 50,
            windowID: 11,
            ownerPID: 100,
            sourcePID: 100,
            isOnScreen: true
        )
        let cachedA = Self.member("com.example.cachedA", x: 0, windowID: 1, ownerPID: 501, sourcePID: 501)
        let cachedB = Self.member("com.example.cachedB", x: 20, windowID: 2, ownerPID: 502, sourcePID: 502)
        let cachedC = Self.member("com.example.cachedC", x: 40, windowID: 3, ownerPID: 503, sourcePID: 503)
        let liveLeft = Self.member("com.example.liveA", x: 10, windowID: 4, ownerPID: 601, sourcePID: 601)
        let liveRight = Self.member("com.example.liveB", x: 30, windowID: 5, ownerPID: 602, sourcePID: 602)

        let structuralItems = AuthoredOrder.completingPartialWalk(
            [alwaysHiddenDivider, liveLeft, hiddenDivider, liveRight],
            with: [cachedA, liveLeft, cachedB, liveRight, cachedC]
        )
        var discovery = structuralItems
        let pair = ControlItemPair(
            items: &discovery,
            hiddenControlItemWindowID: hiddenDivider.windowID,
            alwaysHiddenControlItemWindowID: alwaysHiddenDivider.windowID
        )
        #expect(pair != nil)
        #expect(pair?.hidden.isOnScreen == true)
        #expect(pair?.alwaysHidden?.isOnScreen == true)

        let projected = StoredWeights.itemsForPositionWrite(structuralItems, concealed: [])
        let ordinaryOnScreen = projected.filter { !$0.isControlItem && $0.isOnScreen }
        #expect(ordinaryOnScreen.map(\.uniqueIdentifier) == [liveLeft.uniqueIdentifier, liveRight.uniqueIdentifier])
    }

    @Test("Demoted cross-display visible completions still trip the multi-display guard when visual sorting would run")
    func demotedCrossDisplayVisibleCompletionRefusesVisualFallback() {
        let displays = [
            CGRect(x: 0, y: 0, width: 1728, height: 1117),
            CGRect(x: 1728, y: 0, width: 1920, height: 1080),
        ]
        let cachedOnDisplayA = Self.member("com.example.cachedVisible", x: 1300, windowID: 1, isOnScreen: false)
        let liveOnDisplayB = Self.member("com.example.liveVisible", x: 3200, windowID: 2, isOnScreen: true)
        let visibleControlOnB = ItemsFixture.item(
            MenuBarItemTag.visibleControlItem.title,
            tag: .visibleControlItem,
            x: 3100,
            windowID: 3,
            ownerPID: 100,
            sourcePID: 100,
            isOnScreen: true
        )

        // Standard framesSpanSeveralBars ignores off-screen cached items, but visibleSegmentSpansSeveralBars catches
        // them whenever structuralVisibleSegment would fall back to sorting by bounds.midX.
        #expect(!ControlOrderRules.framesSpanSeveralBars([cachedOnDisplayA, liveOnDisplayB, visibleControlOnB], displays: displays))
        #expect(
            ControlOrderRules.visibleSegmentSpansSeveralBars(
                ordinaryVisibleItems: [cachedOnDisplayA, liveOnDisplayB],
                visibleControl: visibleControlOnB,
                savedOrder: [],
                displays: displays
            )
        )
        #expect(
            ControlOrderRules.visibleSegmentSpansSeveralBars(
                ordinaryVisibleItems: [cachedOnDisplayA, liveOnDisplayB],
                visibleControl: visibleControlOnB,
                savedOrder: [cachedOnDisplayA.uniqueIdentifier, liveOnDisplayB.uniqueIdentifier],
                displays: displays
            )
        )
        // When savedOrder covers every visible item and the control, visual sorting is bypassed.
        #expect(
            !ControlOrderRules.visibleSegmentSpansSeveralBars(
                ordinaryVisibleItems: [cachedOnDisplayA, liveOnDisplayB],
                visibleControl: visibleControlOnB,
                savedOrder: [visibleControlOnB.uniqueIdentifier, cachedOnDisplayA.uniqueIdentifier, liveOnDisplayB.uniqueIdentifier],
                displays: displays
            )
        )
    }
}
