//
//  PunktoUpdates.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Sparkle

/// Sparkle updates from Info.plist's feed. Only the menu bar process, which stays running, runs the
/// updater; the panel writes Sparkle's setting itself and signals this process to check.
final class PunktoUpdates: NSObject {
    /// Sparkle's own defaults key for scheduled checks. Sparkle asks on the second launch while
    /// it is unset.
    nonisolated static let checksAutomaticallyKey = "SUEnableAutomaticChecks"

    /// Debug builds don't update, nor does devrun.sh's Release build under the debug bundle ID:
    /// either would be offered Punkto's releases.
    static var isAvailable: Bool {
        #if DEBUG
            false
        #else
            isReleaseBundle(Bundle.main.bundleIdentifier) && feed != nil
        #endif
    }

    nonisolated static func isReleaseBundle(_ bundleID: String?) -> Bool {
        bundleID.map { !$0.hasSuffix(".debug") } ?? false
    }

    private static var feed: String? {
        Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
    }

    nonisolated static func checksAutomatically(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: checksAutomaticallyKey)
    }

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false,
        updaterDelegate: self,
        userDriverDelegate: nil
    )

    func start() {
        guard Self.isAvailable else { return }
        // A feed set in the defaults would send checks elsewhere; the delegate ignores it too.
        controller.updater.clearFeedURLFromUserDefaults()
        controller.startUpdater()
    }

    /// The panel's Check for Updates. Punkto is never the active app on its own, so it is
    /// brought forward for Sparkle's window.
    func checkNow() {
        guard Self.isAvailable else { return }
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    /// The panel changed the setting in the defaults, which Sparkle reads when it schedules.
    func settingChanged() {
        guard Self.isAvailable else { return }
        controller.updater.resetUpdateCycleAfterShortDelay()
    }
}

extension PunktoUpdates: SPUUpdaterDelegate {
    /// Only the feed in Info.plist.
    func feedURLString(for _: SPUUpdater) -> String? {
        Self.feed
    }
}
