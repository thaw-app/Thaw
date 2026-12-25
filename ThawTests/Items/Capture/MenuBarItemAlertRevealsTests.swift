//
//  MenuBarItemAlertRevealsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw
import ThawModuleKit

@MainActor
@Suite("The alert reveal opt-ins are stored by tag identifier", .scratchDefaults)
struct MenuBarItemAlertRevealsTests {
    @Test("Nothing is opted in by default")
    func emptyByDefault() {
        #expect(MenuBarItemAlertReveals.identifiers().isEmpty)
        #expect(!MenuBarItemAlertReveals.contains("com.example.app:Item"))
    }

    @Test("Enabling stores the identifier sorted, and disabling removes it")
    func enableAndDisable() {
        MenuBarItemAlertReveals.setEnabled(true, for: "b:B")
        MenuBarItemAlertReveals.setEnabled(true, for: "a:A")
        MenuBarItemAlertReveals.setEnabled(true, for: "a:A")

        #expect(MenuBarItemAlertReveals.identifiers() == ["a:A", "b:B"])
        #expect(Defaults.stringArray(forKey: .menuBarItemAlertReveals) == ["a:A", "b:B"])
        #expect(MenuBarItemAlertReveals.contains("b:B"))

        MenuBarItemAlertReveals.setEnabled(false, for: "b:B")

        #expect(MenuBarItemAlertReveals.identifiers() == ["a:A"])
        #expect(!MenuBarItemAlertReveals.contains("b:B"))
    }
}

@Suite("An icon change reveals its item at most once per cooldown")
struct AlertRevealPolicyTests {
    private let start = ContinuousClock.now

    @Test("A second change inside the cooldown does not reveal again")
    func holdsInsideCooldown() {
        var policy = AlertRevealPolicy()
        let first = policy.shouldReveal("a", now: start)
        let early = policy.shouldReveal("a", now: start + policy.cooldown - .milliseconds(1))
        #expect(first)
        #expect(!early)
        #expect(policy.lastReveals["a"] == start)
    }

    @Test("A change once the cooldown has passed reveals again")
    func revealsAfterCooldown() {
        var policy = AlertRevealPolicy()
        let first = policy.shouldReveal("a", now: start)
        let later = policy.shouldReveal("a", now: start + policy.cooldown)
        #expect(first)
        #expect(later)
        #expect(policy.lastReveals["a"] == start + policy.cooldown)
    }

    @Test("A backup start ignores an icon change's cooldown, but holds back repeats and later icon changes")
    func startCooldown() {
        var policy = AlertRevealPolicy()
        let icon = policy.shouldReveal("a", now: start)
        let backup = policy.shouldRevealStart("a", now: start + .seconds(1))
        let repeated = policy.shouldRevealStart("a", now: start + .seconds(2))
        let iconDuringBackup = policy.shouldReveal("a", now: start + policy.cooldown)
        let nextBackup = policy.shouldRevealStart("a", now: start + .seconds(1) + policy.cooldown)
        #expect(icon)
        #expect(backup)
        #expect(!repeated)
        #expect(!iconDuringBackup)
        #expect(nextBackup)
    }

    @Test("Each item has its own cooldown")
    func cooldownIsPerItem() {
        var policy = AlertRevealPolicy()
        let first = policy.shouldReveal("a", now: start)
        let other = policy.shouldReveal("b", now: start)
        #expect(first)
        #expect(other)
    }
}

@MainActor
@Suite("An opted-in hidden item is revealed when its icon changes", .scratchDefaults)
struct MenuBarItemAlertRevealWatcherTests {
    private let tagA = MenuBarItemTag(namespace: .string("com.example.alert"), title: "A", instanceIndex: 0)
    private let tagB = MenuBarItemTag(namespace: .string("com.example.alert"), title: "B", instanceIndex: 0)
    private let start = ContinuousClock.now

    private static func glyph(red: CGFloat) -> MenuBarItemGlyphCapture {
        try! ItemsFixture.glyph(width: 6, height: 6, color: CGColor(red: red, green: 0, blue: 0, alpha: 1))
    }

