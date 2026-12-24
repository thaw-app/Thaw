//
//  ThawBarItemSource.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel

/// Thaw's Thaw Bar source: the managed items of one section, or of one folder when it is open.
@MainActor
@Observable
final class ThawBarItemSource: ThawBarSource {
    private let appState: AppState
    private let section: MenuBarSection.Name
    private let folderMembers: [String]?
    /// Off for thaw:// requests, which list and open a folder's items one by one.
    private let foldsKeptFolders: Bool
    /// Picks the Thaw icon's picture. Kept here because the control item publishes it through Combine, not Observation.
    private var visibleControlItemState: ControlItem.HidingState
    @ObservationIgnored private var visibleControlItemStateSubscription: AnyCancellable?

    init(appState: AppState, section: MenuBarSection.Name, folderMembers: [String]? = nil, foldsKeptFolders: Bool = false) {
        self.appState = appState
        self.section = section
        self.folderMembers = folderMembers
        self.foldsKeptFolders = foldsKeptFolders
        let visibleControlItem = appState.menuBarManager.section(withName: .visible)?.controlItem
        visibleControlItemState = visibleControlItem?.state ?? .hideSection
        visibleControlItemStateSubscription = visibleControlItem?.$state.dropFirst().sink { [weak self] state in
            self?.visibleControlItemState = state
        }
    }

    func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
        let items = ThawBarItems.items(
            in: section,
            folderMembers: folderMembers,
            itemManager: appState.itemManager,
            menuBarManager: appState.menuBarManager
        )
        let listed = foldsKeptFolders
            ? appState.groupFolders.listing(items, in: section, .init(appState: appState), hidesMembers: true)
            : items
        return listed.map(ThawBarEntry.init)
    }

    var hasFoundItems: Bool {
        !appState.itemManager.hasNoManagedItems
    }

    /// The item's capture, or the icon that stands in for it, as Layout shows it.
    func picture(for entry: ThawBarEntry) -> MenuBarItemDisplayImage? {
        OverflowFallbackIcon.resolvedImage(
            for: entry.item,
            section: section,
            appState: appState,
            capturedImage: appState.imageCache.image(for: entry.item.tag),
            visibleControlItemState: visibleControlItemState
        )
    }

    var canShowPictures: Bool {
        !appState.imageCache.hasNoRenderableItems(in: section) || OverflowFallbackIcon.supportsMissingCaptureFallback(for: section)
    }

    func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool {
        if let folder = GroupFolders.folderID(for: entry.item.tag) {
            return openFolder(folder, on: display)
        }
        let outcome = await appState.itemManager.clickConcealedItem(item: entry.item, with: button, on: display)
        guard case .completed = outcome else {
            return false
        }
        // The item is in the menu bar now, so its picture can catch up with its icon.
        appState.imageCache.retakePictureAfterOpening(entry.item)
        return true
    }

    /// A folder opens under the bar, which stays open.
    func keepsBarOpen(for entry: ThawBarEntry) -> Bool {
        GroupFolders.folderID(for: entry.item.tag) != nil
    }

    func isOpen(_ entry: ThawBarEntry) -> Bool {
        GroupFolders.folderID(for: entry.item.tag).map { $0 == appState.groupFolders.openFolder } ?? false
    }

    /// Shows the folder's items under its icon on the open bar, or closes them when they are already out.
    private func openFolder(_ id: UUID, on display: CGDirectDisplayID) -> Bool {
        guard let group = appState.itemGroupManager.groupSet.groups.first(where: { $0.id == id }),
              let screen = NSScreen.screens.first(where: { $0.displayID == display }),
              let bar = appState.menuBarManager.thawBarPanelIfCreated, bar.isOpen
        else {
            return false
        }
        if let open = bar.openFolderBar, open.folderMemberIdentifiers == group.memberIdentifiers {
            open.close()
            return true
        }
        appState.menuBarManager.folderBarPanel.show(
            section: section,
            on: screen,
            presentation: .folder,
            folderMembers: group.memberIdentifiers,
            openedFrom: bar.clickedItemFrame
        )
        appState.groupFolders.openFolder = id
        return true
    }

    /// The same menu the Layout editor and search offer, plus a way into Layout.
    func menu(for entry: ThawBarEntry) -> NSMenu? {
        let openSettings: @MainActor () -> Void = { [appState] in
            appState.menuBarManager.thawBarPanelIfCreated?.close()
            MenuBarSearchItemActions.openSettings(appState: appState)
        }
        if let folder = GroupFolders.folderID(for: entry.item.tag) {
            return appState.groupFolders.entryMenu(for: folder, appState: appState, openSettings: openSettings)
        }
        return MenuBarSearchItemActions.menu(for: entry.item, appState: appState, openSettings: openSettings)
    }

    /// Cached, because the bar asks on every draw and an app's name otherwise mints an NSRunningApplication.
    func name(for entry: ThawBarEntry) -> String {
        // The cached name would outlive a rename of the folder.
        GroupFolders.label(for: entry.item.tag) ?? MenuBarItemDisplayName.displayName(for: entry.item)
    }

    func tooltip(for entry: ThawBarEntry) -> String {
        GroupFolders.label(for: entry.item.tag) ?? MenuBarItemTooltip.text(for: entry.item)
    }

    func badge(for entry: ThawBarEntry) -> String? {
        if let folder = GroupFolders.folderID(for: entry.item.tag) {
            return appState.groupFolders.badge(for: folder, from: appState.hiddenAppBadges, appState: appState)
        }
        return appState.hiddenAppBadges.label(for: entry.item)
    }

    /// Hidden and Always Hidden say they're empty and offer Layout; other sections wait for items.
    var emptyState: ThawBarEmptyState? {
        guard section == .hidden || section == .alwaysHidden else {
            return nil
        }
        return ThawBarEmptyState(
            message: section == .alwaysHidden
                ? "Nothing in Always Hidden yet."
                : "Nothing in Hidden yet.",
            action: ThawBarAction(title: "Open Layout") { [appState] in
                HotkeyAction.toggleLayoutEditor.perform(appState: appState)
            }
        )
    }

    /// Missing permission is a common reason loading fails, so the failure row offers its settings.
    var failureAction: ThawBarAction? {
        ThawBarAction(title: "Check Permissions") { [appState] in
            appState.navigationState.settingsNavigationIdentifier = .privacy
            appState.activate(withPolicy: appState.userWindowActivationPolicy)
            appState.openWindow(.settings)
        }
    }
}
