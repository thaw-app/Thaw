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
        scratch.defaults.set("star", forKey: PunktoSettings.iconStyleKey)
        #expect(PunktoSettings.iconStyle(in: scratch.defaults) == .dot)
    }

    @Test
    func `Full is the method until Native is chosen, and an unknown value reads as Full`() throws {
        let scratch = try Scratch()
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults) == .full)
        scratch.defaults.set("native", forKey: PunktoSettings.hidingMethodKey)
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults) == .native)
        scratch.defaults.set("standard", forKey: PunktoSettings.hidingMethodKey)
        #expect(PunktoSettings.hidingMethod(in: scratch.defaults) == .full)
    }

    @Test
    func `Punkto Debug reads Thaw Debug's settings, and Punkto reads Thaw's`() {
        #expect(PunktoSettings.thawSuiteName(forOwnBundleID: "org.thaw.punkto.debug") == "com.stonerl.Thaw.debug")
        #expect(PunktoSettings.thawSuiteName(forOwnBundleID: "org.thaw.punkto") == "com.stonerl.Thaw")
        #expect(PunktoSettings.thawSuiteName(forOwnBundleID: nil) == "com.stonerl.Thaw")
    }

    @Test
    func `from macOS 27.3 Punkto is added to the access list by hand`() {
        #expect(!PunktoAccessibility.addsByHand(on: OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 9)))
        #expect(PunktoAccessibility.addsByHand(on: OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)))
        #expect(PunktoAccessibility.addsByHand(on: OperatingSystemVersion(majorVersion: 28, minorVersion: 0, patchVersion: 0)))
        #expect(!PunktoAccessibility.addsByHand(on: OperatingSystemVersion(majorVersion: 26, minorVersion: 4, patchVersion: 0)))
    }

    @Test
    func `only the release bundle ID checks Punkto's update feed`() {
        #expect(PunktoUpdates.isReleaseBundle("org.thaw.punkto"))
        #expect(!PunktoUpdates.isReleaseBundle("org.thaw.punkto.debug"))
        #expect(!PunktoUpdates.isReleaseBundle(nil))
    }
}
