//
//  ThawBarItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// The items a Thaw Bar shows, shared by the bar and its Settings preview so the two can't drift.
@MainActor
enum ThawBarItems {
    /// The items for the live app: what is switched off and what a stand-in replaces come from menuBarManager.
    static func items(
        in section: MenuBarSection.Name,
        folderMembers: [String]? = nil,
        itemManager: MenuBarItemManager,
        menuBarManager: MenuBarManager
    ) -> [MenuBarItem] {
        let controller = menuBarManager.sectionController
        let listed = controller.overflowOrdered(items(
            in: section,
            folderMembers: folderMembers,
            itemManager: itemManager,
            switchedOff: menuBarManager.nativeAppHidingExperiment.userSwitchedOffBundleIDs,
            replacedOriginals: menuBarManager.systemExtraTakeover.replacedOriginalIdentifiers
        ))
        guard folderMembers == nil, controller.revealedSection == nil, itemManager.host.isNativeHidingActive() else { return listed }
        let concealed = controller.effectivelyConcealedIdentifiers
        let shown = excludingDrawnApps(listed, hidesOthers: !concealed.isEmpty) { ItemConcealment.isConcealed($0.uniqueIdentifier, in: concealed) }
        let order = controller.sectionItemOrder
        let completed = completingOverflowedApps(
            shown,
            visible: order[.visible] ?? [],
            present: Set(itemManager.managedItems.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }).union(itemManager.retiredItemNames)
        ) { controller.authoredSection(for: $0.uniqueIdentifier) == .visible }
        let overflowed = controller.overflowHiddenIdentifiers
        let listable = HiddenWhenFull.excluding(completed, apps: HiddenWhenFull.apps()) {
            controller.authoredSection(for: $0.uniqueIdentifier) == .visible && ItemConcealment.isConcealed($0.uniqueIdentifier, in: overflowed)
        }
        return LayoutDisplayedItems.authoredOrdered(listable, own: order[section] ?? [], visible: order[.visible] ?? [])
    }

    /// Native hiding switches an app on whole, so an app with any item shown is on the menu bar already.
    /// With nothing concealed anywhere the hiding is not applied yet, and the list stays as it is.
    nonisolated static func excludingDrawnApps(_ items: [MenuBarItem], hidesOthers: Bool = false, isConcealed: (MenuBarItem) -> Bool) -> [MenuBarItem] {
        let concealed = items.map(isConcealed)
        guard hidesOthers || concealed.contains(true) else { return items }
        let drawn = Set(zip(items, concealed).filter { !$0.1 }.map(\.0.tag.namespace))
        return items.filter { !drawn.contains($0.tag.namespace) }
    }

    /// While overflow has an app switched off the inventory keeps only the items it last read.
    nonisolated static func completingOverflowedApps(
        _ items: [MenuBarItem],
        visible: [String],
        present: Set<String>,
        isOverflowed: (MenuBarItem) -> Bool
    ) -> [MenuBarItem] {
        let apps = Set(items.filter(isOverflowed).map(\.tag.namespace))
        guard !apps.isEmpty else { return items }
        var seen = present.union(items.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
        var result = items
        for identifier in visible {
            guard let standIn = LayoutAbsentItems.standIn(for: identifier), apps.contains(standIn.tag.namespace),
                  !standIn.tag.isTransientIndicator, !MenuBarItemTag.hasVolatileTitles(FoldedAbsentees.namespace(of: identifier)),
                  seen.insert(MenuBarItemTag.canonicalPersistentIdentifier(identifier)).inserted,
                  let last = result.lastIndex(where: { $0.tag.namespace == standIn.tag.namespace })
            else { continue }
            result.insert(standIn, at: last + 1)
        }
        return result
    }

    /// A folder's members when one is open, otherwise the section's items without the apps you switched off.
    /// Either way without Apple's items in replacedOriginals, which a stand-in is shown for.
    static func items(
        in section: MenuBarSection.Name,
        folderMembers: [String]? = nil,
        itemManager: MenuBarItemManager,
        switchedOff: Set<String>,
        replacedOriginals: Set<String>
    ) -> [MenuBarItem] {
        if let folderMembers {
            let members = folderMembers.compactMap { identifier in
                itemManager.managedItems.first {
                    $0.canonicalIdentifier == identifier
                }
            }
            return ReplacedOriginals.excluding(members, replaced: replacedOriginals)
        }
        let listed = UserSwitchedOffApps.excluding(itemManager.managedItems(for: section), switchedOff: switchedOff)
        return ReplacedOriginals.excluding(listed, replaced: replacedOriginals)
    }
}