    private func controller(_ assignment: [MenuBarItemTag: MenuBarSectionName]) -> RecordingSectionController {
        let controller = RecordingSectionController()
        controller.sectionAssignment = Dictionary(uniqueKeysWithValues: assignment.map { ($0.key.tagIdentifier, $0.value) })
        return controller
    }

    @Test("The first sighting only sets the baseline, and a changed icon reveals the item and schedules its conceal")
    func changeReveals() {
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        let controller = controller([tagA: .hidden])
        let watcher = MenuBarItemAlertRevealWatcher()

        watcher.process([tagA: Self.glyph(red: 1)], sectionController: controller, now: start)
        #expect(controller.temporaryReveals.isEmpty)
        watcher.process([tagA: Self.glyph(red: 1)], sectionController: controller, now: start)
        // The same pixels in a new image are no change.
        #expect(controller.temporaryReveals.isEmpty)

        watcher.process([tagA: Self.glyph(red: 0.2)], sectionController: controller, now: start)
        #expect(controller.temporaryReveals == [tagA.tagIdentifier])
        #expect(controller.scheduledConceals == [tagA.tagIdentifier])
    }

    @Test("A visible, unassigned or not opted-in item is never revealed")
    func onlyConcealedOptedInItems() {
        let tagC = MenuBarItemTag(namespace: .string("com.example.alert"), title: "C", instanceIndex: 0)
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        MenuBarItemAlertReveals.setEnabled(true, for: tagB.tagIdentifier)
        let controller = controller([tagA: .visible, tagC: .hidden])
        let watcher = MenuBarItemAlertRevealWatcher()

        watcher.process([tagA: Self.glyph(red: 1), tagB: Self.glyph(red: 1), tagC: Self.glyph(red: 1)], sectionController: controller, now: start)
        watcher.process([tagA: Self.glyph(red: 0), tagB: Self.glyph(red: 0), tagC: Self.glyph(red: 0)], sectionController: controller, now: start)
        #expect(controller.temporaryReveals.isEmpty)
    }

    @Test("A second change inside the cooldown does not reveal again, one after it does")
    func cooldown() {
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        let controller = controller([tagA: .alwaysHidden])
        let watcher = MenuBarItemAlertRevealWatcher()

        watcher.process([tagA: Self.glyph(red: 1)], sectionController: controller, now: start)
        watcher.process([tagA: Self.glyph(red: 0)], sectionController: controller, now: start)
        watcher.process([tagA: Self.glyph(red: 1)], sectionController: controller, now: start + .seconds(10))
        #expect(controller.temporaryReveals.count == 1)
        watcher.process([tagA: Self.glyph(red: 0)], sectionController: controller, now: start + .seconds(46))
        #expect(controller.temporaryReveals.count == 2)
    }

    @Test("Turning every opt-in off forgets the baselines")
    func noOptInsForgetBaselines() {
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        let controller = controller([tagA: .hidden])
        let watcher = MenuBarItemAlertRevealWatcher()
        watcher.process([tagA: Self.glyph(red: 1)], sectionController: controller, now: start)

        MenuBarItemAlertReveals.setEnabled(false, for: tagA.tagIdentifier)
        watcher.process([tagA: Self.glyph(red: 0.5)], sectionController: controller, now: start)
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        watcher.process([tagA: Self.glyph(red: 0)], sectionController: controller, now: start)
        #expect(controller.temporaryReveals.isEmpty)
    }

    @Test("An item opted out while others stay in loses its baseline")
    func optedOutItemLosesBaseline() {
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        MenuBarItemAlertReveals.setEnabled(true, for: tagB.tagIdentifier)
        let controller = controller([tagA: .hidden])
        let watcher = MenuBarItemAlertRevealWatcher()
        watcher.process([tagA: Self.glyph(red: 1)], sectionController: controller, now: start)

        MenuBarItemAlertReveals.setEnabled(false, for: tagA.tagIdentifier)
        watcher.process([:], sectionController: controller, now: start)
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        watcher.process([tagA: Self.glyph(red: 0)], sectionController: controller, now: start)
        #expect(controller.temporaryReveals.isEmpty)
    }

