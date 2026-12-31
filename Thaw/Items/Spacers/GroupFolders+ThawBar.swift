//
//  GroupFolders+ThawBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Folders kept in Hidden. Thaw's own icons can't be hidden, so the folder has none in the menu bar unless a
/// display opens Hidden there. Hidden lists an entry for it, and its members wait in Always Hidden until the entry is clicked.
extension GroupFolders {
    /// What the lists of a section's items read besides the items themselves.
    struct Listing {
        let groups: [MenuBarItemGroup]
        /// Every item found in the menu bar, whatever its section.
        let allItems: [MenuBarItem]

        @MainActor
        init(appState: AppState) {
            groups = appState.itemGroupManager.groupSet.groups
            allItems = appState.itemInventory.managedItems
        }
    }

    /// A section's items with an entry in Hidden for each kept folder that has a member running, at the place it
    /// was dropped. Hidden's saved order can't hold it: the runtime keeps only items in the menu bar there.
    /// The Thaw Bar also leaves out members still in Hidden, as all are while Always Hidden is off.
    func listing(_ items: [MenuBarItem], in section: MenuBarSection.Name, _ listing: @autoclosure () -> Listing, hidesMembers: Bool = false) -> [MenuBarItem] {
        guard keepsAnyInHidden else { return items }
        let listing = listing()
        let kept = listing.groups.filter { isKeptInHidden($0.id) }
        guard !kept.isEmpty else { return items }
        // The icon can still be in the item cache for a moment after it left the menu bar.
        var listed = items.filter { item in Self.folderID(for: item.tag).map { !isKeptInHidden($0) } ?? true }
        guard section == .hidden else { return listed }
        if hidesMembers {
            listed.removeAll { item in kept.contains { $0.contains(item.canonicalIdentifier) } }
        }
        for group in kept where listing.allItems.contains(where: { group.contains($0.canonicalIdentifier) }) {
            let entry = Self.entryItem(for: group.id)
            let order = style(for: group.id).hiddenPlace.map { $0 + [entry.canonicalIdentifier] } ?? []
            listed = Self.placing(entry, in: listed, order: order)
        }
        return listed
    }

    /// The entry after the last item the saved order puts before it, or at the end when the order doesn't list it.
    static nonisolated func placing(_ entry: MenuBarItem, in items: [MenuBarItem], order: [String]) -> [MenuBarItem] {
        let order = order.map(MenuBarItemTag.canonicalPersistentIdentifier)
        guard let place = order.firstIndex(of: entry.canonicalIdentifier) else { return items + [entry] }
        let before = Set(order[..<place])
        let index = items.lastIndex { before.contains($0.canonicalIdentifier) }.map { $0 + 1 } ?? 0
        var placed = items
        placed.insert(entry, at: index)
        return placed
    }

    /// Checked first, since the bar asks on every draw and most people keep no folder in Hidden.
    private var keepsAnyInHidden: Bool {
        folderIDs.contains { styles[$0]?.keepsInHidden == true }
    }

    func isKeptInHidden(_ id: UUID) -> Bool {
        isFolder(.user(id)) && style(for: id).keepsInHidden
    }

