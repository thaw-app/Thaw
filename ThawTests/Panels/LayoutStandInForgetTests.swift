//
//  LayoutStandInForgetTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Forget Item in Layout")
struct LayoutStandInForgetTests {
    private func item(_ identifier: String, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        let parts = identifier.split(separator: ":", maxSplits: 1).map(String.init)
        return ItemsFixture.item(parts[1], bundle: parts[0], x: x, windowID: windowID)
    }

    @Test("Forgetting a stand-in drops its identifier from every authored order")
    func forgetDropsTheIdentifier() {
        let stale = "com.example.app:Item-0"
        let controller = RecordingSectionController(order: [
            .visible: ["com.example.app:Item-1", stale],
            .hidden: [stale, "com.example.other:Item-0"],
            .alwaysHidden: ["com.example.third:Item-0"],
        ])
        controller.commitsOrders = true
        controller.forgetAuthoredIdentifier(stale)
        #expect(controller.sectionItemOrder[.visible] == ["com.example.app:Item-1"])
        #expect(controller.sectionItemOrder[.hidden] == ["com.example.other:Item-0"])
        #expect(controller.sectionItemOrder[.alwaysHidden] == ["com.example.third:Item-0"])
        #expect(controller.identifierOrderCalls.count == 2, "a section without it is left alone")
    }

    @Test("Forget Item is offered only for an identifier unseen since its app launched and not concealed by overflow")
    func forgetIsOfferedOnlyForGoneIdentifiers() {
        let thawStarted = Date(timeIntervalSince1970: 1000)
        let appLaunched = Date(timeIntervalSince1970: 2000)
        func offered(concealed: Bool = false, lastSeen: Date?, launched: Date? = appLaunched, watching: Date? = thawStarted) -> Bool {
            LayoutStandInForget.isOffered(concealedByOverflow: concealed, lastSeen: lastSeen, appLaunched: launched, watchingSince: watching)
        }
        #expect(!offered(lastSeen: Date(timeIntervalSince1970: 3000)), "seen since launch: off the bar for now, not gone")
        #expect(offered(lastSeen: Date(timeIntervalSince1970: 1500)), "seen only before the app relaunched")
        #expect(offered(lastSeen: nil))
        #expect(!offered(concealed: true, lastSeen: nil), "overflow conceals it, so it is live")
        #expect(!offered(lastSeen: nil, watching: Date(timeIntervalSince1970: 2500)), "Thaw started after the app")
        #expect(!offered(lastSeen: nil, launched: nil))

        let sightings = CacheSightings()
        let seen = Date(timeIntervalSince1970: 1200)
        sightings.recordPublished([item("com.example.app:Item-0", x: 1500, windowID: 41)], at: seen)
        #expect(sightings.watchingSince == seen)
        #expect(sightings.lastInCache("com.example.app:Item-0") == seen)
        #expect(sightings.lastInCache("com.example.app:Item-1") == nil)
    }

    @Test("An item overflow concealed by identifier is not offered Forget Item, with the arrow down")
    func overflowConcealedIsNotForgettable() {
        let concealed: Set = ["com.example.app:Item-0"]
        #expect(LayoutStandInForget.isConcealed("com.example.app:Item-0", among: concealed))
        #expect(!LayoutStandInForget.isConcealed("com.example.app:Item-1", among: concealed))
        let seen = Date(timeIntervalSince1970: 3000)
        let launched = Date(timeIntervalSince1970: 2000)
        let watching = Date(timeIntervalSince1970: 1000)
        #expect(!LayoutStandInForget.isOffered(
            concealedByOverflow: LayoutStandInForget.isConcealed("com.example.app:Item-0", among: concealed),
            lastSeen: seen, appLaunched: launched, watchingSince: watching
        ))
        #expect(!LayoutStandInForget.isOffered(concealedByOverflow: true, lastSeen: nil, appLaunched: launched, watchingSince: watching))
    }

    @Test("Forget Item can be undone and redone")
    func forgetIsUndoable() {
        let stale = "com.example.app:Item-0"
        let order: [MenuBarSectionName: [String]] = [
            .visible: ["com.example.app:Item-1", stale],
            .hidden: [stale, "com.example.other:Item-0"],
        ]
        let controller = RecordingSectionController(order: order)
        controller.commitsOrders = true
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        LayoutStandInForget.forget(stale, controller: controller, undoManager: undoManager)
        undoManager.endUndoGrouping()
        #expect(controller.sectionItemOrder[.visible] == ["com.example.app:Item-1"])
        #expect(undoManager.undoActionName == "Forget Item")

        undoManager.undo()
        #expect(controller.sectionItemOrder == order)
        undoManager.redo()
        #expect(controller.sectionItemOrder[.hidden] == ["com.example.other:Item-0"])
    }

    @Test("It is offered for an item its running app has stopped listing")
    func offeredOnceNoLongerListed() {
        let app = "com.example.app"
        let sightings = CacheSightings()
        let listed = [item("com.example.app:Item-1", x: 1500, windowID: 42)]
        let start = Date(timeIntervalSince1970: 1000), now = start.addingTimeInterval(8)
        sightings.recordAppsListed(listed, at: start)
        sightings.recordAppsListed(listed, at: start.addingTimeInterval(4))
        #expect(sightings.appListedSince(app, now: now) == nil, "too few reads to tell")
        sightings.recordAppsListed(listed, at: now)
        #expect(sightings.appListedSince(app, now: now) == start)

        func isOffered(lastSeen: Date?) -> Bool {
            LayoutStandInForget.isOffered(concealedByOverflow: false, lastSeen: lastSeen, appLaunched: nil, watchingSince: nil, appListedSince: start)
        }
        #expect(isOffered(lastSeen: nil))
        #expect(isOffered(lastSeen: start.addingTimeInterval(-1)))
        #expect(!isOffered(lastSeen: now))
        // A read without the app starts over.
        sightings.recordAppsListed([], at: now)
        #expect(sightings.appListedSince(app, now: now) == nil)
    }
}
