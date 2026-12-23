//
//  GroupFolders+BatchMoves.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Moves of several items at once. A folder among them moves as a folder, and the rest as ordinary items.
extension GroupFolders {
    /// A batch move split into the folders that change place and what is left for the ordinary move.
    struct BatchMove {
        /// Whether each folder that changes place is to be kept in Hidden.
        var places = [UUID: Bool]()
        var rest: LayoutBatchMovePlan
    }

    /// The sections a batch move can take item to, given those its assignment allows.
    func sections(for item: MenuBarItem, groups: [MenuBarItemGroup], assignable: Set<MenuBarSectionName>) -> Set<MenuBarSectionName> {
        guard let id = folder(movedBy: item, groups: groups) else { return assignable }
        return Self.folderID(for: item.tag) != nil ? [.visible, .hidden] : assignable.intersection([.visible, memberSection(of: id)])
    }

    /// Takes the folders that change place out of plan. Their items follow from where the folder is.
    func split(_ plan: LayoutBatchMovePlan, groups: [MenuBarItemGroup], sectionOf: (String) -> MenuBarSectionName?) -> BatchMove {
        var places = [UUID: Bool]()
        for group in groups where isFolder(.user(group.id)) {
            let isKept = isKeptInHidden(group.id)
            let movesIcon = plan.itemIDs.contains { isIcon($0, of: group) }
            if plan.target == .visible, isKept, movesIcon || plan.itemIDs.contains(where: { isMember($0, of: group) }) {
                places[group.id] = false
            } else if plan.target == .hidden, !isKept, movesIcon {
                places[group.id] = true
            }
        }
        guard !places.isEmpty else { return BatchMove(rest: plan) }
        let moving = groups.filter { places[$0.id] != nil }
        let isFolderPart = { (id: String) in moving.contains { self.isIcon(id, of: $0) || self.isMember(id, of: $0) } }
        let itemIDs = plan.itemIDs.filter { !isFolderPart($0) }
        return BatchMove(places: places, rest: LayoutBatchMovePlan(
            itemIDs: itemIDs,
            source: itemIDs.lazy.compactMap(sectionOf).first { $0 != plan.target } ?? plan.target,
            target: plan.target,
            previousTargetOrder: plan.previousTargetOrder,
            // In Hidden the order says where the folder's entry goes.
            targetOrder: plan.target == .hidden ? plan.targetOrder : plan.targetOrder.filter { !isFolderPart($0) }
        ))
    }

    /// The folders kept in Hidden now.
    func keptFolders(in groups: [MenuBarItemGroup]) -> Set<UUID> {
        Set(groups.map(\.id).filter(isKeptInHidden))
    }

    /// Puts folders in Hidden or back in the menu bar, without an undo step of their own.
    func setPlaces(_ places: [UUID: Bool]) {
        for (id, isKept) in places {
            setKeptInHidden(isKept, for: id, name: "", undoManager: nil)
        }
    }

    /// Whether a move is of one of these folders' icon or items.
    func isMove(_ move: LayoutBatchMove, ofAny folders: [UUID: Bool], groups: [MenuBarItemGroup]) -> Bool {
        groups.contains { group in
            folders[group.id] != nil && move.itemIDs.contains { isIcon($0, of: group) || isMember($0, of: group) }
        }
    }

    private func isIcon(_ identifier: String, of group: MenuBarItemGroup) -> Bool {
        MenuBarItemTag.canonicalPersistentIdentifier(identifier) == Self.entryItem(for: group.id).canonicalIdentifier
    }

    private func isMember(_ identifier: String, of group: MenuBarItemGroup) -> Bool {
        group.contains(MenuBarItemTag.canonicalPersistentIdentifier(identifier))
    }
}
