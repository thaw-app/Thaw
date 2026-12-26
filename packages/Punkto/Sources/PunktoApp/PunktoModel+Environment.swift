//
//  PunktoModel+Environment.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension PunktoModel {
    struct Environment {
        var hidingIsAvailable: () -> Bool
        var thawIsRunning: () -> Bool
        /// Returns false when the hide didn't reach the bar, as when Native's app list can't be written.
        var hide: (Set<String>) -> Bool
        /// Whether the menu bar process's last hide failed. The panel process reads it, as it hides nothing itself.
        var hidingFailed: () -> Bool = { false }
        /// The Full hider fell back to bundle IDs, possibly without a request from the model.
        var needsAccessibilityReapply: () -> Bool = { false }
        /// Reads the current bar once, preserving any late-item checks already in progress.
        var scanForNewItems: () -> Void = {}
        /// Whether the menu bar's order file can be read, without which a reorder can't reach the bar.
        var canReorder: () -> Bool = { true }
        /// Waits for the last hide to reach the bar.
        var finishHiding: () async -> Void = {}
        /// Copies the menu bar's order before apps are hidden.
        var rememberOrder: () -> Void
        /// Puts the copied order back for the apps shown again, or for every app when nil.
        var restoreOrder: (Set<String>?) -> Void
        var apps: () async -> [HideableApp]
        /// Whether the list is narrowed to apps with a menu bar item, which needs the menu bar's order file.
        var listIsNarrowed: () -> Bool
        /// Asks for the menu bar's order file.
        var narrowList: () -> Void
        var loadHidden: () -> Set<String>
        var saveHidden: (Set<String>) -> Void
        var hidingMethod: () -> PunktoHidingMethod
        var setHidingMethod: (PunktoHidingMethod) -> Void
        /// Whether a click opens the Punkto Bar instead of showing the hidden apps.
        var showsBar: () -> Bool = { false }
        var setShowsBar: (Bool) -> Void = { _ in }
        var iconStyle: () -> PunktoIconStyle
        var setIconStyle: (PunktoIconStyle) -> Void
        /// The hidden apps left to right, as last saved.
        var loadHiddenOrder: () -> [String] = { [] }
        /// Saves the order the panel shows, and the rows that moved, and has the bar follow it.
        var saveOrder: (_ visible: [String], _ hidden: [String], _ moved: [String]) -> Void = { _, _, _ in }
        var hasAccessibility: () -> Bool
        /// Added with Choose Apps on macOS 27.3, so only some apps can be read.
        var accessibilityIsLimited: () -> Bool = { false }
        var requestAccessibility: () -> Void = {}
        /// Whether the system prompt was shown already, so the next request is System Settings.
        var accessibilityWasAsked: () -> Bool
        var hasCustomIcon: () -> Bool
        /// Asks for a picture and saves it. Returns whether one was saved.
        var chooseIcon: () -> Bool
        /// Asks for Control Center's app list, which Native hiding switches apps off in.
        var requestAppListAccess: () -> Void
        /// Whether this copy runs from outside /Applications, where macOS can leave its icon off the bar.
        var runsOutsideApplications: () -> Bool = { false }
        /// Whether the Protection Override indicator is kept a plain icon, which Native can hide.
        var hidesOverrideIndicator: () -> Bool = { false }
        /// Saves that choice, asking for the file it needs first. Returns false when it couldn't.
        var setHidesOverrideIndicator: (Bool) async -> Bool = { _ in false }
        /// Whether turning that on is what moved the indicator to Hidden, so turning it off moves it back.
        var movedOverrideIndicator: () -> Bool = { false }
        var setMovedOverrideIndicator: (Bool) -> Void = { _ in }
        var launchesAtLogin: () -> Bool
        var setLaunchesAtLogin: (Bool) -> Void
        /// Whether Sparkle checks for updates on its own.
        var checksForUpdates: () -> Bool = { false }
        var setChecksForUpdates: (Bool) -> Void = { _ in }
        /// Seconds before shown apps hide again; 0 for never.
        var loadRehideSeconds: () -> Int
        var saveRehideSeconds: (Int) -> Void
        /// Whether the pointer is on the menu bar or one of its menus is open.
        var menuBarIsInUse: () async -> Bool = { false }
        /// Runs the work after the delay.
        var after: (Duration, @escaping () async -> Void) -> Void
    }
}
