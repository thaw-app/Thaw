//
//  GroupFoldersTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// Which groups are folders, how each folder icon looks and what it is called, read from and
/// written to a throwaway suite. No folder icon is put in the menu bar.
@MainActor
@Suite("Group folders", .serialized, .scratchDefaults)
struct GroupFoldersTests {
    private static let foldersKey = "MenuBarItemGroupManager.folderGroups"
    private static let stylesKey = "MenuBarItemGroupManager.folderStyles"

    @Test("Stored folder IDs load, and malformed ones are skipped")
    func loadsFolders() {
        let folder = UUID()
        Defaults.store.set([folder.uuidString, "not-a-uuid"], forKey: Self.foldersKey)
        let folders = GroupFolders()
        #expect(folders.isFolder(.user(folder)))
        #expect(!folders.isFolder(.user(UUID())))
    }

    @Test("A folder's style is saved with its colour and read back by a new instance")
    func stylesRoundTrip() throws {
        let folder = UUID()
        Defaults.store.set([folder.uuidString], forKey: Self.foldersKey)
        let folders = GroupFolders()
        let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        folders.setStyle(GroupFolders.Style(image: .symbol("star"), color: red), for: folder)

        let stored = try #require(Defaults.store.dictionary(forKey: Self.stylesKey) as? [String: [String: String]])
        #expect(stored[folder.uuidString] == ["symbol": "star", "color": "#FF0000"])

        let reloaded = GroupFolders().style(for: folder)
        #expect(reloaded.image == .symbol("star"))
        #expect(reloaded.color?.usingColorSpace(.sRGB)?.redComponent == 1)
        #expect(reloaded.color?.usingColorSpace(.sRGB)?.greenComponent == 0)
    }

    @Test("A style saved as a symbol and a colour, before folders took images, loads and saves back unchanged")
    func loadsSymbolAndColorEntries() throws {
        let folder = UUID()
        let saved = [folder.uuidString: ["symbol": "star", "color": "#FF0000"]]
        Defaults.store.set([folder.uuidString], forKey: Self.foldersKey)
        Defaults.store.set(saved, forKey: Self.stylesKey)

        let folders = GroupFolders()
        let style = folders.style(for: folder)
        #expect(style == GroupFolders.Style(image: .symbol("star"), color: NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)))
        #expect(!style.customIsTemplate)
        #expect(style.lastCustomImage == nil)

        folders.setStyle(style, for: folder)
        #expect(Defaults.store.dictionary(forKey: Self.stylesKey) as? [String: [String: String]] == saved)
    }

    @Test("The default style is not stored, and a style for a group that isn't a folder isn't either")
    func defaultsNotStored() throws {
        let folder = UUID()
        let plainGroup = UUID()
        Defaults.store.set([folder.uuidString], forKey: Self.foldersKey)
        let folders = GroupFolders()

        folders.setStyle(GroupFolders.Style(image: .symbol("bolt")), for: plainGroup)
        folders.setStyle(GroupFolders.Style(), for: folder)

        let stored = try #require(Defaults.store.dictionary(forKey: Self.stylesKey) as? [String: [String: String]])
        #expect(stored.isEmpty)
        #expect(folders.style(for: plainGroup).image == .symbol("bolt"), "kept in memory for the open editor")
        #expect(folders.style(for: folder) == GroupFolders.Style())
    }

    @Test("Stored styles with a bad colour or a missing symbol fall back per field")
    func loadsPartialStyles() {
        let folder = UUID()
        Defaults.store.set([folder.uuidString], forKey: Self.foldersKey)
        Defaults.store.set([
            folder.uuidString: ["color": "#12"],
            "not-a-uuid": ["symbol": "star"],
        ], forKey: Self.stylesKey)

        let style = GroupFolders().style(for: folder)
        #expect(style.image == .symbol(GroupFolders.Style.defaultSymbol))
        #expect(style.color == nil)
    }

