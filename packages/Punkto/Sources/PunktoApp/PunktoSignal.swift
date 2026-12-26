//
//  PunktoSignal.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What the panel process tells the menu bar process. Names carry the bundle ID so Punkto Debug never
/// hears Punkto; any process can post one, so none carries data and the receiver reads saved settings.
nonisolated enum PunktoSignal: String {
    /// A setting or a grant changed, so the menu bar process updates its settings and access.
    case choicesChanged
    /// The user changed which apps to hide. The panel saved them first.
    case hiddenChanged
    /// The panel opened a file picker. The menu bar process keeps the panel's process alive until
    /// pickedFile, even when the picker ends its session.
    case pickingFile
    /// The panel's file picker closed, whether a file was picked or not.
    case pickedFile
    /// The panel was pinned open. The menu bar process keeps it open through the end of the menu bar item's session
    /// until unpinned.
    case pinned
    /// The panel was unpinned, and closes.
    case unpinned
    /// The panel asks the menu bar process, which stays running, to ask for Accessibility.
    case requestAccessibility
    /// Accessibility was granted. A pinned panel is still open and reads its grants again.
    case accessibilityGranted
    /// The user reordered the apps in the panel, which saved both lists first: the bar should follow.
    case orderChanged
    /// The panel's Check for Updates. Only the menu bar process runs the updater.
    case checkForUpdates
    /// What the Punkto Bar lists changed. An app showing the list asks for it again with get-items.
    case itemsChanged

    var name: Notification.Name {
        Notification.Name("\(Bundle.main.bundleIdentifier ?? "org.thaw.punkto").\(rawValue)")
    }

    func post() {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
    }
}
