//
//  ObservedOrderRecordingTests.swift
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
@Suite("Mirrored order recorded into the controller", .scratchDefaults)
struct ObservedOrderRecordingTests {
    private static let displays = [CGRect(x: 0, y: 0, width: 1920, height: 1080)]

    private static func item(x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item("Item-0", bundle: "com.example.app\(windowID)", x: x, y: 3.5, windowID: windowID, ownerPID: pid_t(windowID), sourcePID: pid_t(windowID))
    }

    private static func cache(visible: [MenuBarItem]) -> MenuBarItemCache {
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = visible
        return cache
    }

    private static let pair = [item(x: 100, windowID: 1), item(x: 160, windowID: 2)]
    private let ids = Self.pair.map(\.uniqueIdentifier)

    /// Mirrors the pair into a controller holding one Visible order while Thaw has another saved.
    private func mirrorPair(held: [String], saved: [String], restoring: Bool = false) -> RecordingSectionController {
        let controller = RecordingSectionController(order: [.visible: held])
        let manager = MenuBarItemManager()
        manager.savedSectionOrder = ["visible": saved]
        manager.isRestoringItemOrder = restoring
        manager.mirrorSavedSectionOrderIfSettled(from: Self.cache(visible: Self.pair), displays: Self.displays, controller: controller)
        return controller
    }

    @Test("Section keys map to section names and unknown keys are dropped")
    func keyMapping() {
        let mapped = OrderRecording.observedOrder(from: [
            "visible": ["a"],
            "hidden": ["b"],
            "alwaysHidden": ["c"],
            "retired": ["d"],
        ])
        #expect(mapped == [.visible: ["a"], .hidden: ["b"], .alwaysHidden: ["c"]])
    }

    @Test("A mirror that reordered Visible leaves the controller in the same Visible order")
    func mirrorReachesController() {
        let items = [Self.item(x: 100, windowID: 1), Self.item(x: 160, windowID: 2), Self.item(x: 220, windowID: 3)]
        let ids = items.map(\.uniqueIdentifier)
        let controller = RecordingSectionController(order: [.visible: [ids[0], ids[1], ids[2]]])
        let manager = MenuBarItemManager()
        manager.savedSectionOrder = ["visible": [ids[0], ids[1], ids[2]]]

        // The bar now shows the third item first.
        let moved = [items[2], items[0], items[1]].enumerated().map { index, item in
            Self.item(x: 100 + CGFloat(index) * 60, windowID: item.windowID)
        }
        manager.mirrorSavedSectionOrderIfSettled(
            from: Self.cache(visible: moved),
            displays: Self.displays,
            controller: controller
        )

        #expect(manager.savedSectionOrder["visible"] == [ids[2], ids[0], ids[1]])
        #expect(controller.sectionItemOrder[.visible] == [ids[2], ids[0], ids[1]])
        #expect(controller.observedCommits == 1)
    }

    @Test("A mirror that equals both records commits nothing in the controller")
    func equalMirrorCommitsNothing() {
        let controller = mirrorPair(held: ids, saved: ids)

        #expect(controller.sectionItemOrder[.visible] == ids)
        #expect(controller.observedCommits == 0)
    }

    @Test("A mirror Thaw already holds still reaches a controller that is behind")
    func equalToThawButBehindController() {
        let controller = mirrorPair(held: ids.reversed(), saved: ids)

        #expect(controller.sectionItemOrder[.visible] == ids)
    }

    @Test("A mirror the guards refuse records nothing")
    func refusedMirrorRecordsNothing() {
        let controller = mirrorPair(held: ids, saved: ids.reversed(), restoring: true)

        #expect(controller.observedOrders.isEmpty)
    }
}
