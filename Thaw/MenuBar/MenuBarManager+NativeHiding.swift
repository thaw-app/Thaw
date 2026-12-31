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
        let strays = appState.itemInventory.managedItems.filter {
            OverrideIndicatorQuiet.isIndicatorItem(namespace: $0.tag.namespace.description, bundleIdentifier: $0.sourceApplication?.bundleIdentifier)
                && sectionController.section(for: $0) != .alwaysHidden
        }
        guard force || !strays.isEmpty else { return }
        for item in strays {
            OverrideIndicatorQuieter.standard.sectionsBefore.note(sectionController.section(for: item), of: item.uniqueIdentifier)
            sectionController.setSection(.alwaysHidden, item: item)
        }
        sectionController.refresh(forceRestrictionPulse: false, forceReapply: true)
    }

    /// Puts the override indicator's icon back in the section it was in before the setting moved
    /// it to Always Hidden. Called when the setting is turned off. An icon that is no longer in
    /// Always Hidden was moved by hand since, and stays where it was put.
    func putOverrideIndicatorBack() {
        let moved = OverrideIndicatorQuieter.standard.sectionsBefore.take()
            .filter { sectionController.section(for: $0.key) == .alwaysHidden }
        guard !moved.isEmpty else { return }
        for (identifier, section) in moved {
            sectionController.setSection(section, identifier: identifier)
        }
        sectionController.refresh(forceRestrictionPulse: false, forceReapply: true)
    }

    /// What the app last sent about native hiding, in the settings process. Nil in the app.
    var mirroredNativeHiding: LayoutState.NativeHiding? {
        (sectionController as? MirroredSectionController)?.conditions.nativeHiding
    }

    /// Apps native hiding leaves alone because their switch changed in System Settings after it hid them.
    var nativeLeftAloneBundleIDs: Set<String> {
        runtimeSectionController?.nativeLeftAloneBundleIDs ?? mirroredNativeHiding.map { Set($0.leftAloneApps) } ?? []
    }
}