    @Test("A backup start reveals the opted-in stand-in without a new icon capture")
    func backupStart() {
        Defaults.set([ModuleIdentifier.triggers.rawValue], forKey: .enabledModules)
        let identifier = SystemExtraStandIn.timeMachine.itemIdentifier
        MenuBarItemAlertReveals.setEnabled(true, for: identifier)
        let appState = AppState()
        let controller = RecordingSectionController()
        controller.sectionAssignment = [identifier: .hidden]
        appState.menuBarManager.sectionController = controller
        let watcher = MenuBarItemAlertRevealWatcher()
        let center = NotificationCenter()
        watcher.performSetup(with: appState, center: center, setBackupWatch: { _ in })
        let name = Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.backupStarted")
        center.post(name: name, object: nil)
        center.post(name: name, object: nil)
        #expect(controller.temporaryReveals == [identifier])
        #expect(controller.scheduledConceals == [identifier])
    }

    @Test("A backup start respects the module, opt-in and section", arguments: [
        (false, true, MenuBarSectionName.hidden), (true, false, .hidden), (true, true, .visible),
    ])
    func ignoredBackupStart(moduleOn: Bool, optedIn: Bool, section: MenuBarSectionName) {
        Defaults.set(moduleOn ? [ModuleIdentifier.triggers.rawValue] : [], forKey: .enabledModules)
        let identifier = SystemExtraStandIn.timeMachine.itemIdentifier
        MenuBarItemAlertReveals.setEnabled(optedIn, for: identifier)
        let appState = AppState()
        let controller = RecordingSectionController()
        controller.sectionAssignment = [identifier: section]
        appState.menuBarManager.sectionController = controller
        let watcher = MenuBarItemAlertRevealWatcher()
        let center = NotificationCenter()
        watcher.performSetup(with: appState, center: center, setBackupWatch: { _ in })
        center.post(name: Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.backupStarted"), object: nil)
        #expect(controller.temporaryReveals.isEmpty)
    }

    @Test("A backup start reveals right after an icon change, and the icon turning after a start adds nothing", arguments: [true, false])
    func backupStartAndIconChange(iconFirst: Bool) throws {
        Defaults.set([ModuleIdentifier.triggers.rawValue], forKey: .enabledModules)
        let standIn = SystemExtraStandIn.timeMachine
        let identifier = standIn.itemIdentifier
        let title = String(identifier.dropFirst(standIn.bundleIdentifier.count + 1))
        let tag = MenuBarItemTag(namespace: .string(standIn.bundleIdentifier), title: title, instanceIndex: 0)
        try #require(tag.tagIdentifier == identifier)
        MenuBarItemAlertReveals.setEnabled(true, for: identifier)
        let appState = AppState()
        let controller = controller([tag: .hidden])
        appState.menuBarManager.sectionController = controller
        let center = NotificationCenter()
        let watcher = MenuBarItemAlertRevealWatcher()
        watcher.performSetup(with: appState, center: center, setBackupWatch: { _ in })
        let name = Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.backupStarted")
        watcher.process([tag: Self.glyph(red: 1)], sectionController: controller)
        if iconFirst {
            watcher.process([tag: Self.glyph(red: 0.2)], sectionController: controller)
            #expect(controller.temporaryReveals.count == 1)
            center.post(name: name, object: nil)
            #expect(controller.temporaryReveals.count == 2)
        } else {
            center.post(name: name, object: nil)
            #expect(controller.temporaryReveals.count == 1)
            watcher.process([tag: Self.glyph(red: 0.2)], sectionController: controller)
            #expect(controller.temporaryReveals.count == 1)
        }
        #expect(controller.scheduledConceals == controller.temporaryReveals)
    }

    @Test("A choice saved by the settings process reaches the helper when the app reads the settings again")
    func backupWatchFollowsSettingsProcess() async {
        Defaults.set([ModuleIdentifier.triggers.rawValue], forKey: .enabledModules)
        let appState = AppState()
        let side = appState.settingsProcessAppSide()
        var watching: [Bool] = []
        let watcher = MenuBarItemAlertRevealWatcher()
        watcher.performSetup(with: appState, center: NotificationCenter(), setBackupWatch: { watching.append($0) })
        await waitUntil { watching.last == false }
        #expect(watching.last == false)
        // Written straight to the defaults, as the other process does, so this one counts no write.
        for enabled in [true, false] {
            Defaults.set(enabled ? [SystemExtraStandIn.timeMachine.itemIdentifier] : [], forKey: .menuBarItemAlertReveals)
            side.reloadSettings()
            await waitUntil(within: .seconds(3)) { watching.last == enabled }
            #expect(watching.last == enabled)
        }
    }

    @Test("The helper flag and backup events follow the same opt-in across a settings change")
    func backupWatchIntegration() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let flag = folder.appending(path: "watch-backup-starts")
        Defaults.set([ModuleIdentifier.triggers.rawValue], forKey: .enabledModules)
        let appState = AppState()
        let identifier = SystemExtraStandIn.timeMachine.itemIdentifier
        let controller = RecordingSectionController()
        controller.sectionAssignment = [identifier: .alwaysHidden]
        appState.menuBarManager.sectionController = controller
        let center = NotificationCenter()
        let watcher = MenuBarItemAlertRevealWatcher()
        let name = Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.backupStarted")
        var announcements = 0
        watcher.performSetup(with: appState, center: center) { enabled in
            ExtraVisibilityChannel.watchBackupStarts(enabled, folder: folder) { announcements += 1 }
        }
        MenuBarItemAlertReveals.setEnabled(true, for: identifier)
        await waitUntil { announcements == 1 }
        try #require(FileManager.default.fileExists(atPath: flag.path))
        MenuBarItemAlertReveals.setEnabled(false, for: identifier)
        center.post(name: name, object: nil)
        #expect(controller.temporaryReveals.isEmpty)
        await waitUntil { announcements == 2 }
        try #require(!FileManager.default.fileExists(atPath: flag.path))
        MenuBarItemAlertReveals.setEnabled(true, for: identifier)
        await waitUntil { announcements == 3 }
        try #require(FileManager.default.fileExists(atPath: flag.path))
        center.post(name: name, object: nil)
        #expect(controller.temporaryReveals == [identifier])
        #expect(controller.scheduledConceals == [identifier])
    }

