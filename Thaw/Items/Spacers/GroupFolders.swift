//
//  GroupFolders.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Observation

/// Folder groups move members to Hidden and open them in a dedicated Thaw Bar; their Thaw-owned icons cannot hide individually,
/// so a folder kept in Hidden has no icon in the menu bar; see GroupFolders+ThawBar.
/// Folder state stays outside MenuBarItemGroup to preserve the prebuilt runtime kit's layout.
@MainActor
@Observable
final class GroupFolders {
    /// Thaw.Proxy. excludes folder icons from new-item relocation and search.
    static nonisolated let autosavePrefix = "Thaw.Proxy.Folder."
    /// Autosave name to the folder's name, readable off the main actor for
    /// MenuBarItem.displayName.
    static nonisolated let labelsKey = "MenuBarItemGroupManager.folderLabels"
    static nonisolated let foldersKey = "MenuBarItemGroupManager.folderGroups"

    static nonisolated let stylesKey = "MenuBarItemGroupManager.folderStyles"

    @ObservationIgnored private let diagLog = DiagLog(category: "GroupFolders")
    @ObservationIgnored private(set) weak var appState: AppState?
    /// Set in the settings process, where the app saves the folders and has their icons.
    @ObservationIgnored var remote: LayoutRemote?
    private(set) var folderIDs: Set<UUID>
    private(set) var styles: [UUID: Style]
    @ObservationIgnored private var statusItems: [UUID: NSStatusItem] = [:]
    @ObservationIgnored private var observationTasks: [Task<Void, Never>] = []
    @ObservationIgnored private var displayChanges: AnyCancellable?
    /// The folder open under the Thaw Bar.
    var openFolder: UUID?

    init() {
        folderIDs = Self.loadFolderIDs()
        styles = Self.loadStyles()
    }

    /// Takes a profile's folders in place of the current ones, without moving any item.
    func restore(_ state: GroupFolderState) {
        guard remote == nil else { return }
        Defaults.store.set(state.folders, forKey: Self.foldersKey)
        Defaults.store.set(state.styles, forKey: Self.stylesKey)
        folderIDs = Self.loadFolderIDs()
        styles = Self.loadStyles()
        reconcileAndReread()
        statusItems.keys.forEach(applyStyle)
    }

    private static func loadFolderIDs() -> Set<UUID> {
        Set(GroupFolderState.saved().folders.compactMap(UUID.init(uuidString:)))
    }

    func style(for id: UUID) -> Style {
        styles[id] ?? Style()
    }

    func setStyle(_ style: Style, for id: UUID) {
        let movesIcon = style.keepsInHidden != self.style(for: id).keepsInHidden
        styles[id] = style == Style() ? nil : style
        if let remote {
            remote.send(.groups(.setStyle(style.storedEntry, of: id)))
            return
        }
        persist()
        applyStyle(to: id)
        guard movesIcon else { return }
        reconcile()
        rereadBar()
    }

    private static func loadStyles() -> [UUID: Style] {
        var styles: [UUID: Style] = [:]
        for (key, entry) in GroupFolderState.saved().styles {
            guard let id = UUID(uuidString: key) else { continue }
            styles[id] = Style(storedEntry: entry)
        }
        return styles
    }

    func performSetup(with appState: AppState) {
        self.appState = appState
        let groupManager = appState.itemGroupManager
        let displaySettings = appState.settings.displaySettings
        let layout = appState.settings.layout
        observationTasks = [
            Task { @MainActor [weak self] in
                for await _ in Observations({ (groupManager.groupSet, displaySettings.configurations, displaySettings.globalConfiguration) }) {
                    self?.reconcileAndReread()
                }
            },
            // Turning Always Hidden on or off changes where a kept folder's items wait.
            Task { @MainActor [weak self] in
                for await _ in Observations({ layout.isAlwaysHiddenSectionEnabled }).removeDuplicates().dropFirst() {
                    guard let self else { return }
                    folderIDs.filter(isKeptInHidden).forEach(moveMembers)
                }
            },
        ]
        displayChanges = appState.displayEnvironment.settlements.sink { [weak self] _ in self?.reconcileAndReread() }
    }

