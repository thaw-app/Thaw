//
//  ThawBarMenuBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
@testable import ThawBar

@Suite("Thaw Bar room inside the menu bar")
struct ThawBarMenuBarRoomTests {
    private static let menuBar = CGRect(x: 0, y: 0, width: 1920, height: 30)

    private static func titles(_ edges: [CGFloat], offset: CGFloat = 0) -> [MenuBarTitleFrame] {
        zip(edges, edges.dropFirst()).map { left, right in
            MenuBarTitleFrame(role: "AXMenuBarItem", frame: CGRect(x: left + offset, y: 0, width: right - left, height: 30))
        }
    }

    private static func find(
        titles: [MenuBarTitleFrame] = titles([10, 44, 100, 300]),
        menuBar: CGRect = menuBar,
        notch: CGRect? = nil,
        taken: [CGRect] = []
    ) -> ThawBarMenuBarRoom? {
        ThawBarMenuBarRoom.find(titles: titles, menuBar: menuBar, notch: notch, taken: taken)
    }

    @Test("The room starts after the Apple menu and ends before the first thing in the way")
    func nearestObstacleEndsTheRoom() throws {
        let item = CGRect(x: 1500, y: 0, width: 30, height: 30)
        let workspaceBar = CGRect(x: 800, y: 3, width: 200, height: 24)
        let notch = CGRect(x: 860, y: 0, width: 200, height: 30)

        #expect(try #require(Self.find(taken: [item])).slot == 44 ... 1492)
        #expect(try #require(Self.find(taken: [item, workspaceBar])).slot == 44 ... 792)
        #expect(try #require(Self.find(notch: notch, taken: [item])).slot == 44 ... 860)
        #expect(try #require(Self.find()).slot == 44 ... 960)
    }

    @Test("Items on their way back keep their room before the first item of the same display")
    func roomForReturningItems() throws {
        let item = CGRect(x: 1500, y: 0, width: 30, height: 30)
        let elsewhere = CGRect(x: -200, y: 0, width: 30, height: 30)
        let taken = ThawBarMenuBarRoom.reserving(120, before: [item, elsewhere], in: Self.menuBar)
        #expect(try #require(Self.find(taken: taken)).slot == 44 ... 1372)
        #expect(ThawBarMenuBarRoom.reserving(0, before: [item], in: Self.menuBar) == [item])
        #expect(ThawBarMenuBarRoom.reserving(120, before: [elsewhere], in: Self.menuBar) == [elsewhere])
    }

    @Test("Only the menus inside the room are covered")
    func coveredMenusStopAtTheRoom() throws {
        let workspaceBar = CGRect(x: 200, y: 3, width: 200, height: 24)
        #expect(try #require(Self.find()).coveredMenus == CGRect(x: 44, y: 0, width: 256, height: 30))
        #expect(try #require(Self.find(taken: [workspaceBar])).coveredMenus.maxX == 192)
    }

    @Test("There is no room without menus or with a workspace bar at the left edge")
    func noRoom() {
        #expect(Self.find(titles: []) == nil)
        #expect(Self.find(titles: Self.titles([10, 44])) == nil)
        #expect(Self.find(taken: [CGRect(x: 0, y: 3, width: 300, height: 24)]) == nil)
    }

    @Test("Menus reported in a second display's own coordinates land on that display", arguments: [CGFloat(0), 1920])
    func secondDisplay(offset: CGFloat) throws {
        let menuBar = CGRect(x: 1920, y: 0, width: 1920, height: 30)
        let itemOnFirstDisplay = CGRect(x: 1500, y: 0, width: 30, height: 30)
        let room = try #require(Self.find(titles: Self.titles([10, 44, 300], offset: offset), menuBar: menuBar, taken: [itemOnFirstDisplay]))
        #expect(room.slot == 1964 ... 2880)
    }

