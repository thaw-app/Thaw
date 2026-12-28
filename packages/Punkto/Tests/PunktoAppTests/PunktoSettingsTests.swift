//
//  PunktoSettingsTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoApp
import Testing

struct PunktoSettingsTests {
    /// A throwaway settings domain, removed when the test ends.
    private final class Scratch {
        let name = "org.thaw.punkto.tests.\(UUID().uuidString)"
        let defaults: UserDefaults

        init() throws {
            defaults = try #require(UserDefaults(suiteName: name))
        }

        deinit {
            defaults.removePersistentDomain(forName: name)
        }
    }

    @Test
    func `the chosen apps survive a save and a load`() throws {
        let scratch = try Scratch()
        PunktoSettings.save(["com.example.b", "com.example.a"], in: scratch.defaults)
        #expect(scratch.defaults.stringArray(forKey: PunktoSettings.hiddenKey) == ["com.example.a", "com.example.b"])
        #expect(PunktoSettings.hidden(in: scratch.defaults) == ["com.example.a", "com.example.b"])
    }

    @Test
    func `the first launch takes the apps Thaw's Reduced mode hid`() throws {
        let punkto = try Scratch()
        let thaw = try Scratch()
        thaw.defaults.set(["com.example.b", "com.example.a", "com.example.a"], forKey: PunktoSettings.thawHiddenKey)

        PunktoSettings.importThawChoice(into: punkto.defaults, from: thaw.defaults)

        #expect(PunktoSettings.hidden(in: punkto.defaults) == ["com.example.a", "com.example.b"])
    }

    @Test
    func `a choice of Punkto's own, even an empty one, is never replaced`() throws {
        let punkto = try Scratch()
        let thaw = try Scratch()
        thaw.defaults.set(["com.example.a"], forKey: PunktoSettings.thawHiddenKey)
        PunktoSettings.save([], in: punkto.defaults)

        PunktoSettings.importThawChoice(into: punkto.defaults, from: thaw.defaults)

        #expect(PunktoSettings.hidden(in: punkto.defaults).isEmpty)
    }

    @Test
    func `Thaw's settings are opened once, even when they hold no choice`() throws {
        let punkto = try Scratch()
        let thaw = try Scratch()
        var opened = 0
        let openThaw = {
            opened += 1
            return thaw.defaults
        }

        PunktoSettings.importThawChoice(into: punkto.defaults, from: openThaw())
        thaw.defaults.set(["com.example.a"], forKey: PunktoSettings.thawHiddenKey)
        PunktoSettings.importThawChoice(into: punkto.defaults, from: openThaw())

        #expect(opened == 1)
        #expect(PunktoSettings.hidden(in: punkto.defaults).isEmpty)
    }

    @Test
    func `a delay saved before the choices were cut reads as the longest one left`() throws {
        let scratch = try Scratch()
        #expect(PunktoSettings.rehideSeconds(in: scratch.defaults) == 0)
        scratch.defaults.set(5, forKey: PunktoSettings.rehideKey)
        #expect(PunktoSettings.rehideSeconds(in: scratch.defaults) == 5)
        scratch.defaults.set(30, forKey: PunktoSettings.rehideKey)
        #expect(PunktoSettings.rehideSeconds(in: scratch.defaults) == 10)
        scratch.defaults.set(-3, forKey: PunktoSettings.rehideKey)
        #expect(PunktoSettings.rehideSeconds(in: scratch.defaults) == 0)
    }

    @Test
    func `the icon is a dot until another style is chosen, and an unknown value reads as a dot`() throws {
        let scratch = try Scratch()
        #expect(PunktoSettings.iconStyle(in: scratch.defaults) == .dot)
        scratch.defaults.set("none", forKey: PunktoSettings.iconStyleKey)
        #expect(PunktoSettings.iconStyle(in: scratch.defaults) == .none)
        scratch.defaults.set("chevron", forKey: PunktoSettings.iconStyleKey)
        #expect(PunktoSettings.iconStyle(in: scratch.defaults) == .chevron)
        scratch.defaults.set("star", forKey: PunktoSettings.iconStyleKey)
        #expect(PunktoSettings.iconStyle(in: scratch.defaults) == .dot)
    }