    @Test("A group made automatically from an app's items is never a folder")
    func automaticGroups() {
        let folders = GroupFolders()
        #expect(!folders.isFolder(.automatic(.string("com.example.app"))))
    }

    @Test("A folder icon's label is looked up by its autosave name, for Thaw's own items only")
    func labels() {
        let name = GroupFolders.autosavePrefix + UUID().uuidString
        Defaults.store.set([name: "Chat apps"], forKey: GroupFolders.labelsKey)

        #expect(GroupFolders.label(for: MenuBarItemTag(namespace: .thaw, title: name)) == "Chat apps")
        #expect(LayoutEditorWorld.item(MenuBarItemTag(namespace: .thaw, title: name)).displayName == "Chat apps")
        #expect(GroupFolders.label(for: MenuBarItemTag(namespace: .thaw, title: "Thaw.ControlItem.Visible")) == nil)
        #expect(GroupFolders.label(for: MenuBarItemTag(namespace: .string("com.example.app"), title: name)) == nil)
        #expect(GroupFolders.label(for: MenuBarItemTag(namespace: .thaw, title: GroupFolders.autosavePrefix + "unknown")) == nil)
    }

    @Test("The symbol list starts with the folder shapes and has no duplicates")
    func symbols() {
        #expect(GroupFolders.Style.symbols.first == GroupFolders.Style.defaultSymbol)
        #expect(Set(GroupFolders.Style.symbols).count == GroupFolders.Style.symbols.count)
        #expect(GroupFolders.Style.symbols.allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil })
    }

    @Test("Without setup, a folder owns no window and the pointer is never on one")
    func beforeSetup() {
        let folders = GroupFolders()
        #expect(!folders.ownsWindowID(1))
        #expect(!folders.iconContainsPointer())
    }

    @Test("Setup drops folders whose group is gone, with their styles and icon labels")
    func setupPrunesStaleFolders() async throws {
        let stale = UUID()
        Defaults.store.set([stale.uuidString], forKey: Self.foldersKey)
        Defaults.store.set([stale.uuidString: ["symbol": "star"]], forKey: Self.stylesKey)
        Defaults.store.set([GroupFolders.autosavePrefix + stale.uuidString: "Old"], forKey: GroupFolders.labelsKey)
        let folders = GroupFolders()
        try #require(folders.isFolder(.user(stale)))

        // GroupFolders holds the app state weakly, so the test keeps it alive.
        let appState = AppState()
        folders.performSetup(with: appState)
        await waitUntil {
            !folders.isFolder(.user(stale))
        } tracking: {
            _ = folders.isFolder(.user(stale))
        }

        #expect(Defaults.store.stringArray(forKey: Self.foldersKey) == [])
        #expect((Defaults.store.dictionary(forKey: Self.stylesKey) as? [String: [String: String]])?.isEmpty == true)
        #expect((Defaults.store.dictionary(forKey: GroupFolders.labelsKey) as? [String: String])?.isEmpty == true)
        withExtendedLifetime(appState) {}
    }

    @Test("Making a group that no longer exists a folder leaves no folder behind")
    func folderForMissingGroup() {
        let folders = GroupFolders()
        let appState = AppState()
        folders.performSetup(with: appState)
        let missing = UUID()

        folders.setFolder(true, for: .user(missing), members: [])

        #expect(!folders.isFolder(.user(missing)))
        #expect(Defaults.store.stringArray(forKey: Self.foldersKey) == [])
        withExtendedLifetime(appState) {}
    }