    @Test("Titles are read in order without the bar's other children, and not at all when one can't be read or the app is slow")
    func readsTitles() {
        let apple = MenuBarTitleFrame(role: "AXMenuBarItem", frame: CGRect(x: 10, y: 0, width: 34, height: 30))
        let file = MenuBarTitleFrame(role: "AXMenuBarItem", frame: CGRect(x: 44, y: 0, width: 56, height: 30))
        let host = MenuBarTitleFrame(role: "AXGroup", frame: .null)
        let start = ContinuousClock.now
        func read(_ children: [MenuBarTitleFrame], secondsPerRead: Int = 0) -> [MenuBarTitleFrame] {
            var reads = 0
            return MenuBarTitleFrame.read(
                children, budget: .seconds(2), now: { start + .seconds(reads * secondsPerRead) },
                role: { reads += 1; return $0.role }, frame: { $0.frame.isNull ? nil : $0.frame }
            )
        }

        #expect(read([apple, host, file]) == [apple, file])
        #expect(read([MenuBarTitleFrame(role: "AXMenuBarItem", frame: .null), file]).isEmpty)
        #expect(read([MenuBarTitleFrame(role: nil, frame: apple.frame), file]).isEmpty)
        #expect(read([apple, file], secondsPerRead: 1).isEmpty)
        #expect(read(Array(repeating: file, count: 65)).isEmpty)
    }

    @Test("Simple Mode offers the menu bar only when it is already chosen")
    func simpleModeChoices() {
        #expect(!ThawBarLocation.choices(isSimpleMode: true, current: .dynamic).contains(.menuBar))
        #expect(ThawBarLocation.choices(isSimpleMode: true, current: .menuBar) == ThawBarLocation.allCases)
        #expect(ThawBarLocation.choices(isSimpleMode: false, current: .dynamic) == ThawBarLocation.allCases)
    }
}

@MainActor
@Suite("Thaw Bar inside the menu bar", .serialized)
struct ThawBarMenuBarPanelTests {
    private final class SlotHost: ThawBarHost {
        let source = FakeThawBarSource()
        var slotWidth: CGFloat?
        private(set) var leaveCount = 0
        private(set) var appearedInMenuBar: Bool?

        let outline = ThawBarOutline(cornerRoundness: 0, hasRoundedShape: false, notchInset: 0, border: nil, castsShadow: true)
        let tooltipDelay: TimeInterval = 0.5
        let opensAtPointerFromShortcut = false
        let showsAnchorIcon = false
        let isPositionLocked = false
        let anchorIcon: ThawBarAnchorIcon? = nil
        let anchorIconWindow: NSWindow? = nil

        func arrangement(on _: CGDirectDisplayID) -> ThawBarArrangement {
            ThawBarArrangement(layout: .vertical, gridColumns: 4, itemSpacing: 0, itemScale: 2, trimsItemMargins: false)
        }

        func location(on _: CGDirectDisplayID) -> ThawBarLocation { .menuBar }

        func menuBarSlot(on screen: NSScreen) -> ClosedRange<CGFloat>? {
            slotWidth.map { screen.frame.minX + 44 ... screen.frame.minX + 44 + $0 }
        }

        func barDidLeaveMenuBar() {
            leaveCount += 1
        }

        func barWillAppear(_ panel: ThawBarPanel, on _: NSScreen) {
            appearedInMenuBar = panel.isInMenuBar
        }

        func isPointerInEmptyMenuBarSpace(on _: NSScreen) -> Bool { false }
        func isPointerOnFolderIcon() -> Bool { false }
        func makeSource(for _: MenuBarSectionName, folderMembers _: [String]?) -> (any ThawBarSource)? { source }
        func barWillOpen(section _: MenuBarSectionName) {}
        func barPresentedDidChange(_: Bool) {}
        func refreshAfterOpening() async {}
        func hideSection(_: MenuBarSectionName, closing _: ThawBarPanel?) {}
        func dismissBar(_ panel: ThawBarPanel, onOutsidePress _: NSEvent) { panel.hide() }
        func barDidClose(owningSection _: MenuBarSectionName?) {}
    }

