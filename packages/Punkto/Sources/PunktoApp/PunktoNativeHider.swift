//
//  PunktoNativeHider.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import PlatformRuntimeKit

/// Native hiding: switches apps off in Control Center's app list, as System Settings > Menu Bar
/// does. The kit keeps a journal, so the switches can always be put back.
final class PunktoNativeHider {
    /// The one file Native hiding writes. Group containers refuse every read until the user picks
    /// the file in an open panel.
    static let appListAccess = PickedFileAccess(
        fileURL: URL(fileURLWithPath: CFPreferencesTrackedApplications.defaultDomain + ".plist"),
        bookmarkKey: "AppListBookmark",
        title: String(localized: "Grant Access to Control Center's App List"),
        message: String(localized: "Select “group.com.apple.controlcenter.plist” to let Punkto hide apps the way System Settings does. Punkto is granted access to this one file only."),
        prompt: String(localized: "Grant Access")
    )

    private lazy var store = NativeAppVisibilityStore()

    var isAvailable: Bool {
        Self.appListAccess.hasAccess
    }

    /// Switches exactly these apps off. An empty set switches every app Punkto turned off back on.
    func apply(hiding bundleIDs: Set<String>) {
        do {
            try store.reconcile(hiddenBundleIDs: bundleIDs)
        } catch {
            PunktoModel.log.error("native hiding: \(error.localizedDescription, privacy: .public)")
        }
    }
}