    @Test("Undoing an ungroup makes the group a folder again, with its style, and saves both")
    func undoneUngroupRestoresFolder() async throws {
        let items = ["Alpha", "Beta"].map(LayoutEditorWorld.item)
        let world = LayoutEditorWorld()
        world.seat(items)
        let manager = world.appState.itemGroupManager
        let group = try #require(manager.createGroup(name: "Duo", items: items))
        let origin = MenuBarItemGroupOrigin.user(group.id)
        Defaults.store.set([group.id.uuidString], forKey: Self.foldersKey)
        let folders = GroupFolders()
        folders.setStyle(GroupFolders.Style(image: .symbol("star")), for: group.id)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false

        undoManager.beginUndoGrouping()
        UngroupUndo.ungroup(origin, name: "Duo", manager: manager, folders: folders, undoManager: undoManager)
        undoManager.endUndoGrouping()
        #expect(!manager.groupSet.groups.contains { $0.id == group.id })
        // An app state without the group makes the folders drop it. It is gone before the undo, so
        // the restored folder gets no icon in the real menu bar.
        do {
            let withoutGroup = AppState()
            folders.performSetup(with: withoutGroup)
            await waitUntil { !folders.isFolder(origin) }
            withExtendedLifetime(withoutGroup) {}
        }
        try #require(!folders.isFolder(origin))
        #expect(folders.style(for: group.id) == GroupFolders.Style())
        undoManager.undo()

        #expect(manager.groupSet.groups.contains { $0.id == group.id })
        #expect(folders.isFolder(origin))
        #expect(folders.style(for: group.id).image == .symbol("star"))
        let reloaded = GroupFolders()
        #expect(reloaded.isFolder(origin))
        #expect(reloaded.style(for: group.id).image == .symbol("star"))
    }

    @Test("A Thaw item's bar bounds are found by autosave name, ignoring other apps' items of that name")
    func barBounds() {
        let world = LayoutEditorWorld()
        let name = GroupFolders.autosavePrefix + UUID().uuidString
        let foreign = LayoutEditorWorld.item(MenuBarItemTag(namespace: .string("com.example.app"), title: name))
        let own = LayoutEditorWorld.item(MenuBarItemTag(namespace: .thaw, title: name))
        world.seat([foreign, own])

        #expect(world.appState.itemManager.barBounds(ofThawItemNamed: name) == own.bounds)
        #expect(world.appState.itemManager.barBounds(ofThawItemNamed: GroupFolders.autosavePrefix + "missing") == nil)
    }

    @Test("A folder is called by its group's name, or else by up to three of its members' names")
    func folderNames() throws {
        let items = ["Alpha", "Beta", "Gamma", "Delta"].map(LayoutEditorWorld.item)
        Defaults.set(Dictionary(uniqueKeysWithValues: items.map { ($0.uniqueIdentifier, $0.title ?? "") }), forKey: .menuBarItemCustomNames)
        let world = LayoutEditorWorld()
        world.seat(items)
        let manager = world.appState.itemGroupManager
        let named = try #require(manager.createGroup(name: "Chat apps", items: Array(items.prefix(2))))
        let nameless = try #require(manager.createGroup(name: nil, items: items))
        let folders = GroupFolders()
        folders.performSetup(with: world.appState)

        #expect(folders.folderName(for: named) == "Chat apps")
        #expect(folders.folderName(for: nameless) == ListFormatter.localizedString(byJoining: ["Alpha", "Beta", "Gamma"]))

        world.seat([])
        #expect(folders.folderName(for: nameless) == String(localized: "Folder"), "no member is on the bar to name it after")
    }

    @Test("A folder's place in Hidden is saved and read back by a new instance")
    func keepInHiddenRoundTrip() {
        let folder = UUID()
        Defaults.store.set([folder.uuidString], forKey: Self.foldersKey)
        let folders = GroupFolders()
        #expect(!folders.isKeptInHidden(folder), "folders keep their menu bar icon unless asked")

        folders.setStyle(GroupFolders.Style(keepsInHidden: true), for: folder)

        #expect(GroupFolders().isKeptInHidden(folder))
        folders.setStyle(GroupFolders.Style(), for: folder)
        #expect(!GroupFolders().isKeptInHidden(folder))
    }

    @Test("A folder with a picked image keeps both the image and its place in Hidden")
    func keepInHiddenWithPickedImage() {
        let folder = UUID()
        Defaults.store.set([folder.uuidString], forKey: Self.foldersKey)
        var style = GroupFolders.Style(keepsInHidden: true)
        style.choose(.data(Data([1, 2, 3])))
        GroupFolders().setStyle(style, for: folder)
        #expect(GroupFolders().style(for: folder) == style)
    }

