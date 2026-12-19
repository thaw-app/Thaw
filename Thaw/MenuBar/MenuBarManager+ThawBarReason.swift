//
//  MenuBarManager+ThawBarReason.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension MenuBarManager {
    /// Native or Thaw overflow forces Thaw Bar without changing the display preference.
    /// Ejected items cannot fit an inline reveal; see MenuBarSection.forcesThawBarForNotchOverflow.
    func shouldUseThawBar(for displayID: CGDirectDisplayID, section: MenuBarSection.Name = .hidden) -> Bool {
        thawBarReason(for: displayID, section: section) != nil
    }

    /// Why a reveal of section on displayID uses the Thaw Bar, or nil to reveal inline.
    /// Only the reveal itself passes itemsOverflowInline, which measures the bar.
    func thawBarReason(
        for displayID: CGDirectDisplayID,
        section: MenuBarSection.Name = .hidden,
        itemsOverflowInline: () -> Bool = { false }
    ) -> ThawBarReason? {
        let useThawBarOnOverflow = appState?.settings.thawBar.useThawBarOnNotchOverflow ?? true
        // A notched display can use native overflow in place; the section checks whether it has room.
        let hasNotch = NSScreen.screens.first { $0.displayID == displayID }?.hasNotch == true
        return ThawBarReason.resolve(
            settingIsOn: appState?.settings.displaySettings.useThawBar(for: displayID, section: section) == true,
            isSystemOverflowActive: sectionController.isNativeOverflowActive(on: displayID) && !hasNotch,
            notchPushedItemsOut: MenuBarSection.forcesThawBarForNotchOverflow(
                overflowEnabled: configuration.enableMenuBarItemOverflow,
                useThawBarOnOverflow: useThawBarOnOverflow,
                hasEjectedItems: !sectionController.overflowHiddenIdentifiers.isEmpty
            ),
            itemsOverflowInline: {
                MenuBarSection.opensThawBarWhenItemsDoNotFit(
                    useThawBarOnOverflow: useThawBarOnOverflow,
                    overflowsInline: itemsOverflowInline
                )
            }
        )
    }
}
