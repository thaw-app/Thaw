//
//  MenuBarManager+NativeHiding.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension MenuBarManager {
    /// Puts the override indicator in Always Hidden and has Native hiding apply that again. Called
    /// once its Live Activity is off and it is a plain icon. With `force`, a switch was just
    /// written: the kit may have given up on the indicator while it was a Live Activity, so the
    /// assignment is applied afresh even when its section already reads Always Hidden. Without it,
    /// nothing happens when the icon is already there.
    func hideOverrideIndicator(force: Bool) {
        guard let appState else { return }
        let strays = appState.itemManager.managedItems.filter {
            OverrideIndicatorQuiet.isIndicatorItem(namespace: $0.tag.namespace.description, bundleIdentifier: $0.sourceApplication?.bundleIdentifier)
                && sectionController.section(for: $0) != .alwaysHidden
        }
        guard force || !strays.isEmpty else { return }
        for item in strays {
            sectionController.setSection(.alwaysHidden, item: item)
        }
        sectionController.refresh(forceRestrictionPulse: false, forceReapply: true)
    }

    /// Apps native hiding leaves alone because their switch changed in System Settings after it hid them.
    var nativeLeftAloneBundleIDs: Set<String> {
        runtimeSectionController?.nativeLeftAloneBundleIDs ?? []
    }
}