    /// Keeps the folder in Hidden or gives it back its menu bar icon, as one undo step.
    func setKeptInHidden(_ isKept: Bool, for id: UUID, name: String, undoManager: UndoManager?) {
        guard isKeptInHidden(id) != isKept else { return }
        var updated = style(for: id)
        updated.keepsInHidden = isKept
        setStyle(updated, for: id)
        moveMembers(of: id)
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] folders in
            folders.setKeptInHidden(!isKept, for: id, name: name, undoManager: undoManager)
        }
        undoManager?.setActionName(String(localized: "Folder Setting for \(name)", comment: "Undo menu action name for showing a group as a folder or not"))
    }

    /// The items before the folder's entry or icon in an order of Hidden, nil when the order doesn't have it.
    static func hiddenPlace(of id: UUID, in identifiers: [String]) -> [String]? {
        let ordered = identifiers.map(MenuBarItemTag.canonicalPersistentIdentifier)
        guard let index = ordered.firstIndex(of: entryItem(for: id).canonicalIdentifier) else { return nil }
        return Array(ordered[..<index])
    }

    /// Notes where each kept folder is in an order of Hidden that Layout saves, which the runtime saves without it.
    /// Without an undo step: undoing the edit that saved the order saves the old order, and notes the old places.
    func notePlaces(inHiddenOrder identifiers: [String]) {
        guard keepsAnyInHidden else { return }
        for id in folderIDs where isKeptInHidden(id) {
            guard let place = Self.hiddenPlace(of: id, in: identifiers), place != style(for: id).hiddenPlace else { continue }
            var updated = style(for: id)
            updated.hiddenPlace = place
            setStyle(updated, for: id)
        }
    }

    /// Saves an order Layout made for a section, and notes where the folders in Hidden are in it.
    func save(_ order: [MenuBarItem], of section: MenuBarSection.Name, to controller: any MenuBarSectionControlling) {
        controller.setLaneOrder(from: order, for: section)
        if section == .hidden {
            notePlaces(inHiddenOrder: order.map(\.uniqueIdentifier))
        }
    }

    /// Notes where each kept folder is in an order of Hidden that a folder's drop made, as one undo step.
    /// Every folder is noted, since a folder dropped in front of another changes the items before that one too.
    func setPlaces(inHiddenOrder identifiers: [String], name: String, undoManager: UndoManager?) {
        let kept = folderIDs.filter { isKeptInHidden($0) }
        let places = kept.map { ($0, Self.hiddenPlace(of: $0, in: identifiers) ?? style(for: $0).hiddenPlace) }
        setPlaces(Dictionary(uniqueKeysWithValues: places), name: name, undoManager: undoManager)
    }

    /// Lists each folder after the items its place names, as one undo step.
    func setPlaces(_ places: [UUID: [String]?], name: String, undoManager: UndoManager?) {
        let previous = Dictionary(uniqueKeysWithValues: places.keys.map { ($0, style(for: $0).hiddenPlace) })
        guard previous != places else { return }
        for (id, place) in places {
            var updated = style(for: id)
            updated.hiddenPlace = place
            setStyle(updated, for: id)
        }
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] folders in
            folders.setPlaces(previous, name: name, undoManager: undoManager)
        }
        undoManager?.setActionName(String(localized: "Move \(name)"))
    }

    /// The badge on a kept folder's entry, for the apps of its members.
    func badge(for id: UUID, from badges: HiddenAppBadges, appState: AppState) -> String? {
        guard let group = appState.itemGroupManager.groupSet.groups.first(where: { $0.id == id }) else { return nil }
        return badges.label(forAppsOf: appState.itemInventory.managedItems.filter { group.contains($0.canonicalIdentifier) })
    }

    /// The folder a tag names, for a folder icon in the menu bar or an entry in Hidden.
    static nonisolated func folderID(for tag: MenuBarItemTag) -> UUID? {
        guard tag.isThawOwnedNamespace, tag.title.hasPrefix(autosavePrefix) else { return nil }
        return UUID(uuidString: String(tag.title.dropFirst(autosavePrefix.count)))
    }

    /// Whether an item is a kept folder's entry, which is never in the menu bar and so has no picture.
    static nonisolated func isEntry(_ item: MenuBarItem) -> Bool {
        item.windowID == 0 && folderID(for: item.tag) != nil
    }

    /// A kept folder has no item in the menu bar, but the lists of items need one.
    static func entryItem(for id: UUID) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: .thaw, title: autosaveName(for: id)),
            windowID: 0,
            ownerPID: ProcessInfo.processInfo.processIdentifier,
            sourcePID: nil,
            bounds: .zero,
            title: autosaveName(for: id),
            isOnScreen: false
        )
    }
}
