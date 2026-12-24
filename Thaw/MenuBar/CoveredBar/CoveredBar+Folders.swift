//
//  CoveredBar+Folders.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension CoveredBar {
    /// Nil once it closed. The section stays open and keeps its pictures.
    func hangingFolderDidChange(_ members: [String]?) {
        guard let section = contents?.section else { return }
        thawBarDidShow(Contents(section: section, folder: members))
    }

    /// Fills in items the list lacks for now, as they were when the folder opened.
    func completing(_ items: [MenuBarItem], ofFolder members: [String]) -> [MenuBarItem] {
        guard let opened = cover?.folders[members] else { return items }
        return Self.items(of: members, in: items, orElse: opened)
    }

    /// On a hidden bar the item list is short, and what the cover lists fills it up.
    func folderItems(_ members: [String], listed: [MenuBarSection.Name: [MenuBarItem]]) -> [MenuBarItem] {
        let items = ThawBarItems.items(in: .hidden, folderMembers: members, itemManager: manager, menuBarManager: appState.menuBarManager)
        return Self.items(of: members, in: items, orElse: MenuBarSection.Name.allCases.flatMap { listed[$0] ?? [] } + (cover?.folders[members] ?? []))
    }

    nonisolated static func items(of members: [String], in items: [MenuBarItem], orElse known: [MenuBarItem]) -> [MenuBarItem] {
        let found = Dictionary((items + known).map { ($0.canonicalIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        return members.compactMap { found[$0] }
    }

    /// A picture of such a member needs no cover.
    func isShownAnyway(_ item: MenuBarItem) -> Bool {
        guard controller.authoredSection(for: item.uniqueIdentifier) == .visible else { return false }
        return !controller.isEffectivelyConcealed(item) || manager.overflowRevealRoom.added.contains(item.canonicalIdentifier)
    }

    /// On the real bar such a press only closes the folder.
    func closesFolder(at seat: CoveredBarLayout.Seat, on cover: BarCover, with event: NSEvent) -> Bool {
        guard let id = self.cover?.folder(at: seat, on: cover),
              let group = appState.itemGroupManager.groupSet.groups.first(where: { $0.id == id })
        else { return false }
        return Self.isFolderOpen(group.memberIdentifiers, in: contents, orClosed: closedFolder, at: closedAt, byPressAt: event.timestamp)
    }

    /// Also true when a press closed it just before that press gets here.
    nonisolated static func isFolderOpen(
        _ members: [String],
        in contents: Contents?,
        orClosed closed: [String]?,
        at closedAt: TimeInterval,
        byPressAt pressedAt: TimeInterval
    ) -> Bool {
        if let contents { return contents == Contents(folder: members) }
        return closed == members && closedAt >= pressedAt
    }
}

extension CoveredBarTargets {
    /// Each once: in Hidden the section can list a member too.
    static func items(ofFolder folder: [MenuBarItem], thenOf section: [MenuBarItem]) -> [MenuBarItem] {
        var seen = Set<String>()
        return (folder + section).filter { seen.insert($0.canonicalIdentifier).inserted }
    }
}