    @Test("Once set up, the watcher follows the image cache and reveals through the app's section controller")
    func setUpWatcherFollowsTheImageCache() async {
        Defaults.set([ModuleIdentifier.triggers.rawValue], forKey: .enabledModules)
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        let appState = AppState()
        let controller = controller([tagA: .hidden])
        appState.menuBarManager.sectionController = controller
        let watcher = MenuBarItemAlertRevealWatcher()
        watcher.performSetup(with: appState, center: NotificationCenter(), setBackupWatch: { _ in })

        // Changes the picture until the watcher has seen two of them.
        var pictures = 0
        await waitUntil {
            pictures += 1
            appState.imageCache.setCapture(Self.glyph(red: pictures.isMultiple(of: 2) ? 1 : 0.2), for: tagA)
            return !controller.temporaryReveals.isEmpty
        }

        #expect(controller.temporaryReveals == [tagA.tagIdentifier])
        #expect(watcher.appState === appState)
    }

    @Test("Without a section controller nothing is revealed or remembered")
    func noControllerDoesNothing() {
        MenuBarItemAlertReveals.setEnabled(true, for: tagA.tagIdentifier)
        let controller = controller([tagA: .hidden])
        let watcher = MenuBarItemAlertRevealWatcher()
        watcher.process([tagA: Self.glyph(red: 1)], sectionController: nil, now: start)
        watcher.process([tagA: Self.glyph(red: 0)], sectionController: controller, now: start)
        #expect(controller.temporaryReveals.isEmpty)
        #expect(watcher.appState == nil)
    }
}
