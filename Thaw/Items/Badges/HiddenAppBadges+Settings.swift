//
//  HiddenAppBadges+Settings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation

extension HiddenAppBadges {
    /// Follows general's setting for the apps hidden in itemManager. The apps customItems open count whatever
    /// the setting, since each item has its own switch, and customItems draws their badges from here on.
    func performSetup(general: GeneralSettings, itemManager: MenuBarItemManager, customItems: CustomMenuBarItems? = nil) {
        hiddenBundleIDs = { [weak itemManager, weak customItems, general] in
            guard general.showHiddenAppBadges, let itemManager else { return [] }
            let hidden = Self.hiddenBundleIDs(in: itemManager)
            guard let customItems else { return hidden }
            return Set(hidden.compactMap(customItems.badgeOwner(ofBundleID:)))
        }
        otherBundleIDs = { [weak customItems] in customItems?.badgeApps ?? [] }
        bundleIDForItem = { [weak customItems] tag in
            tag.namespace.bundleIdentifier.flatMap { customItems?.badgeOwner(ofBundleID: $0) ?? $0 }
        }
        setEnabled(true)
        customItems?.showBadges(from: self)
        settingTask = Task { @MainActor [weak self, general] in
            for await _ in Observations({ general.showHiddenAppBadges }) {
                guard let self else { return }
                updatePolling()
            }
        }
    }
}
