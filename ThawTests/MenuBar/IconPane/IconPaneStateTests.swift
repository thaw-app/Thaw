//
//  IconPaneStateTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Observation
import Testing
@testable import Thaw

/// The pane's selection, keys and layout as Punkto's panel has them, and the feed that reads its content.
@MainActor
@Suite("Icon pane state", .serialized, .scratchDefaults)
struct IconPaneStateTests {
    private typealias Fixture = IconPaneFixture

    private static func ids(_ names: String..., in content: IconPaneContent = Fixture.content()) throws -> Set<String> {
        try Set(names.map { try Fixture.app($0, in: content).id })
    }

    private static func selected(_ pane: IconPane) -> Set<String> {
        Set(pane.state.content.apps.map(\.id).filter(pane.state.selection.contains))
    }

    // MARK: Selection

    @Test("A click selects by Layout's rules and takes the keyboard's focus away")
    func click() throws {
        let state = IconPaneState()
        let content = Fixture.content()
        state.show(content)
        let wifi = try Fixture.app("WiFi", in: content)
        state.focus = .search
        state.click(wifi, kind: .replace)
        try state.click(Fixture.app("Other", in: content), kind: .toggle)
        #expect(state.focus == nil)
        #expect(state.selection.count == 2)
        state.click(wifi, kind: .toggle)
        #expect(try !state.selection.contains(wifi.id) && state.selection.contains(Fixture.app("Other", in: content).id))
    }

    @Test("A plain click on an app opens its item and clears the selection; ⌘- and ⇧-clicks select instead")
    func clickOpens() throws {
        let state = IconPaneState()
        let content = Fixture.content()
        state.show(content)
        let wifi = try Fixture.app("WiFi", in: content)
        let other = try Fixture.app("Other", in: content)
        #expect(state.press(wifi, kind: .toggle) == nil && state.press(other, kind: .toggle) == nil)
        #expect(state.selection.count == 2)
        state.focus = .search
        #expect(state.press(other, kind: .replace) == .openItem(other.item))
        #expect(state.selection.isEmpty && state.focus == nil)
    }

    @Test("Content read again keeps the selected apps still in their list, as Layout does")
    func showRetains() throws {
        let state = IconPaneState()
        let content = Fixture.content()
        state.show(content)
        try state.click(Fixture.app("WiFi", in: content), kind: .replace)
        try state.click(Fixture.app("Other", in: content), kind: .toggle)
        var moved = Fixture.bar
        moved[.visible]?.append(Fixture.other)
        moved[.hidden]?.removeAll { $0 == Fixture.other }
        state.show(Fixture.content(moved))
        #expect(Set(state.content.apps.map(\.id).filter(state.selection.contains)) == (try Self.ids("WiFi")))
    }

    @Test("The arrow keys select the app they land on, and with Shift add it to the selection")
    func arrowsSelect() throws {
        let pane = Fixture.pane(Fixture.content())
        #expect(pane.press(.down))
        #expect(try Self.selected(pane) == Self.ids("One+Two"))
        #expect(pane.press(.down, extending: true))
        #expect(try Self.selected(pane) == Self.ids("One+Two", "WiFi"))
        #expect(try pane.state.focus == .app(Fixture.app("WiFi", in: pane.state.content).id))
        #expect(pane.press(.down))
        #expect(try Self.selected(pane) == Self.ids("Battery"))
    }

    @Test("Escape clears a selection before it closes the pane")
    func escapeClears() throws {
        let pane = Fixture.pane(Fixture.content())
        try pane.state.click(Fixture.app("Other", in: pane.state.content), kind: .replace)
        #expect(pane.press(.escape))
        #expect(pane.state.selection.isEmpty)
        pane.press(.down)
        #expect(pane.press(.escape))
        #expect(pane.state.selection.isEmpty)
        #expect(pane.state.focus == nil)
        #expect(IconPaneKeys.result(for: .escape, focus: nil, content: pane.state.content, page: nil, optionDown: false) == .close)
    }

