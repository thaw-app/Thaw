//
//  PunktoDividerItemTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
@testable import PunktoApp
import Testing

@MainActor
struct PunktoDividerItemTests {
    @Test
    func `the order engine, and so the divider, is off until the flag is set`() throws {
        let suiteName = "org.thaw.punkto.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(!PunktoSettings.usesOrderEngine(in: defaults))
        defaults.set(true, forKey: PunktoSettings.useOrderEngineKey)
        #expect(PunktoSettings.usesOrderEngine(in: defaults))
    }

    @Test
    func `the items are named so the engine's tags recognise them`() {
        let hidden = MenuBarItemTag(namespace: .thaw, title: PunktoDividerItem.hiddenName)
        let visible = MenuBarItemTag(namespace: .thaw, title: PunktoDividerItem.visibleName)
        #expect(hidden.matchesHiddenControlItem && !hidden.matchesVisibleControlItem)
        #expect(visible.matchesVisibleControlItem && !visible.matchesHiddenControlItem)
    }

    @Test
    func `both items are published again before registering, whatever was stored`() throws {
        let suiteName = "org.thaw.punkto.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let keys = [PunktoDividerItem.visibleName, PunktoDividerItem.hiddenName]
            .flatMap(PunktoDividerItem.visibilityKeys(for:))
        for key in keys { defaults.set(false, forKey: key) }
        PunktoDividerItem.prepareDefaults(in: defaults)
        #expect(keys.allSatisfy { defaults.bool(forKey: $0) })
        #expect(keys.contains("NSStatusItem VisibleCC Thaw.ControlItem.Hidden"))
    }
}