    @Test("A tag names a folder only when it is Thaw's own and ends in an ID")
    func folderIDs() {
        let id = UUID()
        let name = GroupFolders.autosavePrefix + id.uuidString
        #expect(GroupFolders.folderID(for: MenuBarItemTag(namespace: .thaw, title: name)) == id)
        #expect(GroupFolders.folderID(for: MenuBarItemTag(namespace: .string("com.example.app"), title: name)) == nil)
        #expect(GroupFolders.folderID(for: MenuBarItemTag(namespace: .thaw, title: GroupFolders.autosavePrefix + "x")) == nil)
    }

    @Test("Moving a folder's icon from a menu keeps it in Hidden or brings it back, and ⌘Z undoes it")
    func moveIconFromMenu() {
        let folder = UUID()
        let world = LayoutEditorWorld()
        let folders = world.appState.groupFolders
        folders.restoreFolder(folder)
        let icon = LayoutEditorWorld.item(MenuBarItemTag(namespace: .thaw, title: GroupFolders.autosaveName(for: folder)))

        MenuBarSearchItemActions.move(icon, to: .hidden, appState: world.appState)
        #expect(folders.isKeptInHidden(folder))
        world.appState.layoutUndo.undo()
        #expect(!folders.isKeptInHidden(folder))
        world.appState.layoutUndo.redo()
        MenuBarSearchItemActions.move(icon, to: .visible, appState: world.appState)
        #expect(!folders.isKeptInHidden(folder))

        #expect(!folders.moveFolder(with: LayoutEditorWorld.item("Alpha"), to: .hidden, appState: world.appState))
    }

    @Test("The folder's menu in the Thaw Bar moves it to Visible or makes it a plain group again")
    func entryMenuActions() throws {
        let (world, _, folder) = try duo()
        let folders = world.appState.groupFolders
        useThawBar(world)
        func choose(_ index: Int) throws {
            let menu = try #require(folders.entryMenu(for: folder, appState: world.appState) { /* Not chosen here. */ })
            menu.performActionForItem(at: index)
        }
        folders.setKeptInHidden(true, for: folder, name: "Duo", undoManager: nil)
        try choose(0)
        #expect(folders.isFolder(.user(folder)))
        #expect(!folders.isKeptInHidden(folder))

        folders.setKeptInHidden(true, for: folder, name: "Duo", undoManager: nil)
        folders.performSetup(with: world.appState)
        try choose(1)
        #expect(!folders.isFolder(.user(folder)))
        world.appState.layoutUndo.undo()
        #expect(folders.isKeptInHidden(folder))
    }

    @Test("Undoing Ungroup puts a folder back in Hidden")
    func ungroupUndoKeepsPlace() throws {
        let (world, _, folder) = try duo()
        let folders = world.appState.groupFolders
        folders.setKeptInHidden(true, for: folder, name: "Duo", undoManager: nil)
        useThawBar(world)
        folders.performSetup(with: world.appState)
        let undo = UndoManager()
        UngroupUndo.ungroup(.user(folder), name: "Duo", manager: world.appState.itemGroupManager, folders: folders, undoManager: undo)
        #expect(world.appState.itemGroupManager.groupSet.groups.isEmpty)
        undo.undo()
        #expect(folders.isKeptInHidden(folder))
    }

    @Test("Move to ticks Hidden for a folder kept there")
    func moveMenuTicksHidden() throws {
        let (world, _, folder) = try duo()
        let icon = GroupFolders.entryItem(for: folder)
        func ticked() -> [String] {
            LayoutBarItemMenu.moveEntry(for: icon, appState: world.appState).submenu?.items.filter { $0.state == .on }.map(\.title) ?? []
        }
        #expect(ticked() == [MenuBarSection.Name.visible.localizedName])
        world.appState.groupFolders.setKeptInHidden(true, for: folder, name: "Duo", undoManager: nil)
        #expect(ticked() == [MenuBarSection.Name.hidden.localizedName])
    }

