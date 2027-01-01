//
//  ItemsPanel+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension AppState {
    /// Starts the user's own items, and the panel their icon and the shortcut open.
    func startCustomItems() {
        let panel = ItemsPanel.live(appState: self)
        customItems.togglePanel = { [weak self] slot in
            guard let self else { return }
            panel.toggle(from: slot, appState: self)
        }
        customItems.start(
            controller: menuBarManager.runtimeSectionController,
            markKnown: menuBarManager.systemExtraTakeover.launcher.markKnown
        )
    }
}

extension ItemsPanel {
    static func live(appState: AppState) -> ItemsPanel {
        let items = appState.customItems
        return ItemsPanel(source: ItemsPanelSource(
            menuBarItems: { [weak items] in items?.items ?? [] },
            groups: { [weak items] in items?.panel.contents.groups ?? [] },
            icon: { [weak items] in items?.iconImage(for: $0) },
            badge: { [weak items] in items?.badge(for: $0) },
            battery: ItemsPanelBattery.read,
            run: { [weak items] in items?.run($0) },
            openSettings: { [weak appState] in
                guard let appState else { return }
                MenuBarSearchItemActions.openSettings(appState: appState)
            }
        ))
    }

    /// A click opens the panel where it landed, which on another display's bar isn't where the item was last seen.
    /// The shortcut opens it on the display with the pointer, under its icon when that is there.
    func toggle(from slot: CustomItemSlot?, appState: AppState) {
        guard let screen = NSScreen.screenWithMouseOrMain else { return }
        guard slot == nil else {
            toggle(under: NSEvent.mouseLocation.x, on: screen)
            return
        }
        let slots = Set(appState.customItems.items.filter(\.opensPanel).compactMap(\.slotIdentity))
        let ownIcon = appState.itemInventory.onScreenItemSnapshot.items.first { item in
            item.isOnScreen && CustomItemSlot(tag: item.tag).map(slots.contains) == true
        }
        let midX = ItemsPanelPlacement.midX(
            under: [
                (ownIcon?.bounds, CGDisplayBounds(screen.displayID)),
                (appState.menuBarManager.controlItem(withName: .visible)?.onScreenFrame, screen.frame),
            ],
            in: screen.frame
        )
        toggle(under: midX, on: screen)
    }
}
