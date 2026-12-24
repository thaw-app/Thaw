//
//  OverflowAbsenteeBindingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Binding a folded absentee to its app's drawn items exists because Native hiding switches an app
/// off whole. It was applied under Standard hiding too, which hides items one by one, so a Standard
/// bar moved an app's drawn item together with an absentee it never needed to.
@MainActor
@Suite("Folded absentees bind to their app only under Native hiding")
struct OverflowAbsenteeBindingTests {
    private let drawn = ItemsFixture.item("Item-0", bundle: "com.example.binding", x: 1100, windowID: 9501)
    private let other = ItemsFixture.item("Other", bundle: "com.example.other", x: 1130, windowID: 9502)
    private let folded = "com.example.binding:Item-1"

    private func manager(native: Bool) -> MenuBarItemManager {
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { native }
        let lane = [drawn.uniqueIdentifier, other.uniqueIdentifier]
        let recorded = [drawn.uniqueIdentifier, folded, other.uniqueIdentifier]
        _ = manager.withFoldedAbsentees(
            lane, recorded: recorded, items: [drawn, other], controller: RecordingSectionController(order: [:]), arrowUp: true,
            running: ["com.example.binding", "com.example.other"]
        )
        return manager
    }

    @Test("Standard hiding plans each item on its own, without the folded one")
    func standardBindsNothing() {
        let standard = manager(native: false)
        #expect(standard.foldedAbsenteeWidths().isEmpty)
        #expect(standard.overflowLaneUnits([drawn, other]) == [[drawn.uniqueIdentifier], [other.uniqueIdentifier]])
    }

    @Test("Native hiding binds the absentee to its app's drawn item, so the app moves whole")
    func nativeBindsTheApp() {
        let native = manager(native: true)
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(folded)
        let app = native.overflowGroups([drawn, other]).groups.first { $0.contains(drawn.uniqueIdentifier) }
        #expect(app == [drawn.uniqueIdentifier, canonical])
        #expect(native.overflowLaneUnits([drawn, other]) == [[drawn.uniqueIdentifier, canonical], [other.uniqueIdentifier]])
    }
}