    @Test("A folder can't go in Always Hidden, and says why")
    func folderRefusesAlwaysHidden() {
        let folder = UUID()
        let world = LayoutEditorWorld()
        let folders = world.appState.groupFolders
        folders.restoreFolder(folder)
        let icon = GroupFolders.entryItem(for: folder)

        MenuBarSearchItemActions.move(icon, to: .alwaysHidden, appState: world.appState)

        #expect(!folders.isKeptInHidden(folder))
        #expect(world.appState.layoutFeedback.refusal != nil)
        #expect(LayoutVisibilityChoices.reason(moving: icon, to: .alwaysHidden, experimentalSystemItemHiding: false) != nil)
        #expect(LayoutVisibilityChoices.reason(moving: icon, to: .hidden, experimentalSystemItemHiding: false) == nil)
    }

    @Test("Moving one item of a kept folder moves the folder, or explains why it can't")
    func memberMovesFolder() throws {
        let (world, items, folder) = try duo()
        let folders = world.appState.groupFolders
        let groups = world.appState.itemGroupManager.groupSet.groups
        #expect(folders.folder(movedBy: items[0], groups: groups) == nil, "a folder in the menu bar leaves its items to ordinary moves")
        folders.setKeptInHidden(true, for: folder, name: "Duo", undoManager: nil)
        #expect(folders.folder(movedBy: items[0], groups: groups) == folder)

        MenuBarSearchItemActions.move(items[0], to: .hidden, appState: world.appState)
        #expect(folders.isKeptInHidden(folder))
        #expect(world.appState.layoutFeedback.refusal != nil)
        MenuBarSearchItemActions.move(items[0], to: .visible, appState: world.appState)
        #expect(!folders.isKeptInHidden(folder))
    }

    @Test("A folder in Hidden keeps its menu bar icon while a display opens Hidden in the menu bar")
    func iconPerDisplay() {
        let settings = LayoutEditorWorld().appState.settings.displaySettings
        settings.configurations = [:]
        settings.globalConfiguration = .defaultConfiguration.withUseThawBar(true)
        #expect(GroupFolders.opensHiddenInThawBar(on: [CGMainDisplayID()], settings: settings))
        settings.globalConfiguration = .defaultConfiguration.withUseThawBar(false)
        #expect(!GroupFolders.opensHiddenInThawBar(on: [CGMainDisplayID()], settings: settings))
    }

    @Test("A folder turned off forgets its place in Hidden, and ⌘Z restores it")
    func turningOffForgetsPlace() throws {
        let (world, items, folder) = try duo()
        let folders = world.appState.groupFolders
        folders.setKeptInHidden(true, for: folder, name: "Duo", undoManager: nil)
        useThawBar(world)
        folders.performSetup(with: world.appState)
        let undo = UndoManager()
        LayoutEditUndo.setFolder(false, for: .user(folder), members: items, name: "Duo", manager: world.appState.itemGroupManager, folders: folders, undoManager: undo)
        #expect(!folders.isFolder(.user(folder)))
        #expect(!folders.style(for: folder).keepsInHidden)

        undo.undo()
        #expect(folders.isKeptInHidden(folder))
        undo.redo()
        #expect(!folders.isFolder(.user(folder)))
        #expect(!folders.style(for: folder).keepsInHidden)
    }

