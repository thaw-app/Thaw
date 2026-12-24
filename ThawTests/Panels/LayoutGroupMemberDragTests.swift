//
//  LayoutGroupMemberDragTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@Suite("Rearranging a group's members by dragging")
struct LayoutGroupMemberDragTests {
    @Test("The pointer is inside a group over its own stretch of the bar, not over another item in it")
    func inside() {
        func isInside(_ x: CGFloat) -> Bool {
            LayoutGroupMemberDrag.isInside(x, members: [10 ... 20, 40 ... 50], others: [25 ... 35], slack: 4)
        }
        #expect(isInside(15))
        #expect(isInside(38))
        #expect(isInside(53), "a little past the end still counts")
        #expect(!isInside(30))
        #expect(!isInside(60))
        #expect(!LayoutGroupMemberDrag.isInside(15, members: [], others: [], slack: 4))
    }

    @Test("A member moves alone inside its group, and takes the group along once it has left")
    func unit() {
        #expect(LayoutGroupMemberDrag.unit(of: 2, members: [1, 2, 4], inside: true) == [2])
        #expect(LayoutGroupMemberDrag.unit(of: 2, members: [1, 2, 4], inside: false) == [1, 2, 4])
        #expect(LayoutGroupMemberDrag.unit(of: 2, members: [2], inside: false) == [2])
    }

    @Test("Dropped on another member it changes its place in the group; dropped elsewhere the group goes there")
    func order() {
        let items = ["x", "a", "b", "c", "y"]
        #expect(LayoutGroupMemberDrag.order(items, moving: 1, members: [1, 2, 3], nextTo: 3, after: true) == ["x", "b", "c", "a", "y"])
        #expect(LayoutGroupMemberDrag.order(items, moving: 1, members: [1, 2, 3], nextTo: 4, after: true) == ["x", "y", "a", "b", "c"])
        #expect(LayoutGroupMemberDrag.order(items, moving: 0, members: [0], nextTo: 4, after: false) == ["a", "b", "c", "x", "y"])
    }

    @Test("A nudge changes places with the next member, past items of other apps, and stops at the group's ends")
    func nudged() {
        let items = ["x", "a", "b", "y", "c"]
        let members = [1, 2, 4]
        #expect(LayoutGroupMemberDrag.nudged(items, at: 1, members: members, left: false) == ["x", "b", "a", "y", "c"])
        #expect(LayoutGroupMemberDrag.nudged(items, at: 4, members: members, left: true) == ["x", "a", "c", "y", "b"])
        #expect(LayoutGroupMemberDrag.nudged(items, at: 1, members: members, left: true) == nil)
        #expect(LayoutGroupMemberDrag.nudged(items, at: 4, members: members, left: false) == nil)
        #expect(LayoutGroupMemberDrag.nudged(items, at: 0, members: members, left: false) == nil)
    }
}