    @Test
    func `Native is the method until Full is chosen, and an unknown value reads as Native`() throws {
        let scratch = try Scratch()
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults, fullAvailable: true) == .native)
        scratch.defaults.set("full", forKey: PunktoSettings.hidingMethodKey)
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults, fullAvailable: true) == .full)
        scratch.defaults.set("standard", forKey: PunktoSettings.hidingMethodKey)
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults, fullAvailable: true) == .native)
    }

    @Test
    func `someone updating keeps Full, and a new install stays on Native on its next launches`() throws {
        let updater = try Scratch()
        PunktoSettings.save([], in: updater.defaults)
        PunktoSettings.prepareLaunch(in: updater.defaults, thaw: nil, fullAvailable: true)
        #expect(PunktoSettings.hidingMethod(in: updater.defaults, fullAvailable: true) == .full)

        let newInstall = try Scratch()
        for _ in 0 ..< 2 {
            PunktoSettings.storeStartingHidingMethod(in: newInstall.defaults, fullAvailable: true)
            PunktoSettings.importThawChoice(into: newInstall.defaults, from: nil)
        }
        #expect(PunktoSettings.hidingMethod(in: newInstall.defaults, fullAvailable: true) == .native)
    }

    @Test
    func `a method already chosen, or macOS without Full, stores nothing at launch`() throws {
        let chosen = try Scratch()
        PunktoSettings.save([], in: chosen.defaults)
        chosen.defaults.set("native", forKey: PunktoSettings.hidingMethodKey)
        PunktoSettings.storeStartingHidingMethod(in: chosen.defaults, fullAvailable: true)
        #expect(chosen.defaults.string(forKey: PunktoSettings.hidingMethodKey) == "native")

        let withoutFull = try Scratch()
        PunktoSettings.save([], in: withoutFull.defaults)
        PunktoSettings.storeStartingHidingMethod(in: withoutFull.defaults, fullAvailable: false)
        #expect(withoutFull.defaults.object(forKey: PunktoSettings.hidingMethodKey) == nil)
    }

    @Test
    func `without Full, every stored method reads as Native`() throws {
        let scratch = try Scratch()
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults, fullAvailable: false) == .native)
        scratch.defaults.set("full", forKey: PunktoSettings.hidingMethodKey)
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults, fullAvailable: false) == .native)
    }

    @Test
    func `the panel opens under the item and unpinned until chosen, and an unknown placement reads as under the item`() throws {
        let scratch = try Scratch()
        #expect(PunktoSettings.panelPlacement(in: scratch.defaults) == .underIcon)
        #expect(!PunktoSettings.panelPinned(in: scratch.defaults))
        scratch.defaults.set("sidebar", forKey: PunktoSettings.panelPlacementKey)
        scratch.defaults.set(true, forKey: PunktoSettings.panelPinnedKey)
        #expect(PunktoSettings.panelPlacement(in: scratch.defaults) == .sidebar)
        #expect(PunktoSettings.panelPinned(in: scratch.defaults))
        scratch.defaults.set("floating", forKey: PunktoSettings.panelPlacementKey)
        #expect(PunktoSettings.panelPlacement(in: scratch.defaults) == .underIcon)
    }

    @Test
    func `the panel is glass until that is turned off`() throws {
        let scratch = try Scratch()
        #expect(PunktoSettings.usesGlass(in: scratch.defaults))
        scratch.defaults.set(false, forKey: PunktoSettings.usesGlassKey)
        #expect(!PunktoSettings.usesGlass(in: scratch.defaults))
        scratch.defaults.set(true, forKey: PunktoSettings.usesGlassKey)
        #expect(PunktoSettings.usesGlass(in: scratch.defaults))
    }

    @Test
    func `folded cards count only in the sidebar, and a name no card has is ignored`() throws {
        let scratch = try Scratch()
        scratch.defaults.set("hidden,pinned", forKey: PunktoSettings.panelFoldedCardsKey)
        #expect(PunktoSettings.foldedCards(in: scratch.defaults).isEmpty)
        scratch.defaults.set("sidebar", forKey: PunktoSettings.panelPlacementKey)
        #expect(PunktoSettings.foldedCards(in: scratch.defaults) == [.hidden])
    }

    @Test
    func `Punkto Debug reads Thaw Debug's settings, and Punkto reads Thaw's`() {
        #expect(PunktoSettings.thawSuiteName(forOwnBundleID: "org.thaw.punkto.debug") == "com.stonerl.Thaw.debug")
        #expect(PunktoSettings.thawSuiteName(forOwnBundleID: "org.thaw.punkto") == "com.stonerl.Thaw")
        #expect(PunktoSettings.thawSuiteName(forOwnBundleID: nil) == "com.stonerl.Thaw")
    }

    @Test
    func `names the section macOS 27 renamed twice`() {
        func pane(_ major: Int, _ minor: Int) -> PunktoAccessibility.Pane {
            PunktoAccessibility.pane(on: OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0))
        }
        #expect(pane(26, 4) == .accessibility)
        #expect(pane(27, 0) == .deviceControl)
        #expect(pane(27, 2) == .deviceControl)
        #expect(pane(27, 3) == .protectionOverride)
        #expect(pane(28, 0) == .protectionOverride)
    }

    @Test
    func `only the release bundle ID checks Punkto's update feed`() {
        #expect(PunktoUpdates.isReleaseBundle("org.thaw.punkto"))
        #expect(!PunktoUpdates.isReleaseBundle("org.thaw.punkto.debug"))
        #expect(!PunktoUpdates.isReleaseBundle(nil))
    }
}