    @Test("A kept folder's items wait in Always Hidden while it is on, and only those elsewhere move there")
    func memberPlacement() throws {
        let (world, items, folder) = try duo()
        let controller = RecordingSectionController()
        controller.itemSections = [items[0].uniqueIdentifier: .alwaysHidden]
        world.appState.menuBarManager.sectionController = controller
        let folders = world.appState.groupFolders
        useThawBar(world)
        folders.setKeptInHidden(true, for: folder, name: "Duo", undoManager: nil)
        folders.performSetup(with: world.appState)

        world.appState.settings.layout.enableAlwaysHiddenSection = true
        #expect(folders.memberSection(of: folder) == .alwaysHidden)
        #expect(folders.misplacedMembers(of: folder, for: .alwaysHidden, appState: world.appState) == [items[1]])
        world.appState.settings.layout.enableAlwaysHiddenSection = false
        #expect(folders.memberSection(of: folder) == .hidden)
        #expect(folders.misplacedMembers(of: folder, for: .hidden, appState: world.appState) == [items[0]])
    }

    @Test("A profile brings back its folders, and one saved without folders leaves them alone")
    func profileFolders() throws {
        let (world, _, folder) = try duo()
        let appState = world.appState
        let folders = appState.groupFolders
        folders.setStyle(GroupFolders.Style(image: .symbol("star"), keepsInHidden: true), for: folder)
        var layout = MenuBarLayoutSnapshot(savedSectionOrder: [:], pinnedHiddenBundleIDs: [], pinnedAlwaysHiddenBundleIDs: [], customNames: [:])
        layout.itemGroups = appState.itemGroupManager.snapshot()
        let saved = try JSONDecoder().decode(MenuBarLayoutSnapshot.self, from: JSONEncoder().encode(layout.including(.saved())))

        folders.restore(GroupFolderState(folders: [], styles: [:]))
        #expect(!folders.isFolder(.user(folder)))
        folders.apply(layout, to: appState.itemGroupManager)
        #expect(!folders.isFolder(.user(folder)), "an older profile stores no folders")

        folders.apply(saved, to: appState.itemGroupManager)
        #expect(folders.isKeptInHidden(folder))
        #expect(folders.style(for: folder).image == .symbol("star"))
        #expect(GroupFolderState.saved() == saved.folders)
    }

    /// A folder of two items in a world where no menu bar icon is made for it.
    private func duo() throws -> (world: LayoutEditorWorld, items: [MenuBarItem], folder: UUID) {
        let world = LayoutEditorWorld()
        let items = ["Alpha", "Beta"].map(LayoutEditorWorld.item)
        world.seat(items, in: .hidden)
        let group = try #require(world.appState.itemGroupManager.createGroup(name: "Duo", items: items))
        world.appState.groupFolders.restoreFolder(group.id)
        return (world, items, group.id)
    }

    private func useThawBar(_ world: LayoutEditorWorld) {
        world.appState.settings.displaySettings.configurations = [:]
        world.appState.settings.displaySettings.globalConfiguration = .defaultConfiguration.withUseThawBar(true)
    }

    @Test("A folder's place in Hidden is stored with its look and read back, and old entries have none")
    func hiddenPlaceRoundTrip() {
        var style = GroupFolders.Style(keepsInHidden: true)
        #expect(GroupFolders.Style(storedEntry: style.storedEntry).hiddenPlace == nil, "a folder that was never dropped has no place")
        style.hiddenPlace = []
        #expect(GroupFolders.Style(storedEntry: style.storedEntry) == style, "first in Hidden is a place too")
        style.hiddenPlace = ["com.example.Alpha:Alpha", "com.example.Beta:Beta"]
        #expect(GroupFolders.Style(storedEntry: style.storedEntry) == style)
    }

