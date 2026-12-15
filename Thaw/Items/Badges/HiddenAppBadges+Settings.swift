//
//  HiddenAppBadges+Settings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation

extension HiddenAppBadges {
    /// Follows general's setting from now on, for the apps hidden in itemManager.
    func performSetup(general: GeneralSettings, itemManager: MenuBarItemManager) {
        hiddenBundleIDs = { [weak itemManager] in itemManager.map(Self.hiddenBundleIDs(in:)) ?? [] }
        setEnabled(general.showHiddenAppBadges)
        settingTask = Task { @MainActor [weak self, general] in
            for await isOn in Observations({ general.showHiddenAppBadges }) {
                guard let self else { return }
                setEnabled(isOn)
            }
        }
    }
}
