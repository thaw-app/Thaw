//
//  ChevronSweepAreaTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import ThawAXProvider

@Suite("Chevron sweep area")
struct ChevronSweepAreaTests {
    private static let display = CGRect(x: 1512, y: -200, width: 1920, height: 1080)

    private func area(notchMaxX: CGFloat? = nil, title: CGRect? = nil) -> CGRect {
        MenuBarItemAXProvider.chevronSweepArea(in: Self.display, notchMaxX: notchMaxX, lastMenuTitle: title)
    }

    private func title(x: CGFloat, y: CGFloat = -200) -> CGRect {
        CGRect(x: x, y: y, width: 60, height: 30)
    }

    @Test("Starts at the notch, whatever the menus do, on a point the whole bar's sweep tests")
    func startsAtNotch() {
        let area = area(notchMaxX: 2500, title: title(x: 1900))
        #expect(area == CGRect(x: 1512 + 65 * 15, y: -200, width: 945, height: 1080))
    }

    @Test("Without a notch, starts where the menus end and reaches the end of the bar")
    func startsAfterMenus() {
        let area = area(title: title(x: 1900))
        #expect(area == CGRect(x: 1512 + 29 * 15, y: -200, width: 1485, height: 1080))
    }

    @Test("Reads the whole bar when the menus are unknown, unplaced or on another display", arguments: [
        nil, CGRect(x: 1900, y: -200, width: 0, height: 0), CGRect(x: 300, y: 0, width: 60, height: 30),
    ])
    func wholeBar(title: CGRect?) {
        #expect(area(title: title) == Self.display)
    }
}