    private func withPanel(slotWidth: CGFloat?, _ body: (ThawBarPanel, SlotHost, NSScreen) async throws -> Void) async throws {
        let screen = try #require(NSScreen.main)
        let host = SlotHost()
        host.slotWidth = slotWidth
        host.source.listed = [ThawBarEntry(item: LayoutEditorWorld.item("Alpha")), ThawBarEntry(item: LayoutEditorWorld.item("Beta"))]
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        panel.dismissesOnOutsideClick = false
        panel.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
        defer { panel.close() }
        try await body(panel, host, screen)
    }

    @Test("With room, the bar fills the menu bar's height from the slot's start, and closes at once")
    func opensInsideTheMenuBar() async throws {
        try await withPanel(slotWidth: 700) { panel, host, screen in
            panel.show(section: .hidden, on: screen)

            #expect(host.appearedInMenuBar == true)
            #expect(panel.glassFrame.minX == screen.frame.minX + 44)
            #expect(panel.glassFrame.maxY == screen.frame.maxY)
            #expect(abs(panel.glassFrame.height - host.menuBarHeight(on: screen)) < 1)
            #expect(!panel.hasShadow)
            #expect(!panel.isMovableByWindowBackground)

            panel.close()
            #expect(!panel.isVisible)
            #expect(!panel.isInMenuBar)
        }
    }

    @Test("Without enough room, the bar opens below the menu bar at the left edge", arguments: [nil, CGFloat(4)])
    func fallsBackBelow(slotWidth: CGFloat?) async throws {
        try await withPanel(slotWidth: slotWidth) { panel, host, screen in
            panel.show(section: .hidden, on: screen)

            #expect(host.appearedInMenuBar == false)
            #expect(host.leaveCount == (slotWidth == nil ? 0 : 1))
            #expect(panel.frame.minX == screen.frame.minX + 24)
            #expect(panel.frame.maxY < screen.frame.maxY)
            #expect(panel.isMovableByWindowBackground)
        }
    }

    @Test("A bar that outgrows its slot while open moves below the menu bar and stays open")
    func outgrowsTheSlot() async throws {
        try await withPanel(slotWidth: 700) { panel, host, screen in
            panel.show(section: .hidden, on: screen)
            panel.menuBarSlot = screen.frame.minX + 44 ... screen.frame.minX + 48
            panel.resizeToContent()
            for _ in 0 ..< 20 where panel.isInMenuBar {
                await Task.yield()
            }

            #expect(host.leaveCount == 1)
            #expect(panel.isVisible)
            #expect(panel.frame.maxY < screen.frame.maxY)
        }
    }

    @Test("A bar that opens again before it moves below stays in the menu bar")
    func reopeningKeepsTheSlot() async throws {
        try await withPanel(slotWidth: 700) { panel, host, screen in
            panel.show(section: .hidden, on: screen)
            panel.menuBarSlot = screen.frame.minX + 44 ... screen.frame.minX + 48
            panel.resizeToContent()
            panel.show(section: .hidden, on: screen)
            for _ in 0 ..< 20 {
                await Task.yield()
            }

            #expect(panel.isInMenuBar)
            #expect(host.leaveCount == 0)
        }
    }

    @Test("A folder opened from its icon stays below the menu bar")
    func folderStaysBelow() async throws {
        try await withPanel(slotWidth: 700) { panel, _, screen in
            panel.show(section: .hidden, on: screen, presentation: .folder, folderMembers: [])
            #expect(!panel.isInMenuBar)
        }
    }

