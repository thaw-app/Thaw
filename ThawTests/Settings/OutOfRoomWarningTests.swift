//
//  OutOfRoomWarningTests.swift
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
@Suite("The Layout warning while macOS has no room for items", .serialized, .scratchDefaults)
struct OutOfRoomWarningTests {
    private static let size = CGSize(width: 560, height: 120)

    @Test("The message names the items when Thaw knows them")
    func message() {
        let unnamed = String(localized: OutOfRoomWarning.message(naming: []))
        let named = String(localized: OutOfRoomWarning.message(naming: ["Alpha", "Beta"]))
        #expect(!unnamed.contains("including"))
        #expect(named.contains("Alpha"))
        #expect(named.contains("Beta"))
    }

    @Test("Draws, and draws differently when it names items")
    func draws() throws {
        let plain = OffscreenRender(OutOfRoomWarning(hiddenItemNames: []).frame(width: Self.size.width), size: Self.size)
        let named = OffscreenRender(
            OutOfRoomWarning(hiddenItemNames: ["Alpha", "Beta"]).frame(width: Self.size.width),
            size: Self.size
        )
        let plainPixels = try plain.pixels()
        #expect(plainPixels.contains { $0 != 0 })
        #expect(try named.pixels() != plainPixels)
    }

    @Test("Move to Hidden shows only when the warning names items and the pane can move them")
    func offersMoveToHidden() async throws {
        #expect(!OutOfRoomWarning.offersMove(namedItems: [], canMove: true))
        #expect(!OutOfRoomWarning.offersMove(namedItems: ["Alpha"], canMove: false))
        #expect(OutOfRoomWarning.offersMove(namedItems: ["Alpha"], canMove: true))

        let appState = AppState()
        let bare = OffscreenRender(OutOfRoomWarning(hiddenItemNames: ["Alpha"]).frame(width: Self.size.width), size: Self.size)
        let withAction = OffscreenRender(
            OutOfRoomWarning(hiddenItemNames: ["Alpha"]).frame(width: Self.size.width).environment(appState),
            size: Self.size
        )
        let barePixels = try bare.pixels()
        await withAction.settle { (try? withAction.pixels()) != barePixels }
        #expect(try withAction.pixels() != barePixels, "the button is drawn")
        // No item is out of room in a fresh state, so the move has nothing to do.
        OutOfRoomWarning.moveNotDrawnItemsToHidden(appState: appState)
    }

    /// A manager with one Visible item, Alpha, that macOS is not drawing on the main display.
    private func managerWithUndrawnItem() -> MenuBarItemManager {
        let item = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.Alpha"), title: "Alpha", instanceIndex: 0),
            windowID: 1,
            ownerPID: 999_999,
            sourcePID: 999_999,
            bounds: CGRect(x: 100, y: 3, width: 24, height: 24),
            title: "Alpha",
            isOnScreen: true
        )
        var cache = MenuBarItemCache(displayID: CGMainDisplayID())
        cache[.visible] = [item]
        let manager = MenuBarItemManager()
        manager.itemCache = cache
        manager.itemsNotShownOnBarTags = [item.tag]
        return manager
    }

    @Test("The wait is the settle less the time the arrow has stayed, zero after that, and nothing without an arrow")
    func settleWait() {
        let now = ContinuousClock.now
        let settle = BarShortfall.outOfRoomSettle
        #expect(BarShortfall.outOfRoomWait(since: nil, now: now) == nil)
        #expect(BarShortfall.outOfRoomWait(since: now, now: now) == settle)
        #expect(BarShortfall.outOfRoomWait(since: now - .seconds(1), now: now) == settle - .seconds(1))
        #expect(BarShortfall.outOfRoomWait(since: now - settle, now: now) == .zero)
        #expect(BarShortfall.outOfRoomWait(since: now - .seconds(600), now: now) == .zero)
    }

    @Test("A new overflow counts only once it has stayed, and blames nothing on macOS meanwhile")
    func freshOverflowWaits() async {
        let manager = managerWithUndrawnItem()
        let presence = NativeOverflowPresence()
        var reported = BarShortfall()
        let render = OffscreenRender(
            Color.clear.modifier(OutOfRoomSync(itemInventory: manager.inventory, presence: presence) { reported = $0 }),
            size: Self.size
        )
        await render.settle { !reported.hiddenByMacOS.isEmpty }

        // Stamped ahead, so the settle can't run out while a busy machine catches up.
        let display = CGMainDisplayID()
        presence.refresh(displays: [display], now: .now + .seconds(3600)) { _ in true }
        await render.settle { reported.hiddenByMacOS.isEmpty }
        #expect(reported == BarShortfall(), "settling: neither out of room nor left off by macOS")

        presence.refresh(displays: [display]) { _ in false }
        presence.refresh(displays: [display], now: .now - BarShortfall.outOfRoomSettle + .milliseconds(100)) { _ in true }
        await render.settle { reported.isOutOfRoom }
        #expect(reported.namesNotDrawn == ["Alpha"], "once settled the warning names what macOS has no room for")
    }

    @Test("The watcher reports overflow on the bars' display, with the names, and clears when it ends")
    func watcherFollowsOverflow() async {
        let display = CGMainDisplayID()
        let manager = managerWithUndrawnItem()
        let presence = NativeOverflowPresence()

        var reported = BarShortfall(isOutOfRoom: true, namesNotDrawn: ["stale"])
        let render = OffscreenRender(
            Color.clear.modifier(OutOfRoomSync(itemInventory: manager.inventory, presence: presence) { reported = $0 }),
            size: Self.size
        )
        // With room on the bar, an undrawn Visible item is one macOS is leaving off.
        await render.settle { !reported.isOutOfRoom }
        #expect(reported.namesNotDrawn.isEmpty)
        #expect(reported.hiddenByMacOS == [.init(name: "Alpha", place: .ordinary)])

        // An arrow that has been there a while counts at once, as when the pane opens on a full bar.
        presence.refresh(displays: [display], now: .now - .seconds(60)) { _ in true }
        await render.settle { reported.isOutOfRoom }
        #expect(reported.namesNotDrawn == ["Alpha"])
        #expect(reported.hiddenByMacOS.isEmpty)

        manager.itemsNotShownOnBarTags = []
        await render.settle { reported.namesNotDrawn.isEmpty }
        #expect(reported.isOutOfRoom)

        presence.refresh(displays: [display]) { _ in false }
        await render.settle { !reported.isOutOfRoom }
        #expect(!reported.isOutOfRoom)
    }
}
