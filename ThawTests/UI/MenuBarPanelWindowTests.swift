//
//  MenuBarPanelWindowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw
import ThawBar

/// The panel window Thaw's icon pane and Punkto's panel show in, placed and sized but never shown.
@MainActor
@Suite("Menu bar panel window")
struct MenuBarPanelWindowTests {
    @Test("The window floats over the bar, takes keys without activating, and draws its content on glass")
    func window() throws {
        let content = NSView()
        let window = MenuBarPanelWindow(content: content)
        #expect(window.styleMask.contains(.nonactivatingPanel))
        #expect(window.level == .popUpMenu)
        #expect(window.canBecomeKey)
        #expect(!window.hidesOnDeactivate)
        #expect(!window.isVisible)
        let glass = try #require(window.contentView?.subviews.first as? NSGlassEffectView)
        #expect(glass.contentView === content)
        #expect(window.contentView?.layer?.masksToBounds == true)
    }

    @Test("Content that draws its own glass is the window's content, unshadowed, and resizing leaves its subviews alone")
    func ownGlass() {
        let content = NSView()
        let child = NSView(frame: NSRect(x: 1, y: 2, width: 3, height: 4))
        content.addSubview(child)
        let window = MenuBarPanelWindow(content: content, drawsGlass: false)
        #expect(window.contentView === content)
        #expect(!window.hasShadow && MenuBarPanelWindow(content: NSView()).hasShadow)
        let item = CGRect(x: Self.visible.minX, y: Self.visible.maxY, width: 24, height: 24)
        window.place(PanelFrame(.underIcon, under: item, in: Self.visible, width: 300), size: CGSize(width: 300, height: 200))
        #expect(child.frame == NSRect(x: 1, y: 2, width: 3, height: 4))
    }

    @Test("The window opens under the item, keeps its top edge as it grows, and stays on screen", arguments: [
        (CGFloat(400), CGFloat?.some(400)),
        (-1000, nil),
        (100_000, nil),
    ])
    func placement(itemX: CGFloat, expectedLeft: CGFloat?) {
        let visible = Self.visible
        let item = CGRect(x: visible.minX + itemX, y: visible.maxY, width: 24, height: 24)
        let window = MenuBarPanelWindow(content: NSView())
        window.place(PanelFrame(.underIcon, under: item, in: visible, width: 300), size: CGSize(width: 300, height: 200))
        #expect(window.frame.maxY == item.minY - 6)
        #expect(window.frame.size == CGSize(width: 300, height: 200))
        let left = expectedLeft.map { visible.minX + $0 } ?? (itemX < 0 ? visible.minX + 8 : visible.maxX - 8 - 300)
        #expect(window.frame.minX == left)

        window.fit(CGSize(width: 300, height: 320))
        #expect(window.frame.maxY == item.minY - 6, "the top edge stays under the item")
        #expect(window.frame.height == 320)
        window.fit(.zero)
        #expect(window.frame.height == 320, "an unmeasured size changes nothing")
        #expect(window.contentView?.subviews.first?.frame == window.contentView?.bounds)
    }

    /// A screen with a 24 pt menu bar above and a 40 pt Dock below.
    private static let visible = CGRect(x: 0, y: 40, width: 1000, height: 736)
    private static let barItem = CGRect(x: 400, y: 776, width: 24, height: 24)

    @Test("A sidebar hangs from the menu bar at the trailing edge and has the same room as a pane under the item", arguments: [false, true])
    func sidebar(rightToLeft: Bool) {
        let under = PanelFrame(.underIcon, under: Self.barItem, in: Self.visible, width: 300, rightToLeft: rightToLeft)
        let sidebar = PanelFrame(.sidebar, under: Self.barItem, in: Self.visible, width: 300, rightToLeft: rightToLeft)
        #expect(under.room == CGFloat(776 - 6 - 40 - 8), "the room leaves the gap above and the margin above the Dock")
        #expect(sidebar.room == under.room)
        #expect(under.frame(for: CGSize(width: 300, height: 200)).minX == 400)
        let frame = sidebar.frame(for: CGSize(width: 300, height: sidebar.room))
        #expect(frame.minX == CGFloat(rightToLeft ? 8 : 1000 - 8 - 300))
        #expect(frame.maxY == 770 && frame.minY == 48)
    }

