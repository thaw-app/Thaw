//
//  CustomMenuBarItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("The user's own items in the menu bar", .serialized, .scratchDefaults)
struct CustomMenuBarItemsTests {
    /// A fake system, sections and folder, so nothing starts, opens or lands outside the temporary folder.
    @MainActor
    private final class Harness {
        let system = FakeStandInSystem()
        let sections = FakeStandInSections()
        let folder = FileManager.default.temporaryDirectory.appending(path: "CustomMenuBarItemsTests-\(UUID().uuidString)")
        var announced: [Notification.Name] = []
        var known: [String] = []
        var opened: [URL] = []

        func manager() -> CustomMenuBarItems {
            let items = CustomMenuBarItems(launcher: ExtraHelperLauncher(system: system.system), folder: folder) { [weak self] in
                self?.announced.append($0)
            }
            items.runner = CustomItemActionRunner(
                resolver: CustomItemActionResolver(applicationURL: { _ in nil }, fileExists: { _ in true }),
                openApplication: { [weak self] in self?.opened.append($0) },
                open: { [weak self] in self?.opened.append($0) }
            )
            return items
        }

        func start(_ items: CustomMenuBarItems) {
            items.start(controller: sections) { [weak self] in self?.known.append($0) }
        }

        func description(of slot: CustomItemSlot) -> CustomItemDescription? {
            (try? Data(contentsOf: slot.descriptionFile(in: folder)))
                .flatMap { try? JSONDecoder().decode(CustomItemDescription.self, from: $0) }
        }

        func hasImage(_ slot: CustomItemSlot) -> Bool {
            FileManager.default.fileExists(atPath: slot.imageFile(in: folder).path)
        }

