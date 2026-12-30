//
//  AuthoredOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

private func item(_ title: String, x: CGFloat, windowID: CGWindowID? = nil) -> MenuBarItem {
    ItemsFixture.item(title, x: x, windowID: windowID ?? UInt32(x) + 1)
}

/// A multi-item drop seats its members one at a time, so a member must be allowed to anchor
/// on the member seated just before it, or the group lands in reverse.
@Suite("Authored predecessor for seating")
@MainActor
struct AuthoredPredecessorTests {
    private let x = item("X", x: 0)
    private let a = item("A", x: 30)
    private let b = item("B", x: 60)

    private var order: [MenuBarItem] {
        [x, a, b]
    }

    @Test("A member seated earlier in the same drop anchors the next one")
    func seatedMemberAnchorsTheNext() {
        let unseated = Set([b.uniqueIdentifier])
        let predecessor = AuthoredOrder.authoredPredecessor(of: b, in: order, excluding: unseated)
        #expect(predecessor?.uniqueIdentifier == a.uniqueIdentifier)
    }

    @Test("With nothing seated yet the first member anchors on the resident item")
    func firstMemberAnchorsOnResident() {
        let moving = Set([a, b].map(\.uniqueIdentifier))
        let predecessor = AuthoredOrder.authoredPredecessor(of: a, in: order, excluding: moving)
        #expect(predecessor?.uniqueIdentifier == x.uniqueIdentifier)
    }

    @Test("The first item in the order has no predecessor")
    func firstItemHasNoPredecessor() {
        let predecessor = AuthoredOrder.authoredPredecessor(of: x, in: order, excluding: [])
        #expect(predecessor == nil)
    }

    @Test("An item the order does not list has no predecessor")
    func unlistedItemHasNoPredecessor() {
        let outsider = item("Outsider", x: 500)
        let predecessor = AuthoredOrder.authoredPredecessor(of: outsider, in: order, excluding: [])
        #expect(predecessor == nil)
    }
}

/// The structural write 600 ms after a reveal can still miss cached members, and laddering a
/// partial walk scrambles the bar.
@MainActor
@Suite("Completing a partial reveal walk")
struct RevealWalkCompletionTests {
    private let a = item("A", x: 0, windowID: 1)
    private let b = item("B", x: 30, windowID: 2)
    private let c = item("C", x: 60, windowID: 3)

    @Test("Cached members are inserted at their last-known position")
    func missingMembersAreInsertedByFrame() {
        let completed = AuthoredOrder.completingPartialWalk([a, c], with: [a, b, c])
        #expect(completed.map(\.uniqueIdentifier) == [a, b, c].map(\.uniqueIdentifier))
        #expect(completed[0].isOnScreen)
        #expect(!completed[1].isOnScreen)
        #expect(completed[2].isOnScreen)
    }

    @Test("A complete walk is returned as is")
    func completeWalkIsUntouched() {
        let completed = AuthoredOrder.completingPartialWalk([a, b, c], with: [a, b, c])
        #expect(completed.map(\.uniqueIdentifier) == [a, b, c].map(\.uniqueIdentifier))
    }

    @Test("Live geometry wins over the cached copy, even under a new window ID")
    func liveGeometryWins() {
        let relaunched = item("B", x: 300, windowID: 42)
        let completed = AuthoredOrder.completingPartialWalk([a, relaunched], with: [a, b, c])
        #expect(completed.map(\.uniqueIdentifier) == [a, c, relaunched].map(\.uniqueIdentifier))
        #expect(completed[2].windowID == 42)
        #expect(completed[2].bounds.minX == 300)
        #expect(!completed[1].isOnScreen)
        #expect(completed[2].isOnScreen)
    }

    @Test("An empty cache adds nothing")
    func emptyCacheAddsNothing() {
        #expect(AuthoredOrder.completingPartialWalk([a], with: []).count == 1)
    }
}
