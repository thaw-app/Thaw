//
//  ThawBarSourceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import os
import Testing
@testable import Thaw
@testable import ThawBar

/// A Thaw Bar item asks its source to open it and for its menu, so the bar never reaches into the app.
@MainActor
@Suite("Thaw Bar item through its source", .serialized, .scratchDefaults, .timeLimit(.minutes(1)))
struct ThawBarItemThroughSourceTests {
    private typealias World = LayoutEditorWorld

    private nonisolated struct Open: Equatable {
        let entry: ThawBarEntry
        let button: CGMouseButton
        let display: CGDirectDisplayID
    }

    @MainActor
    private final class RecordingSource: ThawBarSource {
        let opens: AsyncStream<Open>
        private let openContinuation: AsyncStream<Open>.Continuation
        var menu: NSMenu?
        private(set) var menuRequests: [ThawBarEntry] = []

        init() {
            (opens, openContinuation) = AsyncStream.makeStream()
        }

        let hasFoundItems = true
        let canShowPictures = true

        func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
            []
        }

        func picture(for _: ThawBarEntry) -> MenuBarItemDisplayImage? {
            nil
        }

        func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool {
            openContinuation.yield(Open(entry: entry, button: button, display: display))
            return true
        }

        func menu(for entry: ThawBarEntry) -> NSMenu? {
            menuRequests.append(entry)
            return menu
        }

        func name(for entry: ThawBarEntry) -> String {
            entry.item.title ?? entry.id
        }

        var emptyState: ThawBarEmptyState? {
            nil
        }

        var failureAction: ThawBarAction? {
            nil
        }
    }

    private let world = World()
    /// Kept here, because a click holds its host weakly and does nothing once it's gone.
    private let host: ThawBarAppHost
    private let source = RecordingSource()
    private let entry = ThawBarEntry(item: World.item("Alpha"))

    init() {
        host = ThawBarAppHost(appState: world.appState)
    }

    private var view: ThawBarItemView {
        ThawBarItemView(
            source: source,
            host: host,
            entry: entry,
            section: .hidden,
            displayID: 7,
            sizing: ThawBarItemSize(fittingHeight: 22),
            tooltipDelay: 60,
            displayImage: nil
        )
    }

    @Test("A click opens the entry through the source, with its button and the bar's display")
    func clickOpensThroughSource() async {
        view.clickAction(with: .right)()
        var opens = source.opens.makeAsyncIterator()
        #expect(await opens.next() == Open(entry: entry, button: .right, display: 7))
    }

    @Test("Option-right-click shows the source's menu for the entry, or the app's own when it has none")
    func menuComesFromSource() {
        #expect(view.thawMenuProvider() == nil)
        let menu = NSMenu()
        source.menu = menu
        #expect(view.thawMenuProvider() === menu)
        #expect(source.menuRequests == [entry, entry])
    }
}

/// Thaw's source: the item manager's items, its click, and the menu Layout and search offer.
@MainActor
@Suite("Thaw's Thaw Bar source", .serialized, .scratchDefaults)
struct ThawBarItemSourceTests {
    private typealias World = LayoutEditorWorld

    @Test("Lists a section's items, or an open folder's members in folder order")
    func listsSectionOrFolder() {
        let world = World()
        let items = ["Alpha", "Beta", "Gamma"].map(World.item)
        world.seat(items, in: .hidden)
        let section = ThawBarItemSource(appState: world.appState, section: .hidden)
        #expect(section.entries(on: CGMainDisplayID()) == items.map(ThawBarEntry.init))

        let members = [items[2], items[0]].map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }
        let folder = ThawBarItemSource(appState: world.appState, section: .hidden, folderMembers: members)
        #expect(folder.entries(on: CGMainDisplayID()).map(\.item) == [items[2], items[0]])
    }

    @Test("Has found items once the item cache holds any")
    func foundItemsFollowTheCache() {
        let world = World()
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        #expect(!source.hasFoundItems)
        world.seat([World.item("Alpha")], in: .visible)
        #expect(source.hasFoundItems, "items in another section still mean the menu bar has been read")
    }

    @Test("A picture is the item's capture, or its icon until one is taken, and the bar redraws when one lands")
    func picturesFollowTheCache() throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha], in: .hidden)
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        let entry = ThawBarEntry(item: alpha)
        guard case .icon = source.picture(for: entry) else {
            Issue.record("an item without a capture should show its icon")
            return
        }
        #expect(source.canShowPictures, "icons stand in, so missing captures don't block the bar")

        let redrew = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = source.picture(for: entry)
        } onChange: {
            redrew.withLock { $0 = true }
        }
        let glyph = try ItemsFixture.glyph(width: 16, height: 16)
        world.appState.imageCache.setCapture(glyph, for: alpha.tag)
        #expect(redrew.withLock { $0 })
        guard case let .capture(capture) = source.picture(for: entry) else {
            Issue.record("a usable capture should replace the icon")
            return
        }
        #expect(capture as? MenuBarItemGlyphCapture == glyph)
    }

    @Test("An item opened before the section controller is set up reports that it didn't open")
    func openWithoutSetup() async {
        let world = World()
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        let opened = await source.open(ThawBarEntry(item: World.item("Alpha")), with: .left, on: CGMainDisplayID())
        #expect(!opened)
    }

    @Test("Option-right-click offers Thaw's item menu, ending with a way into Layout settings")
    func offersThawsMenu() throws {
        let world = World()
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        let menu = try #require(source.menu(for: ThawBarEntry(item: World.item("Alpha"))))
        #expect(menu.items.last?.title == String(localized: "Open Layout Settings…"))
    }
}
