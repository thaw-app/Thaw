//
//  AXDisplayedMenuBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import ThawAXCore

struct AXDisplayedMenuBarTests {
    private func read(_ count: Int, millisecondsEach: Int = 0) -> (children: [AXMenuBarChild]?, reads: Int) {
        let start = ContinuousClock.now
        var reads = 0
        let children = AXDisplayedMenuBar.read(
            Array(0 ..< count),
            until: start + .milliseconds(300),
            now: { start + .milliseconds(reads * millisecondsEach) },
            child: { index in
                reads += 1
                return AXMenuBarChild(role: "AXMenuBarItem", frame: CGRect(x: index, y: 0, width: 1, height: 1), isEnabled: true)
            }
        )
        return (children, reads)
    }

    @Test
    func `every child is read in order`() {
        #expect(read(3).children?.compactMap(\.frame?.minX) == [0, 1, 2])
        #expect(read(0).children == [])
    }

    @Test
    func `an app that answers too slowly gives nothing, and is not asked further`() {
        let slow = read(10, millisecondsEach: 200)
        #expect(slow.children == nil)
        #expect(slow.reads == 2)
    }

    @Test
    func `too many children are not read at all`() {
        let many = read(AXDisplayedMenuBar.childLimit + 1)
        #expect(many.children == nil)
        #expect(many.reads == 0)
    }

    @Test
    func `titles are told from status items' hosts by role`() {
        let titles = ["AXMenuBarItem", "AXMenuItem", "AXGroup", nil].map { AXMenuBarChild(role: $0, frame: nil, isEnabled: true).isTitle }
        #expect(titles == [true, true, false, false])
    }
}
