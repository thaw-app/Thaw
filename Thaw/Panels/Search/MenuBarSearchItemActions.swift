//
//  MenuBarSearchItemActions.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

// MARK: - MenuBarSearchItemActions

/// The organising verbs the search panel offers on its highlighted row.
///
/// These are the layout editor's verbs, not a second set: the moves are in
/// LayoutItemMoves, so a move search refuses is a move the editor refuses
/// with the same message.
@MainActor
enum MenuBarSearchItemActions {
    /// Builds the actions menu for item, or nil when the app state cannot
    /// answer for it.
    ///
    /// openSettings is handed in rather than performed here because the
    /// panel has to come down before the settings window comes up, and only
    /// the panel knows that. So is onRename, for a caller that can rename the item in place.
    static func menu(
        for item: MenuBarItem,
        appState: AppState,
        onRename: (@MainActor () -> Void)? = nil,
        openSettings: @escaping @MainActor () -> Void
    ) -> NSMenu {
        let menu = NSMenu()

        let section = appState.menuBarManager.sectionController.section(for: item)
        if let built = LayoutBarItemMenu.menu(
            subject: .item(item),
            orderedItems: displayOrderedItems(in: section, appState: appState),
            appState: appState,
            onRename: onRename
        ) {
            // An NSMenuItem belongs to one menu at a time, so the editor's
            // entries are moved across, front first to keep their order.
            while let entry = built.items.first {
                built.removeItem(entry)
                menu.addItem(entry)
            }
        }

        menu.addItem(.separator())
        if offersCapture(for: item, appState: appState) {
            menu.addItem(ClosureMenuItem(title: String(localized: HiddenItemCaptureButton.title(retakingAll: false))) {
                captureHiddenItems(appState: appState)
            })
        }
        let settingsEntry = ClosureMenuItem(title: String(localized: "Open Layout Settings…")) {
            openSettings()
        }
        settingsEntry.keyEquivalent = "l"
        settingsEntry.keyEquivalentModifierMask = .command
        menu.addItem(settingsEntry)

        return menu
    }

    /// Whether the item draws its app icon for want of a picture that Capture Hidden Items could take now.
    static func offersCapture(for item: MenuBarItem, appState: AppState) -> Bool {
        !appState.settings.layout.alwaysUseAppIconForMenuBarItems
            && appState.imageCache.hiddenItemsCapturableNow.contains(item.tag.tagIdentifier)
    }

    /// The capture the button in Layout runs. The menu can be the only Thaw surface open, so the pass
    /// holds its own allowance to capture.
    private static func captureHiddenItems(appState: AppState) {
        Task {
            appState.navigationState.beginBackgroundCapture()
            defer { appState.navigationState.endBackgroundCapture() }
            _ = await appState.imageCache.captureHiddenItems()
        }
    }

    /// Opens the pane the item's placement is edited in.
    static func openSettings(appState: AppState) {
        SettingsSearchNavigation.selectSidebarPane(.menuBarLayout, navigationState: appState.navigationState)
        appState.activate(withPolicy: appState.userWindowActivationPolicy)
        appState.openWindow(.settings)
    }

    private static func displayOrderedItems(
        in section: MenuBarSection.Name,
        appState: AppState
    ) -> [MenuBarItem] {
        let managed = appState.itemInventory.managedItems(for: section)
        return appState.menuBarManager.sectionController.displayOrdered(managed, in: section)
    }
}
