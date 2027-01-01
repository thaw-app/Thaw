//
//  ItemsPanelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawBar

@Suite("The Your Items panel's rows and place")
struct ItemsPanelRowsTests {
    private static let notes = CustomItemAction(kind: .file, target: "/tmp/Notes.txt", title: "Notes")
    private static let docs = CustomItemAction(kind: .link, target: "https://example.com/docs", title: "Docs")
    private static let panel = CustomItemAction(kind: .panel)

    private let single = CustomMenuBarItem(name: "", actions: [notes])
    private let menu = CustomMenuBarItem(name: "Work", click: .showMenu, actions: [panel, notes, docs])

    @Test("Lists the menu bar's items, then the groups, without the panel's own icon or anything unfinished")
    func sections() {
        let icon = CustomMenuBarItem(slot: 1, name: "Panel", actions: [Self.panel])
        let unfinished = CustomMenuBarItem(name: "New", actions: [CustomItemAction(kind: .app)])
        let sections = ItemsPanelRows.sections(
            menuBar: [icon, single],
            groups: [.init(name: "Empty", items: [unfinished]), .init(name: "Home", items: [menu])],
            expanded: []
        )
        #expect(sections.map(\.title) == ["", "Home"])
        #expect(sections.map { $0.rows.map(\.title) } == [["Notes"], ["Work"]], "an item without a name takes its action's")
        #expect(sections[0].rows[0].press == .run(Self.notes) && sections[1].rows[0].press == .expand)
        #expect(ItemsPanelRows.sections(menuBar: [icon], groups: [], expanded: []).isEmpty)
    }

    @Test("An open menu item lists its actions under it")
    func expanded() {
        let rows = ItemsPanelRows.sections(menuBar: [], groups: [.init(items: [menu])], expanded: [menu.id]).flatMap(\.rows)
        #expect(rows.map(\.title) == ["Work", "Notes", "Docs"])
        #expect(rows.last?.press == .run(Self.docs) && rows.last?.item == nil)
    }

    @Test("The arrow keys go around at the ends")
    func arrows() {
        let rows = ItemsPanelRows.sections(menuBar: [], groups: [.init(items: [single, menu])], expanded: []).flatMap(\.rows)
        #expect(ItemsPanelRows.next(from: nil, down: true, in: rows) == single.id)
        #expect(ItemsPanelRows.next(from: nil, down: false, in: rows) == menu.id)
        #expect(ItemsPanelRows.next(from: menu.id, down: true, in: rows) == single.id)
        #expect(ItemsPanelRows.next(from: single.id, down: false, in: rows) == menu.id)
        #expect(ItemsPanelRows.next(from: nil, down: true, in: []) == nil)
    }

    @Test("Hangs flush from the menu bar, centred, and its body stays on the screen")
    func placement() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let size = CGSize(width: PanelMetrics.width + 2 * ItemsPanelPlacement.shape.flare, height: 200)
        let centred = ItemsPanelPlacement.frame(under: 500, barBottom: 800, in: screen).frame(for: size)
        #expect(centred.maxY == 800 && centred.midX == 500)
        let edge = ItemsPanelPlacement.frame(under: 995, barBottom: 800, in: screen).frame(for: size)
        #expect(edge.maxX - ItemsPanelPlacement.shape.flare == 1000 - PanelFrame.screenMargin)
    }

    @Test("Without a click it opens under its own icon, else Thaw's, else the middle of the screen")
    func midX() {
        let screen = CGRect(x: 1000, y: 0, width: 1000, height: 800)
        let here = CGRect(x: 1500, y: 776, width: 20, height: 24)
        let elsewhere = CGRect(x: 100, y: 776, width: 20, height: 24)
        let below = CGRect(x: 1700, y: -24, width: 20, height: 24)
        #expect(ItemsPanelPlacement.midX(under: [(here, screen), (elsewhere, screen)], in: screen) == 1510)
        #expect(ItemsPanelPlacement.midX(under: [(elsewhere, screen), (here, screen)], in: screen) == 1510)
        #expect(ItemsPanelPlacement.midX(under: [(below, screen), (here, screen)], in: screen) == 1510, "a display below is another display")
        #expect(ItemsPanelPlacement.midX(under: [(.zero, screen), (nil, screen)], in: screen) == 1500)
    }

    @Test("The glass is as wide as the window at the bar, straight below it, and round at the bottom")
    func shape() {
        let rect = CGRect(x: 0, y: 0, width: 340, height: 600)
        let path = ItemsPanelPlacement.shape.path(in: rect)
        #expect(path.boundingRect.width == 340 && path.boundingRect.height == 600)
        #expect(path.contains(CGPoint(x: 21, y: 30)) && path.contains(CGPoint(x: 21, y: 570)), "the sides don't narrow")
        #expect(!path.contains(CGPoint(x: 10, y: 300)) && !path.contains(CGPoint(x: 22, y: 598)))
        #expect(ItemsPanelPlacement.shape.inset(by: 1).path(in: rect).contains(CGPoint(x: 170, y: 598)))
    }
}

