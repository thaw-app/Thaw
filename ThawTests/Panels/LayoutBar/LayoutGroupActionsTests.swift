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

@MainActor
@Suite("VoiceOver's moves inside a group", .serialized, .scratchDefaults)
struct LayoutGroupActionsTests {
    private typealias World = LayoutEditorWorld

    private static let leftInGroup = String(localized: "Move left in group", comment: "VoiceOver action that moves a Layout item one place among its group's items")
    private static let rightInGroup = String(localized: "Move right in group", comment: "VoiceOver action that moves a Layout item one place among its group's items")

    @Test("A group's items offer the moves inside it that lead somewhere, under every hiding method", arguments: [true, false])
    func groupActions(native: Bool) throws {
        let world = World()
        world.appState.itemManager.host.isNativeHidingActive = { native }
        world.seat(World.pair() + [World.item("Other")])
        let bar = LayoutBarScrollView(appState: world.appState, section: .visible, selection: LayoutSelectionModel { _ in })
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 48), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = bar
        try #require(bar.documentView?.subviews.lazy.compactMap { $0 as? LayoutBarContainer }.first).rebuildViews()
        window.layoutIfNeeded()
        let tiles = bar.arrangedViews.compactMap { $0 as? LayoutBarItemView }
        try #require(tiles.count == 3)
        let names = tiles.map { tile in LayoutBarKeyboard.groupActions(for: tile).map(\.name) }
        #expect(names == [[Self.rightInGroup], [Self.leftInGroup], []])
        #expect(tiles[0].accessibilityCustomActions()?.contains { $0.name == Self.rightInGroup } == true)
    }
}
