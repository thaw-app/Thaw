//
//  AppState+WhatsNew.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

extension AppState {
    /// Read from Defaults, not the Privacy model: What's New asks during launch,
    /// before the model loads its stored values.
    static var storedShowReleaseNotesAfterUpdate: Bool {
        Defaults.bool(forKey: .showReleaseNotesAfterUpdate)
    }

    /// Read from Defaults for the same launch-order reason.
    static var storedFetchReleaseNotes: Bool {
        Defaults.bool(forKey: .fetchReleaseNotes)
    }

    /// First launches and upgrades without changelog content record the version silently, leaving onboarding to handle new users.
    /// Record synchronously before the async repository fetch to avoid repeated prompts after failures.
    func presentWhatsNewForUpgradeIfNeeded() {
        let opensAfterUpdate = Self.storedShowReleaseNotesAfterUpdate
        guard WhatsNewUpgradeGate.recordVersion(Constants.versionString, opensAfterUpdate: opensAfterUpdate) else { return }

        Task {
            let allowFetch = Self.storedFetchReleaseNotes
            guard await ChangelogDocument.load(allowFetch: allowFetch, info: .thaw).document?.newestRelease != nil else { return }
            activate(withPolicy: userWindowActivationPolicy)
            openWindow(.whatsNew)
        }
    }
}