    static nonisolated func label(for tag: MenuBarItemTag) -> String? {
        guard tag.isThawOwnedNamespace, tag.title.hasPrefix(autosavePrefix) else { return nil }
        let labels = Defaults.store.dictionary(forKey: labelsKey) as? [String: String]
        return labels?[tag.title]
    }

    func isFolder(_ origin: MenuBarItemGroupOrigin) -> Bool {
        guard case let .user(id) = origin else { return false }
        return folderIDs.contains(id)
    }

    /// Turns a group into a folder, moving its items to Hidden, or back into
    /// a plain group, moving them to Visible. A new folder also takes the other
    /// items of its members' apps, and starts in the menu bar unless keptInHidden. Returns the items it moved.
    @discardableResult
    func setFolder(_ isFolder: Bool, for origin: MenuBarItemGroupOrigin, members: [MenuBarItem], keptInHidden: Bool = false) -> [MenuBarItem] {
        guard let appState, remote == nil else { return [] }
        let groupManager = appState.itemGroupManager
        // macOS hides an app as a whole, so an app left partly outside the folder would show in two places.
        let moving = isFolder ? AppSiblingSections.withAppSiblings(members, among: appState.itemManager.managedItems) : members
        guard let id = groupManager.userGroupID(for: origin, members: moving) else { return [] }
        if isFolder {
            folderIDs.insert(id)
            addMissing(moving, to: id, groupManager: groupManager)
        } else {
            folderIDs.remove(id)
        }
        if style(for: id).keepsInHidden != keptInHidden {
            styles[id, default: Style()].keepsInHidden = keptInHidden
        }
        persist()
        reconcile()
        MenuBarSearchItemActions.move(moving, to: isFolder ? memberSection(of: id) : .visible, appState: appState)
        diagLog.info("Group \(id.uuidString) is \(isFolder ? "now" : "no longer") a folder")
        return moving
    }

    func ownsWindowID(_ windowID: CGWindowID) -> Bool {
        statusItems.values.contains { $0.button?.window?.windowServerID == windowID }
    }

    /// Whether the pointer is on a folder icon, so the panel's outside-click
    /// dismissal leaves that icon's own toggle to it.
    func iconContainsPointer() -> Bool {
        guard let itemManager = appState?.itemManager, let pointer = MouseHelpers.locationCoreGraphics else {
            return false
        }
        return statusItems.keys.contains { id in
            itemManager.barBounds(ofThawItemNamed: Self.autosaveName(for: id))?.contains(pointer) == true
        }
    }

    /// Marks a group a folder again after an undone ungroup; its items are still in Hidden.
    func restoreFolder(_ id: UUID) {
        folderIDs.insert(id)
        persist()
        reconcile()
    }

    private func persist() {
        guard remote == nil else { return }
        let saved = state
        Defaults.store.set(saved.folders, forKey: Self.foldersKey)
        Defaults.store.set(saved.styles, forKey: Self.stylesKey)
    }

    private func applyStyle(to id: UUID) {
        guard let button = statusItems[id]?.button else { return }
        button.image = OwnStatusItemSpacing.padded(style(for: id).menuBarImage())
    }

    /// Whether the folder has no menu bar icon: it is kept in Hidden, and Hidden can show it on every display.
    private func hidesIcon(_ id: UUID) -> Bool {
        guard isKeptInHidden(id), let appState else { return false }
        return Self.opensHiddenInThawBar(on: NSScreen.screens.map(\.displayID), settings: appState.settings.displaySettings)
    }

    private func reconcileAndReread() {
        let icons = Set(statusItems.keys)
        reconcile()
        if icons != Set(statusItems.keys) { rereadBar() }
    }

    private func reconcile() {
        guard let appState, remote == nil else { return }
        let groups = appState.itemGroupManager.groupSet.groups
        let live = Set(groups.map(\.id))
        if !folderIDs.isSubset(of: live) {
            folderIDs.formIntersection(live)
            styles = styles.filter { folderIDs.contains($0.key) }
            persist()
        }
        for (id, statusItem) in statusItems where !folderIDs.contains(id) || hidesIcon(id) {
            NSStatusBar.system.removeStatusItem(statusItem)
            statusItems[id] = nil
        }
        var labels: [String: String] = [:]
        for group in groups where folderIDs.contains(group.id) {
            let name = folderName(for: group)
            labels[Self.autosaveName(for: group.id)] = name
            guard !hidesIcon(group.id) else { continue }
            let statusItem = statusItems[group.id] ?? makeStatusItem(for: group.id)
            statusItem.button?.toolTip = name
            statusItem.button?.setAccessibilityLabel(name)
        }
        Defaults.store.set(labels, forKey: Self.labelsKey)
    }

