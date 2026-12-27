//
//  LeadingBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("Bar after the app's menus", .serialized, .scratchDefaults)
struct LeadingBarTests {
    @Test("Items that don't fit leave from the end, and a button takes their place")
    func fitting() throws {
        let widths: [CGFloat] = [30, 40, 50]
        let whole = try #require(ThawBarRowFit.best(widths: widths, spacing: 2, room: 1000))
        #expect((whole.count, whole.hidesSome, whole.width) == (3, false, 132))
        let short = try #require(ThawBarRowFit.best(widths: widths, spacing: 2, room: 131))
        #expect((short.count, short.hidesSome, short.width) == (2, true, 104))
        #expect(ThawBarRowFit.best(widths: widths, spacing: 2, room: 61) == nil)
        #expect(ThawBarRowFit.best(widths: [], spacing: 2, room: 1000) == nil)
    }

    @Test("Its room starts after the menus and ends before the first item on its own display")
    func placement() {
        let display = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let room = ThawBarMenuBarRoom(slot: 40 ... 900, coveredMenus: CGRect(x: 40, y: 0, width: 260, height: 30))
        func find(_ items: [CGRect]) -> LeadingBarPlacement {
            LeadingBarPlacement(room: room, display: display, itemFrames: items)
        }
        let open = find([CGRect(x: 1310, y: 0, width: 30, height: 30)])
        #expect(open.room == CGRect(x: 300, y: 0, width: 600, height: 30))
        #expect(open.frame(width: 120) == CGRect(x: 300, y: 0, width: 120, height: 30))
        #expect(find([CGRect(x: 500, y: 0, width: 30, height: 30)]).room.width == 200)
        #expect(find([CGRect(x: 290, y: 0, width: 30, height: 30)]).room.width == 0)
    }

    @Test("The row draws as wide as its fit, with and without the button")
    func rowWidth() throws {
        let screen = try #require(NSScreen.screens.first)
        let appState = AppState()
        let host = ThawBarAppHost(appState: appState)
        let source = RowSource(count: 4)
        for room in [1000, 80] as [CGFloat] {
            let fit = try #require(ThawBarRow.widths(of: source, host: host, on: screen).fit(in: room))
            #expect(fit.hidesSome == (room == 80))
            let row = ThawBarRow(source: source, host: host, section: .hidden, screen: screen, fit: fit) {}
            #expect(NSHostingView(rootView: row).fittingSize.width == fit.width)
        }
    }

    @Test("Pictures that trade widths fit differently, though the whole row stays as wide")
    func widthsTraded() {
        let before = ThawBarRowWidths(items: [30, 40, 50], spacing: 2)
        let after = ThawBarRowWidths(items: [60, 40, 20], spacing: 2)
        #expect(before != after)
        #expect(before.fit(in: 1000) == after.fit(in: 1000))
        #expect(before.fit(in: 110)?.count == 2)
        #expect(after.fit(in: 110)?.count == 1)
    }

    @Test("A menu bar that hides itself has no room")
    func hiddenMenuBar() async throws {
        let screen = try #require(NSScreen.screens.first)
        let appState = AppState()
        appState.menuBarManager.isMenuBarHiddenBySystemUserDefaults = true
        #expect(await ThawBarMenuBarRoom.read(on: screen, appState: appState) == nil)
    }

    @Test("The shape behind the menus reaches around the bar, and lets go of it")
    func shape() {
        let menus = MenuBarApplicationMenuFrame { _ in nil }
        menus.update(CGRect(x: 0, y: 0, width: 300, height: 30))
        menus.barWidth = 120
        #expect(menus.frame?.maxX == 420)
        #expect(menus.captureEnd == 300)
        menus.barWidth = 0
        #expect(menus.frame?.maxX == 300)
    }

    @Test("Its switch is saved, and what an earlier build saved beside it is ignored")
    func store() throws {
        let store = LeadingBarStore()
        store.contents.isEnabled = true
        #expect(LeadingBarStore().contents.isEnabled)
        store.contents.isEnabled = false
        #expect(!LeadingBarStore().contents.isEnabled)
        let old = Data(#"{"isEnabled":true,"showsProfiles":true,"shortcuts":[]}"#.utf8)
        #expect(try JSONDecoder().decode(LeadingBarContents.self, from: old).isEnabled)
        #expect(NSHostingView(rootView: LeadingBarSection(store: store)).fittingSize.height > 0)
    }
}

@MainActor
private final class RowSource: ThawBarSource {
    let items: [ThawBarEntry]

    init(count: Int) {
        items = (0 ..< count).map { ThawBarEntry(item: ItemsFixture.item("Item \($0)", bundle: "com.example", x: CGFloat($0), windowID: CGWindowID($0 + 1))) }
    }

    var hasFoundItems: Bool { true }
    var canShowPictures: Bool { true }

    var emptyState: ThawBarEmptyState? { nil }
    var failureAction: ThawBarAction? { nil }

    func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
        items
    }

    func picture(for _: ThawBarEntry) -> MenuBarItemDisplayImage? {
        .icon(NSImage(size: NSSize(width: 20, height: 20), flipped: false) { _ in true })
    }

    func open(_: ThawBarEntry, with _: CGMouseButton, on _: CGDirectDisplayID) async -> Bool {
        false
    }

    func menu(for _: ThawBarEntry) -> NSMenu? {
        nil
    }

    func name(for entry: ThawBarEntry) -> String {
        entry.id
    }
}