        deinit {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    private static let notes = CustomItemAction(kind: .file, target: "/Users/me/Notes.txt", title: "Notes")
    private static let docs = CustomItemAction(kind: .link, target: "https://example.com/docs")

    private func slot(_ number: Int) throws -> CustomItemSlot {
        try #require(CustomItemSlot(number: number))
    }

    private func identifier(_ slot: CustomItemSlot) -> String {
        MenuBarItemTag.canonicalPersistentIdentifier(slot.itemIdentifier)
    }

    @Test("Items take the four slots in order, a removed item frees its slot, and a fifth can't be added")
    func slots() throws {
        let harness = Harness()
        let items = harness.manager()
        for _ in 1 ... 4 {
            items.add()
        }
        #expect(items.items.map(\.slot) == [1, 2, 3, 4])
        #expect(items.list.freeSlot == nil)
        #expect(items.add() == nil)
        #expect(items.list.items.count == 5, "the fifth is only in the panel")

        items.remove(id: items.items[1].id)
        #expect(try #require(items.add()).slot == 2)
    }

    @Test("Before the app starts the items, editing writes no files and starts or stops no helper")
    func inertUntilStarted() throws {
        let harness = Harness()
        let items = harness.manager()
        let item = try #require(items.add())
        let running = FakeStandInProcess(pid: 70001)
        harness.system.running[try slot(1).bundleIdentifier] = [running]
        items.remove(id: item.id)

        #expect(harness.system.opens.isEmpty)
        #expect(running.terminateCalls == 0)
        #expect(harness.announced.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: harness.folder.path))
    }

    @Test("What is saved comes back in a new manager, and the item's name labels it in the bar")
    func persistence() throws {
        let harness = Harness()
        let items = harness.manager()
        var item = try #require(items.add())
        item.name = "Work"
        item.actions = [Self.notes]
        items.update(item)

        #expect(harness.manager().items == items.items)
        let slot = try slot(1)
        let tag = MenuBarItemTag(namespace: .string(slot.bundleIdentifier), title: slot.autosaveName, instanceIndex: 0)
        let barItem = ItemsFixture.item(slot.autosaveName, tag: tag, x: 0, width: 22, windowID: 91, ownerPID: 999_972, sourcePID: 999_972)
        #expect(barItem.displayName == "Work")
    }

    @Test("Starting writes each item's icon and menu, and opens its helper where the user left it")
    func start() async throws {
        let harness = Harness()
        let first = try slot(1)
        harness.manager().add()
        var saved = harness.manager().items[0]
        saved.name = "Work"
        saved.click = .showMenu
        saved.actions = [Self.notes, Self.docs]
        harness.manager().update(saved)
        harness.sections.sectionAssignment[identifier(first)] = .hidden

        let items = harness.manager()
        harness.start(items)
        await waitUntil { harness.system.opens.count == 1 }

        #expect(harness.system.opens.first?.url == first.bundleURL)
        #expect(harness.system.opens.first?.arguments.first == "--parent-pid")
        #expect(harness.description(of: first) == CustomItemDescription(name: "Work", isTemplate: true, menu: ["Notes", "https://example.com/docs"]))
        #expect(harness.hasImage(first))
        #expect(harness.announced == [first.updateNotification])
        #expect(harness.known == [identifier(first)])
        #expect(harness.sections.writes.isEmpty, "an item already placed stays where the user put it")
    }

    @Test("A new item starts in Visible, even in a slot an earlier item left in Hidden")
    func newItemStartsVisible() async throws {
        let harness = Harness()
        let items = harness.manager()
        harness.start(items)
        let second = try slot(2)
        harness.sections.sectionAssignment[identifier(second)] = .hidden
        items.add()
        items.add()
        await waitUntil { harness.system.opens.count == 2 }

        #expect(harness.sections.writes == [.section(.visible, identifier(second))])
    }

    @Test("Editing an item rewrites what its helper draws and keeps its slot")
    func edit() async throws {
        let harness = Harness()
        let items = harness.manager()
        harness.start(items)
        var item = try #require(items.add())
        await waitUntil { harness.system.opens.count == 1 }
        item.name = "Docs"
        item.slot = 3
        item.actions = [Self.docs]
        items.update(item)

        #expect(items.items.first?.slot == 1)
        #expect(try harness.description(of: slot(1))?.name == "Docs")
        #expect(harness.announced.count == 2)
        items.update(items.items[0])
        #expect(harness.announced.count == 2, "an unchanged item isn't written again")
    }

    @Test("Two changes made one after the other both stick, as when an icon choice turns the app icon off")
    func consecutiveEdits() throws {
        let items = Harness().manager()
        let id = try #require(items.add()).id
        items.edit(id) { $0.usesAppIcon = true }

        items.edit(id) { $0.usesAppIcon = false }
        items.edit(id) { $0.icon = ["symbol": "bolt"] }

        #expect(items.items.first?.usesAppIcon == false)
        #expect(items.items.first?.icon == ["symbol": "bolt"])
    }

    @Test("An item shows the badge of the app it opens, by bundle or by where it is, while its switch is on")
    func badgeApps() throws {
        let items = Harness().manager()
        let mail = try #require(items.add())
        items.edit(mail.id) { $0.actions = [CustomItemAction(kind: .app, target: "com.example.Mail")] }
        let tool = try #require(items.add())
        items.edit(tool.id) { $0.actions = [CustomItemAction(kind: .app, path: Bundle.main.bundlePath)] }
        let menu = try #require(items.add())
        items.edit(menu.id) {
            $0.click = .showMenu
            $0.actions = [Self.docs, CustomItemAction(kind: .app, target: "com.example.Notes")]
        }
        let link = try #require(items.add())
        items.edit(link.id) { $0.actions = [Self.docs] }

        #expect(items.badgeApps == ["com.example.Mail", try #require(Bundle.main.bundleIdentifier), "com.example.Notes"])
        let slot = try slot(1)
        #expect(items.badgeOwner(ofBundleID: slot.bundleIdentifier) == "com.example.Mail")
        #expect(items.badgeOwner(ofBundleID: try self.slot(4).bundleIdentifier) == nil, "a link has no badge")
        #expect(items.badgeOwner(ofBundleID: "com.example.Other") == "com.example.Other")

        items.edit(mail.id) { $0.showsAppBadge = false }
        #expect(items.badgeOwner(ofBundleID: slot.bundleIdentifier) == nil)
        #expect(!items.badgeApps.contains("com.example.Mail"))
    }

    @Test("A new badge is written for the item's helper, and the same one isn't written again")
    func badgeRefresh() async throws {
        let harness = Harness()
        let items = harness.manager()
        harness.start(items)
        let id = try #require(items.add()).id
        await waitUntil { harness.system.opens.count == 1 }
        items.edit(id) { $0.actions = [CustomItemAction(kind: .app, target: "com.example.Mail")] }
        var mail: String? = "2"
        items.badgeLabel = { $0 == "com.example.Mail" ? mail : nil }
        let written = harness.announced.count

        items.refreshBadges()
        #expect(try harness.description(of: slot(1))?.badge == "2")
        items.refreshBadges()
        #expect(harness.announced.count == written + 1)

        mail = nil
        items.refreshBadges()
        #expect(try harness.description(of: slot(1))?.badge == nil)
        #expect(harness.announced.count == written + 2)
    }

    /// Finder always runs, so its Dock icon is watched for real.
    @Test("An item follows the Dock badge of the app it opens")
    func followsDockBadge() async throws {
        let harness = Harness()
        let items = harness.manager()
        harness.start(items)
        let id = try #require(items.add()).id
        await waitUntil { harness.system.opens.count == 1 }
        items.edit(id) { $0.actions = [CustomItemAction(kind: .app, target: "com.apple.finder")] }
        let finder = "/System/Library/CoreServices/Finder.app"
        let dock = HiddenAppBadgesTests.Dock()
        dock.apps[finder] = "com.apple.finder"
        dock.tiles = [DockAppTile(bundlePath: finder, badge: "4")]
        let (badges, _) = HiddenAppBadgesTests.monitor(dock, in: LayoutEditorWorld(), hidden: [], awake: true)
        badges.otherBundleIDs = { ["com.apple.finder"] }
        items.showBadges(from: badges)
        let slot = try slot(1)
        await waitUntil { harness.description(of: slot)?.badge == "4" }
        #expect(harness.description(of: slot)?.badge == "4")
    }

    @Test("A request runs only an action the user set up")
    func requests() throws {
        let harness = Harness()
        let items = harness.manager()
        var item = try #require(items.add())
        item.click = .showMenu
        item.actions = [Self.notes, Self.docs]
        items.update(item)

        #expect(!items.handle(CustomItemRequest(item: 2, entry: 0)), "no item in that slot")
        #expect(!items.handle(CustomItemRequest(item: 1, entry: 5)), "no such entry")
        #expect(!items.handle(CustomItemRequest(item: 1, entry: nil)), "the item shows a menu, so a bare click runs nothing")
        #expect(harness.opened.isEmpty)

        #expect(items.handle(CustomItemRequest(item: 1, entry: 1)))
        #expect(harness.opened.map(\.absoluteString) == ["https://example.com/docs"])
    }

    @Test("Removing an item stops its helper, deletes its files and forgets a name typed for it")
    func remove() async throws {
        let harness = Harness()
        let items = harness.manager()
        harness.start(items)
        let item = try #require(items.add())
        let first = try slot(1)
        await waitUntil { harness.system.opens.count == 1 }
        let typed = "\(first.bundleIdentifier):\(first.autosaveName)"
        Defaults.set([typed: "Mine", "com.example.app:Item": "Other"], forKey: .menuBarItemCustomNames)

        items.remove(id: item.id)

        #expect(items.items.isEmpty)
        #expect(!harness.system.startedProcesses.isEmpty && !items.launcher.wanted.contains(first))
        #expect(harness.description(of: first) == nil && !harness.hasImage(first))
        #expect(Defaults.dictionary(forKey: .menuBarItemCustomNames) as? [String: String] == ["com.example.app:Item": "Other"])
    }

    @Test("The item draws the app's icon when chosen and found, else its own icon")
    func icons() throws {
        let harness = Harness()
        let items = harness.manager()
        var item = try #require(items.add())
        item.usesAppIcon = true
        item.actions = [CustomItemAction(kind: .app, target: "com.example.gone")]
        #expect(items.appIcon(for: item) == nil)
        #expect(items.iconImage(for: item)?.isTemplate == true, "an app that can't be found falls back to the symbol")

        items.runner.resolver = CustomItemActionResolver(applicationURL: { _ in URL(filePath: "/System/Applications/Mail.app") })
        let appIcon = try #require(items.iconImage(for: item))
        #expect(appIcon.size == NSSize(width: 16, height: 16))
        let png = try #require(CustomMenuBarItems.pngData(for: appIcon))
        #expect(NSBitmapImageRep(data: png)?.pixelsHigh == 32, "written at twice the menu bar size")
    }

    @Test("The panel's icon opens the panel from its own slot, and nothing else")
    func panelIcon() throws {
        let harness = Harness()
        let items = harness.manager()
        var toggled = [CustomItemSlot?]()
        items.togglePanel = { toggled.append($0) }
        items.add()
        items.apply(.setPanelIcon(.newPanelIcon()))
        let icon = try #require(items.list.panelIcon)
        #expect(icon.isPanelIcon && icon.icon == ["symbol": "square.grid.2x2"])
        #expect(items.handle(CustomItemRequest(item: 2, entry: nil)))
        #expect(try toggled == [slot(2)] && harness.opened.isEmpty)
    }

    @Test("An item outside the menu bar is edited and followed too, and starts or stops its helper as it comes and goes")
    func outsideTheMenuBar() async throws {
        let harness = Harness()
        let items = harness.manager()
        harness.start(items)
        let mail = CustomMenuBarItem(name: "Mail", actions: [CustomItemAction(kind: .app, target: "com.apple.mail")])
        items.apply(.addItem(mail, newGroup: UUID()))
        #expect(items.badgeApps == ["com.apple.mail"] && items.items.isEmpty)
        items.edit(mail.id) { $0.name = "Post" }
        #expect(items.list.items.map(\.name) == ["Post"] && harness.announced.isEmpty)

        items.apply(.setInMenuBar(mail.id, true))
        await waitUntil { harness.system.opens.count == 1 }
        let first = try slot(1)
        #expect(harness.description(of: first)?.name == "Post")
        #expect(harness.manager().list == items.list, "saved and read back")
        items.apply(.setInMenuBar(mail.id, false))
        #expect(harness.description(of: first) == nil && !items.launcher.wanted.contains(first))
        #expect(items.list.items.map(\.id) == [mail.id])
    }
}
