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
    @Test("Several badges add up, and a badge that isn't a number turns them into a dot", arguments: [
        ([], nil), (["3"], "3"), (["3", "2"], "5"), (["•"], "•"), (["99+"], "99+"), (["•", "2"], "•"), (["99+", "2"], "•"), (["!", "!"], "•"), ([String(Int.max), "1"], "•"),
    ] as [([String], String?)])
    func combinesBadges(labels: [String], expected: String?) {
        #expect(HiddenAppBadgeRules.combined(labels) == expected)
    }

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
        var appReads = 0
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
            runningBundleIDsByPath: {
                dock.appReads += 1
                return dock.apps
            },
            idleGate: gate
        )
        badges.performSetup(general: GeneralSettings(), itemManager: world.appState.itemManager)
        return (badges, gate)
    }

    /// A gate with the displays asleep, so nothing polls and only a test's refresh reads.
    static func asleep() -> IdleGate {
        let gate = IdleGate(center: NotificationCenter())
        gate.note(.displaysSlept)
        return gate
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

    @Test("The running apps are read again only after one changes or the setting comes back on")
    func readsRunningAppsOnce() async {
        let dock = Dock()
        let (badges, _) = Self.monitor(dock, in: world)
        await badges.refresh()
        let reads = dock.appReads
        await badges.refresh()
        #expect(dock.appReads == reads)

        badges.setEnabled(false)
        dock.apps = [:]
        badges.setEnabled(true)
        await badges.refresh()
        #expect(badges.isEmpty)
    }

    @Test("A folder in Hidden shows the badges of the apps in it, each app once and no others")
    func folderBadge() async throws {
        let dock = Dock()
        dock.apps["/Applications/Chat.app"] = "com.example.Chat"
        dock.tiles = [
            DockAppTile(bundlePath: "/Applications/Telegram.app", badge: "3"),
            DockAppTile(bundlePath: "/Applications/Mail.app", badge: "2"),
            DockAppTile(bundlePath: "/Applications/Chat.app", badge: "7"),
        ]
        let (badges, _) = Self.monitor(dock, in: world)
        let telegram = LayoutEditorWorld.item("Telegram")
        let second = MenuBarItem(
            tag: MenuBarItemTag(namespace: telegram.tag.namespace, title: "Second"),
            windowID: telegram.windowID + 1000,
            ownerPID: telegram.ownerPID,
            sourcePID: telegram.sourcePID,
            bounds: telegram.bounds,
            title: "Second",
            isOnScreen: false
        )
        let members = [telegram, second, LayoutEditorWorld.item("Mail")]
        world.seat(members + [LayoutEditorWorld.item("Chat")], in: .hidden)
        await badges.refresh()
        let appState = world.appState
        let group = try #require(appState.itemGroupManager.createGroup(name: "Mail and chat", items: members))
        #expect(appState.groupFolders.badge(for: group.id, from: badges, appState: appState) == "5")
        #expect(appState.groupFolders.badge(for: UUID(), from: badges, appState: appState) == nil)
    }

    @Test("The badge of a second copy, started from another folder, is read too")
    func secondCopy() async {
        let dock = Dock()
        let (badges, _) = Self.monitor(dock, in: world)
        await badges.refresh()
        let copy = "/Users/Shared/Telegram.app"
        dock.apps[copy] = dock.apps.values.first { $0.localizedCaseInsensitiveContains("telegram") }
        dock.tiles = [DockAppTile(bundlePath: copy, badge: "8")]
        await badges.refresh()
        #expect(badges.label(for: LayoutEditorWorld.item("Telegram")) == "8")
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
        badges.dockAppsChanged()
        await yieldUntil { badges.label(for: LayoutEditorWorld.item("Telegram")) == "3" }

        dock.apps = [:]
        badges.dockAppsChanged()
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

    @Test("Others' badges are read without hiding the app, and light no dot")
    func others() async {
        let dock = Dock()
        dock.tiles.append(DockAppTile(bundlePath: "/Applications/Mail.app", badge: "7"))
        let (badges, _) = Self.monitor(dock, in: world, hidden: [])
        badges.otherBundleIDs = { ["com.example.Mail"] }
        await badges.refresh()

        #expect(badges.label(forBundleID: "com.example.Mail") == "7")
        #expect(badges.label(for: LayoutEditorWorld.item("Mail")) == nil, "the app isn't hidden")
        #expect(badges.isEmpty)
    }

    @Test("With the setting off, hidden apps' badges stop and the others' still come")
    func settingOffKeepsOthers() async {
        let dock = Dock()
        dock.tiles.append(DockAppTile(bundlePath: "/Applications/Mail.app", badge: "7"))
        world.seat([LayoutEditorWorld.item("Telegram")], in: .hidden)
        let general = GeneralSettings()
        let badges = HiddenAppBadges(readTiles: { dock.tiles }, runningBundleIDsByPath: { dock.apps }, idleGate: Self.asleep())
        badges.performSetup(general: general, itemManager: world.appState.itemManager)
        badges.otherBundleIDs = { ["com.example.Mail"] }

        general.showHiddenAppBadges = false
        await badges.refresh()

        #expect(badges.isEmpty)
        #expect(badges.label(forBundleID: "com.example.Mail") == "7")
    }

    @Test("A hidden item of the user's own shows the badge of the app it opens, and lights the dot")
    func hiddenCustomItem() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "HiddenAppBadgesTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let customItems = CustomMenuBarItems(folder: folder)
        let id = try #require(customItems.add()).id
        customItems.edit(id) { $0.actions = [CustomItemAction(kind: .app, target: "com.example.Telegram")] }
        let slot = try #require(CustomItemSlot(number: 1))
        let item = LayoutEditorWorld.item(MenuBarItemTag(namespace: .string(slot.bundleIdentifier), title: slot.autosaveName, instanceIndex: 0))
        world.seat([item], in: .hidden)
        let dock = Dock()
        let badges = HiddenAppBadges(readTiles: { dock.tiles }, runningBundleIDsByPath: { dock.apps }, idleGate: Self.asleep())
        badges.performSetup(general: GeneralSettings(), itemManager: world.appState.itemManager, customItems: customItems)
        await badges.refresh()

        #expect(badges.label(for: item) == "3")
        #expect(!badges.isEmpty)

        customItems.edit(id) { $0.showsAppBadge = false }
        await badges.refresh()
        #expect(badges.label(for: item) == nil)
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
