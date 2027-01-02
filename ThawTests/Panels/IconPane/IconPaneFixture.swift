//
//  IconPaneFixture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// Bars, snapshots and pane content the icon pane tests share.
@MainActor
enum IconPaneFixture {
    static let pairOne = ItemsFixture.item("One", bundle: "com.example.Pair")
    static let pairTwo = ItemsFixture.item("Two", bundle: "com.example.Pair")
    static let wifi = ItemsFixture.item("WiFi", tag: MenuBarItemTag(namespace: .controlCenter, title: "WiFi", instanceIndex: 0))
    static let battery = ItemsFixture.item("Battery", tag: MenuBarItemTag(namespace: .controlCenter, title: "Battery", instanceIndex: 0))
    static let other = ItemsFixture.item("Other")
    static let divider = ItemsFixture.item("Divider", tag: .hiddenControlItem)

    /// Pair spans Visible and Hidden; Always Hidden is on and empty.
    static let bar: [MenuBarSectionName: [MenuBarItem]] = [
        .visible: [pairOne, wifi, battery],
        .hidden: [divider, pairTwo, other],
        .alwaysHidden: [],
    ]

    /// count single-item apps, named prefix0, prefix1 and so on.
    static func items(_ count: Int, prefix: String) -> [MenuBarItem] {
        (0 ..< count).map { ItemsFixture.item("\(prefix)\($0)") }
    }

    /// Every item assignable everywhere and reorderable unless listed, each in its own group unless listed.
    static func snapshot(
        _ bar: [MenuBarSectionName: [MenuBarItem]],
        groups: [MenuBarItem: String] = [:],
        assignable: [MenuBarItem: Set<MenuBarSectionName>] = [:],
        fixed: Set<MenuBarItem> = []
    ) -> LayoutBatchMoveSnapshot {
        LayoutBatchMoveSnapshot(sections: bar.mapValues { items in
            items.map {
                LayoutBatchMoveTests.entry(
                    $0.uniqueIdentifier,
                    control: $0.isControlItem,
                    group: groups[$0],
                    assignable: assignable[$0] ?? Set(MenuBarSectionName.allCases),
                    reordersInVisible: !fixed.contains($0)
                )
            }
        })
    }

    static func apps(_ bar: [MenuBarSectionName: [MenuBarItem]], snapshot: LayoutBatchMoveSnapshot? = nil) -> [IconPaneApp] {
        IconPaneApp.apps(
            in: bar,
            snapshot: snapshot ?? Self.snapshot(bar),
            name: { $0.map(\.tag.title).joined(separator: "+") },
            lockReason: { item, _ in "\(item.tag.title) stays" }
        )
    }

    /// The bar as the pane lists it, with nothing else in the pane.
    static func content(_ bar: [MenuBarSectionName: [MenuBarItem]] = bar, snapshot: LayoutBatchMoveSnapshot? = nil) -> IconPaneContent {
        let snapshot = snapshot ?? Self.snapshot(bar)
        var content = IconPaneContent()
        content.sections = MenuBarSectionName.allCases.filter { bar[$0] != nil }
        content.snapshot = snapshot
        content.apps = apps(bar, snapshot: snapshot)
        return content
    }

    /// The bar with Hidden's switch on, Always Hidden's held by another setting, and every tool's switch off.
    static var switches: IconPaneContent {
        var content = Self.content()
        content.sectionToggles = [
            .init(name: .hidden, isHidden: true, isEnabled: true, shortcut: nil),
            .init(name: .alwaysHidden, isHidden: true, isEnabled: false, shortcut: nil),
        ]
        content.swapBar = false
        content.swapped = false
        content.zenMode = false
        return content
    }

    /// Ten visible icons over two lines of eight, three hidden ones, and an empty Always Hidden.
    static let icons = content([
        .visible: items(10, prefix: "V"),
        .hidden: items(3, prefix: "H"),
        .alwaysHidden: [],
    ])

    /// A sidebar under an icon at the top of a 1000 × 800 screen.
    static let sidebar = IconPane.frame(.sidebar, under: CGRect(x: 500, y: 800, width: 24, height: 24), in: CGRect(x: 0, y: 0, width: 1000, height: 800))

    static func app(_ name: String, in content: IconPaneContent) throws -> IconPaneApp {
        try #require(content.apps.first { $0.name == name })
    }

    /// A pane that runs nothing, with content shown as an open would show it. Moves and opened items go to perform,
    /// and the moves all land; undoes go to undo. It hears app, Space and display changes only from the centers
    /// given, so the Mac's own don't close it mid-test.
    static func pane(
        _ content: IconPaneContent,
        perform: @escaping (IconPaneCommand) -> Void = { _ in /* Nothing runs. */ },
        undo: @escaping ([LayoutBatchMove]) -> Void = { _ in /* Nothing moves. */ },
        workspace: NotificationCenter = NotificationCenter(),
        app: NotificationCenter = NotificationCenter()
    ) -> IconPane {
        let pane = IconPane(source: IconPaneSource(
            content: { content },
            refusal: { nil },
            perform: perform,
            picture: { _, _ in AnyView(EmptyView()) },
            move: { moves, names in
                perform(.move(moves, names: names))
                return moves
            },
            undo: undo,
            open: { item, _ in perform(.openItem(item)) }
        ), workspaceCenter: workspace, appCenter: app)
        pane.state.show(content)
        return pane
    }

    /// A key as the pane's key monitor hears it.
    static func key(_ keyCode: UInt16, _ characters: String = "", type: NSEvent.EventType = .keyDown, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
        ))
    }

    /// Types text into pane as the key monitor hears it. True when the pane took every key.
    @discardableResult
    static func type(_ text: String, into pane: IconPane) throws -> Bool {
        try text.allSatisfy { try pane.handle(key(0, String($0))) == nil }
    }

    /// Lets queued main-actor work run until condition holds, or fifty turns pass.
    static func settle(until condition: () -> Bool) async {
        for _ in 0 ..< 50 where !condition() {
            await Task.yield()
        }
    }

    /// The moves a move command makes, or none for any other command.
    static func moves(_ command: IconPaneCommand?) -> [LayoutBatchMove] {
        guard case let .move(moves, _)? = command else { return [] }
        return moves
    }
}
