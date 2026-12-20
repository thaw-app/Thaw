//
//  LayoutRoomTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Layout room readout")
struct LayoutRoomTests {
    /// A 1352-point display whose Control Center starts at 1300.
    private let display = CGRect(x: 0, y: 0, width: 1352, height: 878)
    private let notch = CGRect(x: 596, y: 0, width: 160, height: 32)

    private func capacity(notch: CGRect? = nil, menusEnd: CGFloat? = 400, overflow: [CGRect] = []) -> MenuBarCapacitySnapshot {
        MenuBarCapacitySnapshot(
            displayID: 1,
            displayBounds: display,
            notchFrame: notch,
            applicationMenuFrame: menusEnd.map { CGRect(x: 0, y: 0, width: $0, height: 24) },
            trailingBoundary: 1300,
            overflowControlBounds: overflow
        )
    }

    /// Items of these widths side by side, left to right, ending at Control Center.
    private func items(_ widths: [CGFloat]) -> [MenuBarItem] {
        var x = 1300 - widths.reduce(0, +)
        return widths.enumerated().map { index, width in
            defer { x += width }
            return ItemsFixture.item("Item\(index)", x: x, width: width, windowID: CGWindowID(index + 1))
        }
    }

    private func estimate(
        _ capacity: MenuBarCapacitySnapshot?,
        _ items: [MenuBarItem],
        notDrawn: Set<MenuBarItemTag> = [],
        incoming: CGFloat = 0,
        isOutOfRoom: Bool = false
    ) -> LayoutRoom? {
        LayoutRoom.estimate(capacity: capacity, visibleItems: items, notDrawn: notDrawn, incomingWidth: incoming, isOutOfRoom: isOutOfRoom)
    }

    @Test("The room between the menus and the items counts in the items' typical width")
    func typicalWidth() {
        // Ten 30-point items from 1000: 600 points from the menus' end at 400.
        #expect(estimate(capacity(), items(Array(repeating: 30, count: 10))) == .roomFor(20))
        // One wide item does not shrink the count; wide items all round do.
        #expect(estimate(capacity(), items([30, 30, 200])) == .roomFor(21))
        #expect(estimate(capacity(), items([100, 120, 100])) == .roomFor(5))
    }

    @Test("A drag towards Visible counts its width in, down to full and past it")
    func incomingDrag() {
        let wide = items([100, 120, 100])
        #expect(estimate(capacity(), wide, incoming: 200) == .roomFor(3))
        #expect(estimate(capacity(), wide, incoming: 500) == .full)
        #expect(estimate(capacity(), wide, incoming: 600) == .overflowing)
    }

    @Test("Beside a notch the room starts right of it, or where the menus end past it")
    func besideNotch() {
        let row = items(Array(repeating: 30, count: 10))
        #expect(estimate(capacity(notch: notch), row) == .roomFor(7), "1000 less the notch's edge and gap at 780")
        #expect(estimate(capacity(notch: notch, menusEnd: 900), row) == .roomFor(3))
        #expect(estimate(capacity(notch: notch, menusEnd: 1100), row) == .full)
    }

    @Test("macOS's overflow takes its room, and once it leaves items off the heading says so")
    func overflow() {
        let row = items(Array(repeating: 30, count: 10))
        let chevron = CGRect(x: 960, y: 0, width: 30, height: 24)
        #expect(estimate(capacity(overflow: [chevron]), row) == .roomFor(19))
        #expect(estimate(capacity(), row, isOutOfRoom: true) == .overflowing)
        #expect(estimate(nil, [], isOutOfRoom: true) == .overflowing, "known without the geometry")
    }

    @Test("Without the display, its menus or a drawn Visible item there is no estimate")
    func unknown() {
        let row = items(Array(repeating: 30, count: 10))
        #expect(estimate(nil, row) == nil)
        #expect(estimate(capacity(menusEnd: nil), row) == nil)
        #expect(estimate(capacity(), []) == nil)
        #expect(estimate(capacity(), row, notDrawn: Set(row.map(\.tag))) == nil)
        let elsewhere = ItemsFixture.item("Elsewhere", x: 2000, width: 30)
        #expect(estimate(capacity(), [elsewhere]) == nil)
    }

    @Test("An item macOS does not draw is not where the items start")
    func notDrawn() {
        let row = items(Array(repeating: 30, count: 10))
        let stale = ItemsFixture.item("Stale", x: 500, width: 30, windowID: 99)
        #expect(estimate(capacity(), row + [stale], notDrawn: [stale.tag]) == .roomFor(20))
    }

    @Test("With nothing read on a display yet the heading makes no guess", .scratchDefaults)
    @MainActor
    func live() {
        let appState = AppState()
        #expect(LayoutRoom.live(appState: appState, incomingWidth: 0, isOutOfRoom: false) == nil)
        if let screen = NSScreen.screens.first {
            appState.itemManager.itemCache = MenuBarItemCache(displayID: screen.displayID)
            #expect(LayoutRoom.live(appState: appState, incomingWidth: 0, isOutOfRoom: false) == nil)
        }
        #expect(LayoutRoom.live(appState: appState, incomingWidth: 0, isOutOfRoom: true) == .overflowing)
    }

    @Test("Past a dozen the heading stops counting, and the narrow column gets a shorter line")
    func wording() {
        func words(_ room: LayoutRoom, short: Bool = false) -> String {
            String(localized: short ? room.shortText : room.text)
        }
        #expect(words(.roomFor(12)) == "Room for about 12 more")
        #expect(words(.roomFor(13)) == "Plenty of room")
        #expect(words(.roomFor(4), short: true) == "About 4 more")
        #expect(words(.roomFor(52), short: true) == "Plenty of room")
        #expect(words(.full, short: true) == words(.full))
        #expect(words(.overflowing, short: true) == "Some don’t fit")
    }

    @Test("Visible's bar tells its heading the width a drag would add, and nothing once it leaves")
    @MainActor
    func dragNotice() {
        func note(_ section: MenuBarSection.Name, active: Bool) -> Notification {
            Notification(name: .layoutBarDragTargetChanged, userInfo: ["section": section.rawValue, "active": active, "incomingWidth": CGFloat(40)])
        }
        #expect(LayoutDragTarget.incomingWidth(after: note(.visible, active: true), for: .visible) == 40)
        #expect(LayoutDragTarget.incomingWidth(after: note(.visible, active: false), for: .visible) == 0)
        #expect(LayoutDragTarget.incomingWidth(after: note(.hidden, active: true), for: .visible) == nil)
    }
}
