//
//  ImageTrimNativeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// Field 05:32: an idle trim dropped iStat Menus' pictures while overflow had the app drawn.
@Suite("The idle trim keeps pictures overflow may need under Native")
struct ImageTrimNativeTests {
    private static func tag(_ namespace: String, _ title: String) -> MenuBarItemTag {
        MenuBarItemTag(namespace: .string(namespace), title: title, instanceIndex: 0)
    }

    private static let cpu = tag("com.bjango.istatmenus.status", "com.bjango.istatmenus.cpu")
    private static let memory = tag("com.bjango.istatmenus.status", "com.bjango.istatmenus.memory")
    private static let onePassword = tag("com.1password.1password", "Item-0")
    private static let cryptomator = tag("org.cryptomator", "Item-0")
    private static let wifi = tag("com.apple.MenuBarAgent", "com.apple.menuextra.wifi")
    private static let thaw = tag("com.stonerl.Thaw", "Thaw.ControlItem.Visible")
    private static let pill = tag("com.apple.MenuBarAgent", "live-activity-pill-com.apple.ClockAngel")

    @Test("Native: Visible items of movable apps are kept along with the hidden ones")
    func nativeKeepsVisibleApps() {
        let kept = MenuBarItemImageCache.protectedFromTrim(
            hidden: [Self.cryptomator],
            visible: [Self.cpu, Self.memory, Self.onePassword, Self.wifi, Self.thaw, Self.pill],
            nativeHiding: true
        )
        #expect(Set(kept) == [Self.cryptomator, Self.cpu, Self.memory, Self.onePassword])
    }

    @Test("Standard hiding: only the concealed sections are kept, as upstream")
    func standardUnchanged() {
        let kept = MenuBarItemImageCache.protectedFromTrim(hidden: [Self.cryptomator], visible: [Self.cpu, Self.onePassword], nativeHiding: false)
        #expect(kept == [Self.cryptomator])
    }

    @Test("The trim then keeps the pictures of iStat and drops Apple's items")
    func trimSurvivors() {
        let protected = MenuBarItemImageCache.protectedFromTrim(hidden: [], visible: [Self.cpu, Self.wifi], nativeHiding: true)
        let survivors = MenuBarItemImageCache.idleTrimSurvivors(cachedTags: [Self.cpu, Self.wifi], concealedTags: protected)
        #expect(survivors == [Self.cpu])
    }

    @Test("Items the saved order or overflow names are kept too, but not Apple's in Visible and not a retired name")
    func recordedItems() {
        let kept = MenuBarItemImageCache.recordedIdentifiers(
            savedOrder: [
                MenuBarSectionName.visible.rawValue: ["com.example.one:a", "com.apple.example:a", "com.example.old:a"],
                MenuBarSectionName.hidden.rawValue: ["com.apple.example:b"],
            ],
            overflowHidden: ["com.example.two:a"],
            retired: ["com.example.old:a"]
        )
        #expect(kept == ["com.example.one:a", "com.apple.example:b", "com.example.two:a"])
    }
}