    @Test("Space moves the selection across lists, each app to its own target, and ⌘Z takes it back; Return with no app focused leaves it")
    func spaceFlipsSelection() async throws {
        var performed = [IconPaneCommand]()
        var undone = [[LayoutBatchMove]]()
        let content = Fixture.content()
        let pane = Fixture.pane(content, perform: { performed.append($0) }, undo: { undone.append($0) })
        let pair = try Fixture.app("One+Two", in: content)
        let other = try Fixture.app("Other", in: content)
        pane.state.click(pair, kind: .replace)
        pane.state.click(other, kind: .toggle)
        let flip = try #require(IconPaneArrange.flip([pair, other]))
        #expect(!pane.press(.enter))
        #expect(pane.press(.activate))
        await waitUntil {
            pane.state.undo != nil
        } tracking: {
            _ = pane.state.undo
        }
        #expect(performed == [flip])
        let restoring = pane.state.undo?.restoring
        #expect(restoring == IconPaneUndo.restoring(Set(Fixture.moves(flip).flatMap(\.itemIDs)), in: content.snapshot))
        #expect(try pane.press(#require(IconPaneKey(keyCode: 6, modifiers: .command))))
        #expect(undone == [restoring].compactMap(\.self) && pane.state.undo == nil)
    }

    @Test("Typing filters the apps in place; the keys and the selection keep to what's left, and Escape clears it first")
    func typingFilters() throws {
        var content = Fixture.content()
        content.itemNames[Fixture.wifi.uniqueIdentifier] = IconPaneContent.ItemNames(displayName: "Home Network", ownerName: "Control Center")
        let pane = Fixture.pane(content)
        let wifi = try Fixture.app("WiFi", in: content)
        let other = try Fixture.app("Other", in: content)
        pane.state.click(other, kind: .replace)
        #expect(try Fixture.type("network", into: pane))
        let shown = pane.state.shown.apps
        #expect(shown.contains(wifi) && !shown.contains(other), "WiFi is found by the name it was given")
        #expect(pane.state.selection.isEmpty, "an app the filter hides leaves the selection")
        let first = try #require(shown.first)
        #expect(pane.press(.down))
        #expect(pane.state.focus == .app(first.id))
        #expect(try pane.handle(Fixture.key(53, "\u{1B}")) == nil)
        #expect(pane.state.query.isEmpty && pane.state.shown.apps == content.apps)
        #expect(pane.state.focus == .app(first.id), "the first Escape only clears the filter")
    }

    @Test("While searching, the sidebar keeps only the sections with a match; under the icon every list stays")
    func searchingDropsEmptySections() throws {
        let content = Fixture.content()
        let wifi = try Fixture.app("WiFi", in: content)
        let pane = Fixture.pane(content)
        pane.state.filter("WiFi")
        #expect(pane.state.shown.sections == content.sections)
        pane.state.filter("")
        pane.state.frame = Fixture.sidebar
        pane.state.filter("WiFi")
        #expect(pane.state.shown.sections == [wifi.section])
        pane.state.filter("")
        #expect(pane.state.shown.sections == content.sections)
    }

    @Test("A move's undo is offered until it runs out, the next move starts or the pane closes")
    func undoOffer() async throws {
        let state = IconPaneState()
        let landed = LayoutBatchMove(itemIDs: [Fixture.other.uniqueIdentifier], section: .visible, placement: .end)
        let undo = try #require(IconPaneUndo(landed: [landed], before: Fixture.content().snapshot))
        let earlier = state.startMove()
        let later = state.startMove()
        state.offer(undo, forMove: earlier)
        #expect(state.undo == nil, "a move that lands after a later one began offers nothing")
        state.offer(undo, forMove: later, lifetime: .milliseconds(10))
        #expect(state.undo == undo)
        await waitUntil {
            state.undo == nil
        } tracking: {
            _ = state.undo
        }
        state.offer(undo, forMove: state.startMove())
        _ = state.startMove()
        #expect(state.undo == nil)
        state.offer(undo, forMove: state.startMove())
        state.reset()
        #expect(state.undo == nil && state.takeUndo() == nil)
    }

    // MARK: Icons

    private static func icon(_ name: String) throws -> IconPaneTarget {
        try .app(Fixture.app(name, in: Fixture.icons).id)
    }

    @Test("Among icons, Up and Down keep the column or land on a shorter line's last icon and cross lists; Left and Right stop at a list's ends", arguments: [
        ("V9", IconPaneKey.up, "V1"),
        ("V1", .down, "V9"),
        ("V3", .down, "V9"),
        ("V9", .down, "H1"),
        ("H2", .up, "V9"),
        ("V2", .left, "V1"),
        ("V0", .left, "V0"),
        ("H2", .right, "H2"),
    ])
    func iconKeys(from: String, key: IconPaneKey, expected: String) throws {
        let result = try IconPaneKeys.result(for: key, focus: Self.icon(from), content: Fixture.icons, page: nil, optionDown: false, layout: .icons)
        #expect(try result == .focus(Self.icon(expected)))
    }

