//
//  LayoutDashboardEditorTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("Layout window checkboxes and item editor", .serialized, .scratchDefaults)
struct LayoutDashboardEditorTests {
    private typealias World = LayoutEditorWorld

    private static func units(_ items: [MenuBarItem]) -> [LayoutSelection.Unit] {
        items.map { LayoutSelection.Unit(memberIDs: [$0.uniqueIdentifier], isSelectable: true) }
    }

    // MARK: Checkboxes

    @Test("Unchecking hides an item beside the divider, undoably; checking shows it beside the divider")
    func checkboxMovesAndUndoes() async {
        let world = World()
        let alpha = World.item("Alpha")
        let beta = World.item("Beta")
        world.seat([alpha], in: .visible)
        world.seat([beta], in: .hidden)
        var moves = [LayoutBatchMove]()
        let selection = World.recordingSelection { moves.append($0) }
        selection.update(Self.units([alpha]), in: .visible)
        selection.update(Self.units([beta]), in: .hidden)
        world.appState.layoutUndo.removeAllActions()

        LayoutItemVisibility.setShown(false, rowID: alpha.uniqueIdentifier, in: .visible, selection: selection, appState: world.appState)
        await waitUntil { !moves.isEmpty && world.appState.layoutUndo.canUndo }
        #expect(moves.first?.itemIDs == [alpha.uniqueIdentifier])
        #expect(moves.first?.section == .hidden)
        #expect(moves.first?.placement == .end, "next to the divider")
        #expect(world.appState.layoutUndo.canUndo, "the hide is in the shared history")

        selection.update(Self.units([beta]), in: .hidden)
        LayoutItemVisibility.setShown(true, rowID: beta.uniqueIdentifier, in: .hidden, selection: selection, appState: world.appState)
        await waitUntil { moves.count == 2 }
        #expect(moves.last?.itemIDs == [beta.uniqueIdentifier])
        #expect(moves.last?.section == .visible)
        #expect(moves.last?.placement == .start, "next to the divider")
    }