    @Test("A sidebar's window reaches past its content by the bleed on both sides, and the content keeps the margin", arguments: [false, true])
    func sidebarBleed(rightToLeft: Bool) {
        let sidebar = PanelFrame(.sidebar, under: Self.barItem, in: Self.visible, width: 308, bleed: 4, rightToLeft: rightToLeft)
        let frame = sidebar.frame(for: CGSize(width: 308, height: 200))
        #expect(frame.minX == CGFloat(rightToLeft ? 4 : 1000 - 4 - 308))
    }

    @Test("Pinned, the window stays on screen through Space changes; unpinned, it moves to the active Space")
    func pinnedSpaces() {
        let window = MenuBarPanelWindow(content: NSView())
        #expect(window.collectionBehavior == [.moveToActiveSpace, .fullScreenAuxiliary, .transient])
        window.isPinned = true
        #expect(window.collectionBehavior == [.canJoinAllSpaces, .fullScreenAuxiliary, .transient])
        window.isPinned = false
        #expect(window.collectionBehavior.contains(.moveToActiveSpace))
    }

    @Test("A sidebar slides from its screen edge and back with a fade, or only fades under Reduce Motion", arguments: [
        (false, false, CGFloat(24)),
        (true, false, -24),
        (false, true, 0),
    ])
    func slide(rightToLeft: Bool, reduceMotion: Bool, travel: CGFloat) {
        let final = CGRect(x: 692, y: 48, width: 300, height: 722)
        let opening = PanelSlide.opening(to: final, current: nil, rightToLeft: rightToLeft, reduceMotion: reduceMotion)
        #expect(opening.from == final.offsetBy(dx: travel, dy: 0) && opening.fromAlpha == 0)
        #expect(opening.to == final && opening.toAlpha == 1)
        let closing = PanelSlide.closing(from: final, alpha: 1, rightToLeft: rightToLeft, reduceMotion: reduceMotion)
        #expect(closing.to == opening.from && closing.toAlpha == 0)
        #expect(closing.duration < opening.duration || reduceMotion)
        #expect((opening.duration == PanelMorph.reducedDuration) == reduceMotion)

        let halfway = (frame: final.offsetBy(dx: travel / 2, dy: 0), alpha: CGFloat(0.5))
        let turned = PanelSlide.opening(to: final, current: halfway, rightToLeft: rightToLeft, reduceMotion: reduceMotion)
        #expect(turned.from == halfway.frame && turned.fromAlpha == 0.5, "a close caught halfway turns around where it is")
    }

    @Test("When filling, the lists take the height the rest of the panel leaves, scroll beyond it, and keep a minimum on a short screen", arguments: [
        // room, rest, lists, by count, fills, height, scrolls
        (CGFloat?.some(800), CGFloat?.some(300), CGFloat?.some(200), false, true, CGFloat?.some(500), false),
        (800, 300, 700, false, true, 500, true),
        (300, 290, 200, false, true, PanelMetrics.dropTargetHeight, true),
        (800, nil, nil, true, true, PanelMetrics.listHeight, true),
        (800, 300, 200, false, false, nil, false),
        (900, 300, 700, false, false, 600, true),
        (nil, nil, nil, true, false, PanelMetrics.listHeight, true),
    ])
    func listSizing(room: CGFloat?, rest: CGFloat?, lists: CGFloat?, byCount: Bool, fills: Bool, height: CGFloat?, scrolls: Bool) {
        let sizing = PanelMetrics.listSizing(room: room, rest: rest, listsHeight: lists, scrollsByCount: byCount, fills: fills)
        #expect(sizing.height == height)
        #expect(sizing.scrolls == scrolls)
    }
}