@MainActor
@Suite("Opening and using the Your Items panel", .serialized, .scratchDefaults)
struct ItemsPanelTests {
    private let notes = CustomItemAction(kind: .file, target: "/tmp/Notes.txt", title: "Notes")
    private let workspace = NotificationCenter()

    /// A screen far below every real one, so nothing shows while the tests run.
    private static let frame = ItemsPanelPlacement.frame(
        under: 500, barBottom: -20000, in: CGRect(x: 0, y: -21000, width: 1000, height: 1000)
    )

    private final class Ran {
        var actions = [CustomItemAction]()
        var settings = 0
    }

    private func panel(_ items: [CustomMenuBarItem], ran: Ran) -> ItemsPanel {
        ItemsPanel(
            source: ItemsPanelSource(
                menuBarItems: { [] },
                groups: { [.init(name: "Home", items: items)] },
                icon: { _ in NSImage(systemSymbolName: "star", accessibilityDescription: nil) },
                badge: { _ in "3" },
                run: { ran.actions.append($0) },
                openSettings: { ran.settings += 1 }
            ),
            workspaceCenter: workspace,
            appCenter: NotificationCenter()
        )
    }

    private func open(_ panel: ItemsPanel) throws -> ItemsPanelWindow {
        panel.open(Self.frame, growingFrom: CGPoint(x: 500, y: -20000))
        return try #require(panel.window)
    }

    private func waitUntilClosed(_ window: NSWindow) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while window.isVisible, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        #expect(!window.isVisible)
    }

    @Test("The keyboard opens a menu item, then runs its action and closes the panel")
    func keyboard() async throws {
        let item = CustomMenuBarItem(name: "Work", click: .showMenu, actions: [notes])
        let ran = Ran()
        let panel = panel([item], ran: ran)
        let window = try open(panel)
        #expect(panel.isOpen && window.frame.maxY == -20000)
        let (down, enter) = try (IconPaneFixture.key(125), IconPaneFixture.key(36))

        #expect(panel.handle(enter) != nil, "Return without a row is left alone")
        #expect(panel.handle(down) == nil && panel.state.focus == item.id)
        #expect(panel.handle(enter) == nil && panel.state.expanded == [item.id])
        #expect(panel.isOpen && ran.actions.isEmpty)
        #expect(panel.handle(down) == nil && panel.handle(enter) == nil)
        #expect(ran.actions == [notes] && !panel.isOpen)
        await waitUntilClosed(window)
    }

    @Test("Escape and another app coming forward close it, and it opens fresh")
    func closes() async throws {
        let item = CustomMenuBarItem(name: "Notes", actions: [notes])
        let panel = panel([item], ran: Ran())
        let window = try open(panel)
        panel.state.focus = item.id
        #expect(try panel.handle(IconPaneFixture.key(0, "a")) != nil, "other keys aren't the panel's")
        #expect(try panel.handle(IconPaneFixture.key(53)) == nil)
        #expect(!panel.isOpen)
        await waitUntilClosed(window)

        #expect(try open(panel) === window && panel.state.focus == nil)
        workspace.post(name: NSWorkspace.didActivateApplicationNotification, object: nil)
        #expect(!panel.isOpen)
        await waitUntilClosed(window)
    }

    @Test("Without items it says so and offers Settings; with them it names each row, its group and its badge")
    func content() async throws {
        func texts(_ items: [CustomMenuBarItem], once text: String) async -> [String] {
            let source = panel(items, ran: Ran()).source
            let view = ItemsPanelView(source: source, state: ItemsPanelState(), press: { _ in }, openSettings: {})
            return await OffscreenRender(AnyView(view), size: CGSize(width: 400, height: 500)).texts(once: text)
        }
        #expect(await texts([], once: "Open Settings…").contains { $0.hasPrefix("No items yet") })
        let shown = await texts([CustomMenuBarItem(name: "Mail", actions: [notes])], once: "Mail")
        #expect(shown.contains { $0.contains("Mail") } && shown.contains { $0.contains("Home") })
    }
}
