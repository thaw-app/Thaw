//
//  HiddenBarItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawAXCore

/// iStat Menus on an auto-hidden bar, Dec 22, 21:07: five items drawn, none listed by the app.
@Suite("Telling items apart on a hidden bar")
struct HiddenBarItemsTests {
    private let widths: [(name: String, width: CGFloat)] = [("sensors", 24), ("memory", 29), ("network", 66), ("cpu", 56), ("weather", 48)]

    private var known: [MenuBarItem] {
        widths.enumerated().map { index, item in
            ItemsFixture.item(item.name, bundle: "com.example.monitor", x: CGFloat(100 + index), width: item.width, windowID: CGWindowID(9400 + index))
        }
    }

    private func drawn(_ widths: [CGFloat], app: pid_t = 5) -> [MenuBarAgentWindow.Entry] {
        var x: CGFloat = 1225
        return widths.map { width in
            defer { x += width }
            return MenuBarAgentWindow.Entry(ownerPID: app, frame: CGRect(x: x, y: 0, width: width, height: 33))
        }
    }

    @Test("Each gets the place of the one drawn in its turn, though a readout lost a digit")
    func located() throws {
        let other = MenuBarAgentWindow.Entry(ownerPID: 9, frame: CGRect(x: 1454, y: 0, width: 32, height: 33))
        let found = try #require(HiddenBarItems.located(known, drawn: drawn([24, 29, 59, 56, 48]).reversed() + [other], app: 5))
        #expect(found.map(\.tag) == known.map(\.tag))
        #expect(found.map(\.bounds.minX) == [1225, 1249, 1278, 1337, 1393])
        #expect(found.map(\.bounds.width) == [24, 29, 59, 56, 48])
    }

    @Test("Right after a launch no width is known, and the saved order decides")
    func widthsUnknown() throws {
        let fresh = widths.enumerated().map { index, item in
            ItemsFixture.item(item.name, bundle: "com.example.monitor", x: 0, width: 0, windowID: CGWindowID(9400 + index))
        }
        let found = try #require(HiddenBarItems.located(fresh, drawn: drawn(widths.map(\.width)), app: 5))
        #expect(found.map(\.bounds.minX) == [1225, 1249, 1278, 1344, 1400])
        #expect(HiddenBarItems.located(fresh, drawn: drawn([24, 29]), app: 5) == nil)
    }

    @Test("Anything that doesn't add up takes no picture rather than a wrong one")
    func uncertain() {
        #expect(HiddenBarItems.located(known, drawn: drawn([24, 29, 66, 56]), app: 5) == nil)
        #expect(HiddenBarItems.located(known, drawn: drawn([66, 29, 24, 56, 48]), app: 5) == nil)
        #expect(HiddenBarItems.located(known, drawn: [], app: 5) == nil)
        #expect(HiddenBarItems.located([], drawn: [], app: 5) == nil)
    }
}
