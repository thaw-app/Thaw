//
//  LayoutBarAccessibilityTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// What the Layout bars tell VoiceOver and take from the keyboard, locked and not. Nothing here commits a move.
@MainActor
@Suite("Layout bar accessibility", .serialized, .scratchDefaults)
struct LayoutBarAccessibilityTests {
    private typealias World = LayoutEditorWorld

    /// A bar in an offscreen window, and its tiles left to right.
    private func bar(_ items: [MenuBarItem], native: Bool = false) throws -> (world: World, window: NSWindow, bar: LayoutBarScrollView, tiles: [LayoutBarItemView]) {
        let world = World()
        world.appState.itemManager.host.isNativeHidingActive = { native }
        world.seat(items)
        let bar = LayoutBarScrollView(appState: world.appState, section: .visible, selection: LayoutSelectionModel { _ in })
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 48), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = bar
        try #require(bar.documentView?.subviews.lazy.compactMap { $0 as? LayoutBarContainer }.first).rebuildViews()
        window.layoutIfNeeded()
        return (world, window, bar, bar.arrangedViews.compactMap { $0 as? LayoutBarItemView })
    }

    private func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
        ))
    }

    @Test("A locked bar's tiles read as dimmed, offer no moves and open nothing; editing brings them back")
    func lockedTiles() throws {
        let (_, _, bar, tiles) = try bar(["A", "B"].map(World.item))
        try #require(tiles.count == 2)
        #expect(tiles[0].isAccessibilityEnabled())
        #expect(tiles[0].accessibilityCustomActions()?.isEmpty == false)

        bar.isEditable = false
        #expect(!tiles[0].isAccessibilityEnabled())
        #expect(tiles[0].accessibilityCustomActions()?.isEmpty == true)
        _ = tiles[0].accessibilityPerformPress()
        #expect(tiles[0].window?.childWindows?.isEmpty ?? true)

        bar.isEditable = true
        #expect(tiles[0].isAccessibilityEnabled())
        #expect(tiles[0].accessibilityCustomActions()?.isEmpty == false)
    }

    @Test("The arrow keys look around a locked bar, and its other keys do nothing")
    func lockedKeys() throws {
        let (_, window, bar, tiles) = try bar(["A", "B", "C"].map(World.item))
        try #require(tiles.count == 3)
        bar.isEditable = false
        window.makeFirstResponder(tiles[0])
        #expect(try LayoutBarKeyboard.handle(key(124), in: tiles[0]))
        #expect(window.firstResponder === tiles[1])
        #expect(try LayoutBarKeyboard.handle(key(119), in: tiles[1]))
        #expect(window.firstResponder === tiles[2])
        #expect(try !LayoutBarKeyboard.handle(key(123, .option), in: tiles[2]))
        #expect(try !LayoutBarKeyboard.handle(key(123, [.option, .shift]), in: tiles[2]))
        #expect(try !LayoutBarKeyboard.handle(key(49), in: tiles[2]))
    }

    @Test("Locked bars are dimmed less under Increase Contrast")
    func dim() {
        #expect(LayoutLockedDim.opacity(isLocked: false, increasedContrast: false) == 1)
        #expect(LayoutLockedDim.opacity(isLocked: true, increasedContrast: false) < LayoutLockedDim.opacity(isLocked: true, increasedContrast: true))
    }
}
