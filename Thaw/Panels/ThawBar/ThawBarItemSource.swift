//
//  ThawBarItemSource.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Thaw's Thaw Bar source: the managed items of one section, or of one folder when it is open.
@MainActor
final class ThawBarItemSource: ThawBarSource {
    private let appState: AppState
    private let section: MenuBarSection.Name
    private let folderMembers: [String]?

    init(appState: AppState, section: MenuBarSection.Name, folderMembers: [String]? = nil) {
        self.appState = appState
        self.section = section
        self.folderMembers = folderMembers
    }

    func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
        ThawBarItems.items(
            in: section,
            folderMembers: folderMembers,
            itemManager: appState.itemManager,
            menuBarManager: appState.menuBarManager
        )
        .map(ThawBarEntry.init)
    }

    var hasFoundItems: Bool {
        !appState.itemManager.hasNoManagedItems
    }

    func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool {
        let outcome = await appState.itemManager.clickConcealedItem(item: entry.item, with: button, on: display)
        guard case .completed = outcome else {
            return false
        }
        // The item is in the menu bar now, so its picture can catch up with its icon.
        appState.imageCache.retakePictureAfterOpening(entry.item)
        return true
    }

    /// The same menu the Layout editor and search offer, plus a way into Layout.
    func menu(for entry: ThawBarEntry) -> NSMenu? {
        MenuBarSearchItemActions.menu(for: entry.item, appState: appState) { [appState] in
            appState.menuBarManager.thawBarPanelIfCreated?.close()
            MenuBarSearchItemActions.openSettings(appState: appState)
        }
    }
}