    @Test("A folder bar hangs below the bar in the menu bar, which stays there when the folder closes")
    func folderBarHangsBelow() async throws {
        try await withPanel(slotWidth: 700) { bar, host, screen in
            let folder = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
            folder.dismissesOnOutsideClick = false
            folder.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
            bar.folderBar = folder
            defer { bar.folderBar = nil }
            bar.show(section: .hidden, on: screen)
            folder.show(section: .hidden, on: screen, presentation: .folder, folderMembers: [])

            #expect(!folder.isInMenuBar)
            #expect(folder.frame.maxY <= bar.frame.minY)

            folder.close()
            #expect(bar.isOpen && bar.isInMenuBar)
        }
    }

    @Test("Only the host of the bar in the menu bar lifts its cover")
    func folderHostLeavesTheCover() {
        let host = ThawBarAppHost(appState: nil)
        host.menuBarCover.show(over: CGRect(x: 44, y: 0, width: 4, height: 4), fallback: .clear, capture: { _ in nil }, onDismiss: {})
        defer { host.menuBarCover.hide() }

        host.barDidLeaveMenuBar()
        #expect(host.menuBarCover.panel != nil)

        // As after a second open that found no room.
        host.coversMenus = true
        host.menuBarRoom = nil
        host.barDidLeaveMenuBar()
        #expect(host.menuBarCover.panel == nil)
    }

    @Test("Inside the menu bar the bar stands above the still over it, and a picture of the menu bar leaves it out")
    func standsAboveTheStill() async throws {
        try await withPanel(slotWidth: 700) { panel, _, screen in
            let host = ThawBarAppHost(appState: nil)
            panel.show(section: .hidden, on: screen)
            host.coverMenus(for: panel, on: screen)
            #expect(panel.level > CoveredBarPanel.coverLevel)
            let window = try #require(panel.windowServerID)
            #expect(ThawBarPanel.windowsInMenuBar.contains(window))

            panel.menuBarSlot = nil
            host.coverMenus(for: panel, on: screen)
            #expect(panel.level < CoveredBarPanel.coverLevel)
            #expect(!ThawBarPanel.windowsInMenuBar.contains(window))
        }
    }

    @Test("One of Thaw's own menus opening leaves the bar open")
    func ownMenuKeepsTheBar() async throws {
        let menus = PassthroughSubject<Void, Never>()
        let ownMenus = PassthroughSubject<Bool, Never>()
        let cover = ThawBarMenuBarCover(
            appActivations: Empty().eraseToAnyPublisher(), menuOpenings: menus.eraseToAnyPublisher(), ownMenus: ownMenus.eraseToAnyPublisher()
        )
        var asks = 0
        cover.show(over: CGRect(x: 44, y: 0, width: 4, height: 4), fallback: .clear, capture: { _ in nil }, onDismiss: { asks += 1 })
        defer { cover.hide() }

        ownMenus.send(true)
        menus.send()
        try await Task.sleep(for: .milliseconds(20))
        ownMenus.send(false)
        menus.send()
        try await Task.sleep(for: .milliseconds(20))
        #expect(asks == 0)
    }

    @Test("Another app coming to the front, a menu opening or a click asks to close, until the cover is gone")
    func coverAsksToClose() async throws {
        let activations = PassthroughSubject<Void, Never>()
        let menus = PassthroughSubject<Void, Never>()
        let cover = ThawBarMenuBarCover(appActivations: activations.eraseToAnyPublisher(), menuOpenings: menus.eraseToAnyPublisher())
        var asks = 0
        cover.show(over: CGRect(x: 44, y: 0, width: 4, height: 4), fallback: .clear, capture: { _ in nil }, onDismiss: { asks += 1 })
        defer { cover.hide() }
        let press = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))

        cover.panel?.contentView?.mouseDown(with: press)
        activations.send()
        menus.send()
        try await Task.sleep(for: .milliseconds(50))
        #expect(asks == 3)

        cover.hide()
        activations.send()
        try await Task.sleep(for: .milliseconds(50))
        #expect(asks == 3)
        #expect(cover.panel == nil)
    }
}
