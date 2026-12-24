//
//  LayoutGroupActionsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw
import ThawUI

@MainActor
@Suite("Moves inside a group on a Layout bar", .serialized, .scratchDefaults)
struct LayoutGroupActionsTests {
    private typealias World = LayoutEditorWorld

    private static let leftInGroup = String(localized: "Move left in group", comment: "VoiceOver action that moves a Layout item one place among its group's items")
    private static let rightInGroup = String(localized: "Move right in group", comment: "VoiceOver action that moves a Layout item one place among its group's items")

    /// A bar in an offscreen window with a group of two items and one loose item, after the group unless looseFirst.
    @MainActor
    private struct Bar {
        let world = World()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 48), styleMask: .borderless, backing: .buffered, defer: false)
        let container: LayoutBarContainer
        let tiles: [LayoutBarItemView]

        init(native: Bool = true, looseFirst: Bool = false) throws {
            world.appState.itemManager.host.isNativeHidingActive = { native }
            world.seat(looseFirst ? [World.item("Other")] + World.pair() : World.pair() + [World.item("Other")])
            let bar = LayoutBarScrollView(appState: world.appState, section: .visible, selection: LayoutSelectionModel { _ in })
            window.isReleasedWhenClosed = false
            window.contentView = bar
            container = try #require(bar.documentView?.subviews.lazy.compactMap { $0 as? LayoutBarContainer }.first)
            container.rebuildViews()
            window.layoutIfNeeded()
            tiles = bar.arrangedViews.compactMap { $0 as? LayoutBarItemView }
            try #require(tiles.count == 3)
        }

        func press(_ code: KeyCode, _ flags: NSEvent.ModifierFlags, on tile: LayoutBarItemView) throws -> Bool {
            window.makeFirstResponder(tile)
            return try LayoutBarKeyboard.handle(#require(NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: UInt16(code.rawValue)
            )), in: tile)
        }
    }

    @Test("A group's items offer the moves inside it that lead somewhere, under every hiding method", arguments: [true, false])
    func groupActions(native: Bool) throws {
        let tiles = try Bar(native: native).tiles
        let names = tiles.map { tile in LayoutBarKeyboard.groupActions(for: tile).map(\.name) }
        #expect(names == [[Self.rightInGroup], [Self.leftInGroup], []])
        #expect(tiles[0].accessibilityCustomActions()?.contains { $0.name == Self.rightInGroup } == true)
    }

    @Test("Option-Shift-Left on a group's first item leaves the group where it is, and a plain arrow still steps focus")
    func keys() throws {
        let bar = try Bar(looseFirst: true)
        let before = bar.container.arrangedViews
        #expect(try bar.press(.leftArrow, [.option, .shift], on: bar.tiles[1]))
        #expect(bar.container.arrangedViews == before)
        #expect(!bar.world.appState.layoutUndo.canUndo, "Option-Left alone would have moved the group past the loose item")
        #expect(bar.window.firstResponder === bar.tiles[1])
        #expect(try bar.press(.rightArrow, [], on: bar.tiles[1]))
        #expect(bar.window.firstResponder === bar.tiles[2])
    }

    @Test("A move VoiceOver runs inside a group hands over the new order and can be undone")
    func action() throws {
        let bar = try Bar()
        let controller = RecordingSectionController()
        bar.world.appState.menuBarManager.sectionController = controller
        let action = try #require(LayoutBarKeyboard.groupActions(for: bar.tiles[0]).first)
        #expect(action.handler?() == true)
        #expect(controller.sectionOrderCalls.last?.1 == [bar.tiles[1], bar.tiles[0], bar.tiles[2]].map(\.item.uniqueIdentifier))
        #expect(bar.world.appState.layoutUndo.canUndo)
    }

    @Test("A move VoiceOver still holds does nothing once its item has left the bar")
    func staleAction() throws {
        let bar = try Bar()
        let action = try #require(LayoutBarKeyboard.groupActions(for: bar.tiles[0]).first)
        bar.container.arrangedViews = Array(bar.container.arrangedViews.dropFirst())
        bar.tiles[0].removeFromSuperview()
        #expect(action.handler?() == false, "VoiceOver hears that nothing moved")
        #expect(bar.container.arrangedViews == [bar.tiles[1], bar.tiles[2]])
        #expect(!bar.world.appState.layoutUndo.canUndo)
    }

    @Test("A dragged item moves alone inside its group, and takes the whole group along once it has left")
    func dragUnits() throws {
        let bar = try Bar()
        let (first, second, other) = (bar.tiles[0], bar.tiles[1], bar.tiles[2])
        first.oldContainerInfo = (bar.container, 0)
        #expect(bar.container.groupDragUnit(of: first, at: first.frame.midX) == [first])
        #expect(!first.movesGroupWhole)

        // Rearranged inside the group and then dragged out of it: the group's order is put back first.
        bar.container.arrangedViews = [second, first, other]
        #expect(bar.container.groupDragUnit(of: first, at: 10000) == nil)
        #expect(bar.container.arrangedViews == [first, second, other])
        #expect(first.movesGroupWhole)
        #expect(bar.container.groupDragUnit(of: first, at: first.frame.midX) == [first, second], "the group stays whole until the drop")

        #expect(bar.container.groupDragUnit(of: other, at: 10000) == [other])
    }
}
