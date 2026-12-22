//
//  IgnoredPreferredWritesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@Suite("A reveal skips an item whose preferred-position write was ignored, until something changes")
struct IgnoredPreferredWritesTests {
    private static let item = "at.obdev.littlesnitch.agent:Item-0"
    private static let neighbour = "cc.ffitch.shottr:Item-0"

    private static func circumstances(
        hidden: [String] = [item, neighbour],
        x: CGFloat = 1927,
        displayID: CGDirectDisplayID = 1
    ) -> IgnoredPreferredWrites.Circumstances {
        IgnoredPreferredWrites.Circumstances(
            layout: [.hidden: hidden],
            frame: CGRect(x: x, y: 0, width: 30, height: 24),
            displayID: displayID
        )
    }

    @Test("After an ignored write, the next reveal skips the item")
    func ignoredWriteIsSkipped() {
        var memory = IgnoredPreferredWrites()
        memory.noteIgnored(Self.item, under: Self.circumstances())
        let skipped = memory.skips(Self.item, under: Self.circumstances())

        #expect(skipped)
    }

    @Test("A change of layout, frame or display clears it, so the item is tried again", arguments: [
        circumstances(hidden: [neighbour, item]),
        circumstances(x: 2034),
        circumstances(displayID: 2),
    ])
    func changeClears(_ changed: IgnoredPreferredWrites.Circumstances) {
        var memory = IgnoredPreferredWrites()
        memory.noteIgnored(Self.item, under: Self.circumstances())
        let skippedAfterChange = memory.skips(Self.item, under: changed)
        let skippedOnReturn = memory.skips(Self.item, under: Self.circumstances())

        #expect(!skippedAfterChange)
        #expect(!skippedOnReturn)
    }
}