    func folderName(for group: MenuBarItemGroup) -> String {
        if let name = group.name {
            return name
        }
        let items = appState?.itemManager.managedItems ?? []
        let names = group.memberIdentifiers.compactMap { identifier in
            items.first { $0.canonicalIdentifier == identifier }?.displayName
        }
        return names.isEmpty
            ? String(localized: "Folder")
            : ListFormatter.localizedString(byJoining: Array(names.prefix(3)))
    }

    static func autosaveName(for id: UUID) -> String {
        autosavePrefix + id.uuidString
    }

    private func makeStatusItem(for id: UUID) -> NSStatusItem {
        let name = Self.autosaveName(for: id)
        UserDefaults.standard.set(true, forKey: "NSStatusItem Visible \(name)")
        UserDefaults.standard.set(true, forKey: "NSStatusItem VisibleCC \(name)")
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = name
        statusItem.button?.setAccessibilityIdentifier(name)
        statusItem.button?.identifier = NSUserInterfaceItemIdentifier(id.uuidString)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(iconClicked(_:))
        statusItems[id] = statusItem
        applyStyle(to: id)
        assertWindowTitle(name, for: id, attempt: 0)
        diagLog.info("Created the folder icon for group \(id.uuidString)")
        return statusItem
    }

    /// Without the window title the item cache tags a new icon as a generic
    /// Item-0; the button window often appears only after creation.
    private func assertWindowTitle(_ name: String, for id: UUID, attempt: Int) {
        guard let statusItem = statusItems[id] else { return }
        if let window = statusItem.button?.window {
            window.title = name
        } else if attempt < 20 {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                self?.assertWindowTitle(name, for: id, attempt: attempt + 1)
            }
        }
    }

    @objc private func iconClicked(_ sender: NSStatusBarButton) {
        guard let appState,
              let raw = sender.identifier?.rawValue,
              let id = UUID(uuidString: raw),
              let group = appState.itemGroupManager.groupSet.groups.first(where: { $0.id == id })
        else { return }
        let panel = appState.menuBarManager.thawBarPanel
        if panel.isVisible, panel.presentation == .folder, panel.folderMemberIdentifiers == group.memberIdentifiers {
            panel.close()
            return
        }
        guard let screen = sender.window?.screen ?? NSScreen.activeMenuBarScreenOrMain else { return }
        panel.show(
            section: .hidden,
            on: screen,
            presentation: .folder,
            folderMembers: group.memberIdentifiers,
            openedFrom: appState.itemManager.barBounds(ofThawItemNamed: Self.autosaveName(for: id))
        )
    }
}

extension GroupFolders {
    /// In the settings process, shows the folders as the app has them. appState has the items that name them.
    func mirror(_ state: GroupFolderState, in appState: AppState) {
        self.appState = appState
        var latest = [UUID: Style]()
        for (key, entry) in state.styles {
            guard let id = UUID(uuidString: key) else { continue }
            var style = Style(storedEntry: entry)
            // The stored form leaves out an image picked before the current icon, which is still offered.
            style.lastCustomImage = style.lastCustomImage ?? styles[id]?.lastCustomImage
            latest[id] = style
        }
        let shown = Set(state.folders.compactMap(UUID.init(uuidString:)))
        if folderIDs != shown {
            folderIDs = shown
        }
        if styles != latest {
            styles = latest
        }
    }
}

extension MenuBarItemManager {
    /// Where one of Thaw's own status items is on the bar, by autosave name. On macOS 27 its
    /// window has no real frame, so the item cache's accessibility bounds are the only measure. On a
    /// covered bar it is where the cover shows it.
    func barBounds(ofThawItemNamed autosaveName: String) -> CGRect? {
        coveredBar?.cover?.bounds(ofOwnItem: autosaveName) ?? managedItems.first { $0.tag.isThawOwnedNamespace && $0.tag.title == autosaveName }?.bounds
    }
}