    @Test("A folder dropped in Hidden is listed where it was dropped, and ⌘Z puts it back")
    func entryKeepsItsDroppedPlace() throws {
        let (world, _, folder) = try duo()
        let folders = world.appState.groupFolders
        folders.setStyle(GroupFolders.Style(keepsInHidden: true), for: folder)
        let others = ["X", "Y", "Z"].map(LayoutEditorWorld.item)
        let entry = GroupFolders.entryItem(for: folder)
        let listing = GroupFolders.Listing(appState: world.appState)
        #expect(folders.listing(others, in: .hidden, listing) == others + [entry], "a folder with no place yet goes last")

        let dropped = [others[0], entry, others[1], others[2]]
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        folders.setPlaces([folder: GroupFolders.hiddenPlace(of: folder, in: dropped.map(\.uniqueIdentifier))], name: "Duo", undoManager: undo)
        undo.endUndoGrouping()
        #expect(undo.undoActionName == "Move Duo")
        #expect(folders.style(for: folder).hiddenPlace == [others[0].canonicalIdentifier])
        #expect(folders.listing(others, in: .hidden, listing) == dropped)
        #expect(GroupFolders().style(for: folder).hiddenPlace == [others[0].canonicalIdentifier], "the place is saved")

        folders.setPlaces([folder: GroupFolders.hiddenPlace(of: folder, in: ([entry] + others).map(\.uniqueIdentifier))], name: "Duo", undoManager: nil)
        #expect(folders.listing(others, in: .hidden, listing) == [entry] + others, "dropped first, it stays first")

        folders.setPlaces([folder: [others[0].canonicalIdentifier]], name: "Duo", undoManager: nil)
        undo.undo()
        #expect(folders.listing(others, in: .hidden, listing) == others + [entry])
    }

    @Test("A reorder of Hidden notes each kept folder's place, and its undo puts the place back")
    func reorderNotesPlaces() throws {
        let (world, _, folder) = try duo()
        let appState = world.appState
        let folders = appState.groupFolders
        folders.setStyle(GroupFolders.Style(keepsInHidden: true), for: folder)
        let others = ["X", "Y"].map(LayoutEditorWorld.item)
        let entry = GroupFolders.entryItem(for: folder)
        let undo = UndoManager()
        undo.groupsByEvent = false

        undo.beginUndoGrouping()
        LayoutBarKeyboard.applySectionOrder(
            [others[0], entry, others[1]], previousOrder: others + [entry], section: .hidden, appState: appState, undoManager: undo, actionName: "Move"
        )
        undo.endUndoGrouping()
        #expect(folders.style(for: folder).hiddenPlace == [others[0].canonicalIdentifier])

        undo.undo()
        #expect(folders.style(for: folder).hiddenPlace == others.map(\.canonicalIdentifier))

        LayoutBarKeyboard.applySectionOrder([entry] + others, previousOrder: others, section: .visible, appState: appState, undoManager: nil, actionName: "Move")
        #expect(folders.style(for: folder).hiddenPlace == others.map(\.canonicalIdentifier), "only Hidden's order places a folder")
        LayoutBarKeyboard.applySectionOrder(others, previousOrder: others, section: .hidden, appState: appState, undoManager: nil, actionName: "Move")
        #expect(folders.style(for: folder).hiddenPlace == others.map(\.canonicalIdentifier), "an order without the folder leaves its place")
    }

    @Test("A folder that isn't kept in Hidden gets no place from Hidden's order")
    func onlyKeptFoldersArePlaced() throws {
        let (world, _, folder) = try duo()
        let folders = world.appState.groupFolders
        folders.notePlaces(inHiddenOrder: [GroupFolders.entryItem(for: folder).uniqueIdentifier])
        #expect(folders.style(for: folder).hiddenPlace == nil)
    }

    @Test("A folder's entry takes its saved place in Hidden, or the end when it has none")
    func entryPlacement() {
        let items = ["Alpha", "Beta", "Gamma"].map(LayoutEditorWorld.item)
        let ids = items.map(\.canonicalIdentifier)
        let entry = GroupFolders.entryItem(for: UUID())
        let own = entry.canonicalIdentifier

        #expect(GroupFolders.placing(entry, in: items, order: [ids[0], own, ids[1], ids[2]]) == [items[0], entry, items[1], items[2]])
        #expect(GroupFolders.placing(entry, in: items, order: [own] + ids) == [entry] + items)
        #expect(GroupFolders.placing(entry, in: items, order: ids) == items + [entry])
        #expect(GroupFolders.placing(entry, in: [], order: [ids[0], own]) == [entry])
    }
}