    @Test("An item macOS keeps in place has a locked checkbox that says why; a movable one doesn't")
    func lockedCheckbox() {
        let clock = World.item(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"))
        let alpha = World.item("Alpha")
        let reason = LayoutItemVisibility.lockReason(for: clock, in: .visible, experimentalSystemItemHiding: false)
        #expect(reason?.isEmpty == false)
        #expect(LayoutItemVisibility.lockReason(for: alpha, in: .visible, experimentalSystemItemHiding: false) == nil)
        #expect(LayoutItemVisibility.lockReason(for: alpha, in: .hidden, experimentalSystemItemHiding: false) == nil)
    }

    @Test("With several rows selected, one checkbox applies to them all; an unselected row moves alone")
    func checkboxAppliesToSelection() async {
        let world = World()
        let items = ["Alpha", "Beta", "Gamma"].map { World.item($0) }
        world.seat(items, in: .visible)
        var moves = [LayoutBatchMove]()
        let selection = World.recordingSelection { moves.append($0) }
        selection.update(Self.units(items), in: .visible)
        selection.click(items[0].uniqueIdentifier, in: .visible, kind: .replace)
        selection.click(items[2].uniqueIdentifier, in: .visible, kind: .toggle)

        LayoutItemVisibility.setShown(false, rowID: items[2].uniqueIdentifier, in: .visible, selection: selection, appState: world.appState)
        await waitUntil { !moves.isEmpty }
        #expect(moves.first?.itemIDs == [items[0], items[2]].map(\.uniqueIdentifier))

        selection.update(Self.units(items), in: .visible)
        selection.click(items[0].uniqueIdentifier, in: .visible, kind: .replace)
        selection.click(items[2].uniqueIdentifier, in: .visible, kind: .toggle)
        LayoutItemVisibility.setShown(false, rowID: items[1].uniqueIdentifier, in: .visible, selection: selection, appState: world.appState)
        await waitUntil { moves.count == 2 }
        #expect(moves.last?.itemIDs == [items[1].uniqueIdentifier])
    }

    // MARK: Editor

    @Test("The editor shows the selected item and its section, or a count and the shared section, or nothing")
    func editorContent() {
        let world = World()
        let alpha = World.item("Alpha")
        let beta = World.item("Beta")
        let gamma = World.item("Gamma")
        world.seat([alpha, beta], in: .visible)
        world.seat([gamma], in: .hidden)
        let cache = world.appState.itemManager.itemCache

        guard case .empty = LayoutItemEditorContent.make(selectedIDs: [], itemCache: cache) else {
            Issue.record("nothing selected shows the empty state")
            return
        }
        guard case let .single(item, section) = LayoutItemEditorContent.make(selectedIDs: [gamma.uniqueIdentifier], itemCache: cache) else {
            Issue.record("one item shows its fields")
            return
        }
        #expect(item.uniqueIdentifier == gamma.uniqueIdentifier)
        #expect(section == .hidden)

        guard case let .several(count, shared) = LayoutItemEditorContent.make(selectedIDs: [alpha, beta].map(\.uniqueIdentifier), itemCache: cache) else {
            Issue.record("several items show a count")
            return
        }
        #expect(count == 2)
        #expect(shared == .visible)
        guard case let .several(_, mixed) = LayoutItemEditorContent.make(selectedIDs: [alpha, gamma].map(\.uniqueIdentifier), itemCache: cache) else {
            Issue.record("several items show a count")
            return
        }
        #expect(mixed == nil, "no single section to show")
    }

    @Test("Selecting a folded item's stand-in edits it in its authored section")
    func editorResolvesStandIns() throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha], in: .visible)
        let cache = world.appState.itemManager.itemCache
        let standIn = try #require(LayoutAbsentItems.standIn(for: "com.example.folded:Item-0"))
        let listed: [MenuBarSectionName: [MenuBarItem]] = [.visible: [alpha], .hidden: [standIn]]

        guard case let .single(item, section) = LayoutItemEditorContent.make(
            selectedIDs: [standIn.uniqueIdentifier], listed: listed, itemCache: cache
        ) else {
            Issue.record("a stand-in shows its fields")
            return
        }
        #expect(item.uniqueIdentifier == standIn.uniqueIdentifier)
        #expect(section == .hidden)
        guard case let .several(count, mixed) = LayoutItemEditorContent.make(
            selectedIDs: [alpha, standIn].map(\.uniqueIdentifier), listed: listed, itemCache: cache
        ) else {
            Issue.record("a stand-in counts with the items selected beside it")
            return
        }
        #expect(count == 2)
        #expect(mixed == nil)
        guard case .empty = LayoutItemEditorContent.make(selectedIDs: [standIn.uniqueIdentifier], itemCache: cache) else {
            Issue.record("the cache alone has no stand-in")
            return
        }
    }

    @Test("The editor's app details: a running app by name, Apple's items as part of macOS")
    func appDetails() {
        let alpha = World.item("Alpha")
        let details = LayoutItemAppDetails(item: alpha)
        #expect(details.isRunning, "the test process owns the item")
        #expect(!details.isPartOfMacOS)
        #expect(details.name?.isEmpty == false)

        let wifi = World.item(MenuBarItemTag(namespace: .string("com.apple.menuextra.wifi"), title: "WiFi"))
        #expect(LayoutItemAppDetails(item: wifi).isPartOfMacOS)
    }

    @Test("A stand-in for a folded item finds its running app by bundle ID")
    func standInAppDetails() throws {
        let standIn = try #require(LayoutAbsentItems.standIn(for: "com.example.folded:Item-0"))
        let current = NSRunningApplication.current
        let found = LayoutItemAppDetails(item: standIn) { $0 == "com.example.folded" ? [current] : [] }
        #expect(found.isRunning)
        #expect(found.name == current.localizedName)
        #expect(!LayoutItemAppDetails(item: standIn) { _ in [] }.isRunning, "an app that quit is not running")
    }

    @Test("An item's place counts from the left of its section, and its width is in whole points")
    func itemFacts() {
        let alpha = World.item("Alpha")
        let beta = World.item("Beta")
        #expect(LayoutItemFacts.position(of: beta, in: [alpha, beta]) == String(localized: "\(2) of \(2)"))
        #expect(LayoutItemFacts.position(of: beta, in: [alpha]) == nil, "the section doesn't list it")
        #expect(LayoutItemFacts.width(of: alpha) == "24 pt")
        #expect(!LayoutItemFacts.hidesThroughSystemSwitch(alpha))
    }

    @Test("An app macOS places as a whole gets a note and a move of all its items; any other item gets neither")
    func appWideMoves() {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha], in: .visible)
        #expect(LayoutAppWideMoves.make(for: alpha, appState: world.appState) == nil)

        let override = AppWideOverride.hiddenWithApp(.alwaysHidden)
        let appWide = LayoutAppWideMoves(override: override, item: alpha, appState: world.appState)
        let appName = alpha.sourceApplication?.localizedName ?? alpha.displayName
        #expect(appWide.note == override.menuNote(appName: appName))
        #expect(appWide.moves.count == 2)
        #expect(appWide.moves.first?.title.contains(MenuBarSectionName.visible.localizedName) == true)
        #expect(appWide.moves.last?.title.contains(MenuBarSectionName.alwaysHidden.localizedName) == true)
    }

    @Test("Show When Their Icons Change reads as on only when every selected item has it")
    func revealsAll() {
        let identifiers = [World.item("Alpha"), World.item("Beta")].map(\.tag.tagIdentifier)
        defer { identifiers.forEach { MenuBarItemAlertReveals.setEnabled(false, for: $0) } }
        #expect(!LayoutSelectionActions.revealsAll([]))
        MenuBarItemAlertReveals.setEnabled(true, for: identifiers[0])
        #expect(!LayoutSelectionActions.revealsAll(identifiers))
        MenuBarItemAlertReveals.setEnabled(true, for: identifiers[1])
        #expect(LayoutSelectionActions.revealsAll(identifiers))
    }

    // MARK: Editor controls

    private func editor(_ world: World, selecting items: [MenuBarItem]) -> OffscreenRender<AnyView> {
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update(Self.units(items), in: .visible)
        selection.select(items.map(\.uniqueIdentifier))
        return OffscreenRender(
            settingsPage: LayoutItemEditor(selection: selection),
            appState: world.appState,
            size: CGSize(width: 420, height: 600)
        )
    }

    @Test("With several items selected the editor groups them and shows them all when their icons change")
    func severalItems() async throws {
        let world = World()
        let items = ["Alpha", "Beta"].map { World.item($0) }
        world.seat(items, in: .visible)
        let groups = world.appState.itemGroupManager
        let page = editor(world, selecting: items)
        #expect(await page.texts(once: "2 items selected").contains { $0.contains("2 items selected") })

        let reveal = try #require(page.elements().first { OffscreenAccessibility.role(of: $0) == .checkBox })
        OffscreenAccessibility.press(reveal)
        let identifiers = items.map(\.tag.tagIdentifier)
        await page.settle(within: .seconds(10)) { LayoutSelectionActions.revealsAll(identifiers) }
        #expect(LayoutSelectionActions.revealsAll(identifiers))

        try page.press("Group")
        await page.settle(within: .seconds(10)) { !groups.groupSet.groups.isEmpty }
        #expect(groups.groupSet.groups.map(\.memberIdentifiers) == [items.map(\.uniqueIdentifier)])
    }

    @Test("Return in the name field saves the name, and undo puts the old one back in the field too")
    func renamesFromTheField() async throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha], in: .visible)
        let page = editor(world, selecting: [alpha])
        let nameField = { page.views(NSTextField.self).first { $0.isEditable } }
        await page.settle(within: .seconds(10)) { nameField() != nil }

        let field = try #require(nameField())
        page.type("Renamed", into: field)
        page.submit(field)
        await page.settle(within: .seconds(10)) { alpha.customName == "Renamed" }
        #expect(alpha.customName == "Renamed")

        world.appState.layoutUndo.undo()
        #expect(alpha.customName == nil)
        await page.settle(within: .seconds(10)) { nameField()?.stringValue.isEmpty == true }
        #expect(nameField()?.stringValue.isEmpty == true)
    }

    @Test("Apple's item reads as part of macOS and offers no app to open")
    func appleItemHasNoApp() async {
        let world = World()
        let wifi = World.item(MenuBarItemTag(namespace: .string("com.apple.menuextra.wifi"), title: "WiFi"))
        world.seat([wifi], in: .visible)
        let page = editor(world, selecting: [wifi])
        #expect(await page.texts(once: "Part of macOS").contains("Part of macOS"))
        #expect(page.elements(role: .button, label: "Open App").isEmpty)
    }
}
