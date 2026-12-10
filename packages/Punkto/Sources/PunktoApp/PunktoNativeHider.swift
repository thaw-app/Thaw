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
        title: String(localized: "Grant Access to Control Center's App List", bundle: .module),
        message: String(localized: "Select “group.com.apple.controlcenter.plist” to let Punkto hide apps the way System Settings does. Punkto gets access to this one file only.", bundle: .module),
        prompt: String(localized: "Grant Access", bundle: .module)
    )

    private lazy var store = NativeAppVisibilityStore()
    private var hiding: Set<String> = []
    /// Apps switched back on while one of their items is being opened from the Punkto Bar. A hide
    /// that comes in meanwhile leaves them on, so it can't close the menu under the user.
    private var opening: Set<String> = []

    var isAvailable: Bool {
        Self.appListAccess.hasAccess
    }

    /// Told after every write whether it reached the app list, the one that ends an open too.
    var didWrite: (_ succeeded: Bool) -> Void = { _ in }

    /// Switches exactly these apps off. An empty set switches every app Punkto turned off back on.
    /// Returns false when the app list couldn't be written, so the caller can try again.
    @discardableResult
    func apply(hiding bundleIDs: Set<String>) -> Bool {
        hiding = bundleIDs
        return writeReporting()
    }

    /// Switches one hidden app back on for an open. Throws when the app list can't be written, as
    /// when it was changed in System Settings or another app owns Native hiding.
    func showForOpening(_ bundleID: String) throws {
        opening.insert(bundleID)
        try write()
    }

    /// Switches the app off again, if it is still hidden. Called after every showForOpening, even one that threw.
    func endOpening(_ bundleID: String) {
        opening.remove(bundleID)
        writeReporting()
    }

    private func write() throws {
        try store.reconcile(hiddenBundleIDs: hiding.subtracting(opening))
    }

    @discardableResult
    private func writeReporting() -> Bool {
        let succeeded: Bool
        do {
            try write()
            succeeded = true
        } catch let shortfall as NativeAppHidingShortfall {
            // Only some apps were left as they are, which the panel's Native note already covers.
            PunktoModel.log.notice("native hiding: \(shortfall.localizedDescription, privacy: .public)")
            succeeded = true
        } catch {
            PunktoModel.log.error("native hiding: \(error.localizedDescription, privacy: .public)")
            succeeded = false
        }
        didWrite(succeeded)
        return succeeded
    }
}
