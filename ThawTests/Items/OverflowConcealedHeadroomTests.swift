//
//  OverflowConcealedHeadroomTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// iStat Menus' five readouts, 180 points, are already concealed. The lane still charges them, so a
/// headroom taken against the whole lane reads 82 where the bar has 262 to spare.
@MainActor
@Suite("Overflow headroom leaves out what is already concealed")
struct OverflowConcealedHeadroomTests {
    private static let iStat = "com.bjango.istatmenus.status"
    private let readouts = ["memory", "network", "cpu", "weather", "sensors"].map { "\(iStat):\(iStat).\($0)" }
    private let arrowFree: CGFloat = 444

    private var lane: [String] {
        readouts + ["thaw", "1password", "superwhisper", "kelvinshift", "dropbox", "wifi", "aldente"]
    }

    private var widths: [String: CGFloat] {
        let measured: [CGFloat] = [24, 24, 64, 46, 22, 23, 22, 31, 28, 26, 22, 30]
        return Dictionary(uniqueKeysWithValues: zip(lane, measured))
    }

    private var concealedReadouts: Set<String> {
        Set(readouts.map(MenuBarItemTag.canonicalPersistentIdentifier))
    }

    @Test("The headroom counts only what the bar draws, from either concealment set, absentees included")
    func headroomLeavesOutConcealed() {
        #expect(widths.values.reduce(0, +) == CGFloat(362))
        let headroom = MenuBarItemManager.drawnHeadroom(arrowFree: arrowFree, widths: widths, concealed: [concealedReadouts, []])
        #expect(headroom == CGFloat(262))
        let split = MenuBarItemManager.drawnHeadroom(
            arrowFree: arrowFree, widths: widths, concealed: [Set(readouts.prefix(2).map(MenuBarItemTag.canonicalPersistentIdentifier)), Set(readouts.dropFirst(2).map(MenuBarItemTag.canonicalPersistentIdentifier))]
        )
        #expect(split == CGFloat(262))
        #expect(MenuBarItemManager.drawnHeadroom(arrowFree: arrowFree, widths: widths, concealed: [[], []]) == CGFloat(82))
        var withAbsentee = widths
        withAbsentee["com.example.folded:Item-0"] = 40
        let absent = MenuBarItemManager.drawnHeadroom(
            arrowFree: arrowFree, widths: withAbsentee, concealed: [concealedReadouts.union([MenuBarItemTag.canonicalPersistentIdentifier("com.example.folded:Item-0")]), []]
        )
        #expect(absent == CGFloat(262))
    }
}
