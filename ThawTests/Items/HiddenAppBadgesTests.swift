//
//  HiddenAppBadgesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Hidden app badges", .serialized, .scratchDefaults)
@MainActor
struct HiddenAppBadgesTests {
    /// The running apps the tests' Dock tiles point at.
    private nonisolated static let running = [
        "/Applications/Telegram.app": "com.example.Telegram",
        "/Applications/Mail.app": "com.example.Mail",
    ]

    final class Dock {
        var tiles = [DockAppTile(bundlePath: "/Applications/Telegram.app", badge: "3")]
        /// The running apps with a Dock icon.
        var apps = HiddenAppBadgesTests.running
        var reads = 0
    }

    private let world = LayoutEditorWorld()

    /// A monitor over dock with hidden's items in world's Hidden. Asleep, it reads only when a test refreshes it.
    static func monitor(_ dock: Dock, in world: LayoutEditorWorld, hidden: [String] = ["Telegram"], awake: Bool = false) -> (HiddenAppBadges, IdleGate) {
        world.seat(hidden.map { LayoutEditorWorld.item($0) }, in: .hidden)
        let gate = IdleGate(center: NotificationCenter())
        if !awake {
            gate.note(.displaysSlept)
        }
        let badges = HiddenAppBadges(
            readTiles: {
                dock.reads += 1
                return dock.tiles
            },
            runningBundleIDsByPath: { dock.apps },
            idleGate: gate
        )
        badges.performSetup(general: GeneralSettings(), itemManager: world.appState.itemManager)
        return (badges, gate)
    }

    @Test("Only a running hidden app's badge counts, trimmed", arguments: [
        (DockAppTile(bundlePath: "/Applications/Telegram.app", badge: " 3 "), "3"),
        (DockAppTile(bundlePath: "/Applications/Telegram.app", badge: "  "), nil),
        (DockAppTile(bundlePath: "/Applications/Telegram.app", badge: nil), nil),
        (DockAppTile(bundlePath: "/Applications/Mail.app", badge: "7"), nil),
        (DockAppTile(bundlePath: "/Applications/Quit.app", badge: "1"), nil),
    ] as [(DockAppTile, String?)])
    func rules(tile: DockAppTile, expected: String?) {
        let labels = HiddenAppBadgeRules.labels(
            tiles: [tile],
            bundleIDsByPath: Self.running,
            hiddenBundleIDs: ["com.example.Telegram", "com.example.Quit"]
        )
        #expect(labels.values.first == expected)
    }

    @Test("A refresh puts the badge on the hidden app's items")
    func refreshLabelsItems() async {
        let (badges, _) = Self.monitor(Dock(), in: world)
        await badges.refresh()
        #expect(badges.label(for: LayoutEditorWorld.item("Telegram")) == "3")
        #expect(badges.label(for: LayoutEditorWorld.item("Mail")) == nil)
    }

    @Test("With nothing hidden the Dock is not read")
    func nothingHidden() async {
        let dock = Dock()
        let (badges, _) = Self.monitor(dock, in: world, hidden: [])
        await badges.refresh()
        #expect(dock.reads == 0)
        #expect(badges.isEmpty)
    }

    @Test("Without a hidden app in the Dock nothing polls, until one gets a Dock icon and while it keeps it")
    func dockIconsOnly() async {
        let dock = Dock()
        dock.apps = [:]
        let (badges, _) = Self.monitor(dock, in: world, awake: true)
        #expect(!badges.isPolling)
        await badges.refresh()
        #expect(dock.reads == 0)

        dock.apps = Self.running
        badges.updatePolling()
        await yieldUntil { badges.label(for: LayoutEditorWorld.item("Telegram")) == "3" }

        dock.apps = [:]
        badges.updatePolling()
        #expect(!badges.isPolling)
        #expect(badges.isEmpty)
    }

    @Test("Hiding an app with a Dock icon starts the polling")
    func hidingStartsPolling() async {
        let (badges, _) = Self.monitor(Dock(), in: world, hidden: [], awake: true)
        #expect(!badges.isPolling)
        world.seat([LayoutEditorWorld.item("Telegram")], in: .hidden)
        await yieldUntil { badges.isPolling }
    }

    @Test("Turning the setting off clears the badges and stops reading")
    func settingOff() async {
        let dock = Dock()
        let (badges, _) = Self.monitor(dock, in: world)
        await badges.refresh()
        #expect(!badges.isEmpty)
        badges.setEnabled(false)
        await badges.refresh()
        #expect(badges.isEmpty)
        #expect(dock.reads == 1)
    }

    @Test("Polls while the displays are awake and clears when they sleep")
    func followsIdleGate() async {
        let (badges, gate) = Self.monitor(Dock(), in: world, awake: true)
        #expect(badges.isPolling)
        await badges.refresh()
        gate.note(.displaysSlept)
        #expect(!badges.isPolling)
        #expect(badges.isEmpty)
    }

    @Test("Hidden and Always Hidden count as hidden, the visible section does not")
    func hiddenSections() {
        world.seat([LayoutEditorWorld.item("Shown")], in: .visible)
        world.seat([LayoutEditorWorld.item("Hidden")], in: .hidden)
        world.seat([LayoutEditorWorld.item("Buried")], in: .alwaysHidden)
        #expect(HiddenAppBadges.hiddenBundleIDs(in: world.appState.itemManager) == ["com.example.Hidden", "com.example.Buried"])
    }
}