    @Test("Up from the top line and Down from the bottom one leave the icons for the rows around them")
    func leaveGrid() throws {
        let result = { (focus: IconPaneTarget, key: IconPaneKey) in
            IconPaneKeys.result(for: key, focus: focus, content: Fixture.icons, page: nil, optionDown: false, layout: .icons)
        }
        #expect(try result(Self.icon("V0"), .up) == .focus(.quit))
        #expect(try result(Self.icon("H0"), .down) == .focus(.search))
        #expect(result(.search, .left) == .pass)
    }

    // MARK: Layout

    @Test("The layout and the pin are kept in Thaw's settings: unpinned, and a list under the icon and icons in a sidebar, until chosen")
    func preferencesPersist() {
        let state = IconPaneState()
        state.loadPreferences()
        #expect(state.appListLayout == .list && !state.isPinned)
        state.frame = Fixture.sidebar
        #expect(state.appListLayout == .icons)
        state.chooseAppListLayout(.list)
        state.setPinned(true)
        #expect(Defaults.string(forKey: .iconPaneAppListLayout) == PanelAppListLayout.list.rawValue)
        let reopened = IconPaneState()
        reopened.frame = state.frame
        reopened.loadPreferences()
        #expect(reopened.appListLayout == .list && reopened.isPinned, "a chosen list stays in a sidebar")
        Defaults.set("grid", forKey: .iconPaneAppListLayout)
        reopened.loadPreferences()
        #expect(reopened.appListLayout == .icons)
    }

    @Test("The pane opens under the icon until Settings chooses the sidebar, and choosing the menu keeps that")
    func placementPersists() {
        #expect(IconPaneState.storedPlacement() == .underIcon)
        let settings = GeneralSettings()
        settings.thawIconRightClick = .pane(.sidebar)
        settings.thawIconRightClick = .menu
        #expect(IconPaneState.storedPlacement() == .sidebar)
        #expect(Defaults.bool(forKey: .rightClickOpensMenu))
        let reloaded = GeneralSettings()
        reloaded.loadInitialState()
        #expect(reloaded.thawIconRightClick == .menu)
        reloaded.thawIconRightClick = .pane(.sidebar)
        #expect(!Defaults.bool(forKey: .rightClickOpensMenu))
        Defaults.set("floating", forKey: .iconPanePlacement)
        #expect(IconPaneState.storedPlacement() == .underIcon)
    }

    @Test("Opening clears what the last open left: focus, page, Option and the selection")
    func reset() throws {
        let state = IconPaneState()
        let content = Fixture.content()
        state.show(content)
        try state.click(Fixture.app("Other", in: content), kind: .replace)
        state.focus = .quit
        state.page = .profiles
        state.optionDown = true
        state.reset()
        #expect(state.selection.isEmpty && state.focus == nil && state.page == nil && !state.optionDown)
        #expect(state.content == content, "the content stays, so the next open changes only what changed")
    }

    // MARK: Feed

    @Observable
    final class Bar {
        var apps = 1
        var unread = 0
    }

    @Test("The feed reads once on open and again only when something it read changes, until it stops")
    func feed() async {
        let bar = Bar()
        var reads = 0
        var shown = [Int]()
        let feed = IconPaneFeed(read: {
            reads += 1
            var content = IconPaneContent()
            content.sections = Array(repeating: .visible, count: bar.apps)
            return content
        }, show: { shown.append($0.sections.count) })
        feed.start()
        #expect(reads == 1 && shown == [1])
        bar.unread += 1
        bar.apps = 2
        bar.apps = 3
        await Fixture.settle { reads > 1 }
        #expect(reads == 2, "changes in one turn are read once")
        #expect(shown == [1, 3])
        feed.stop()
        bar.apps = 4
        await Fixture.settle { reads > 2 }
        #expect(reads == 2)
        feed.start()
        #expect(reads == 2, "once it has read, a start reads after the pane draws")
        await Fixture.settle { reads > 2 }
        #expect(shown.last == 4)
        feed.stop()
        feed.start()
        feed.stop()
        await Fixture.settle { reads > 3 }
        #expect(reads == 3, "a start stopped before its deferred read reads nothing")
    }
}
