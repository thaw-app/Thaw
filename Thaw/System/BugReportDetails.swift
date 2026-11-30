//
//  BugReportDetails.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The setup a bug report needs and a screenshot does not show, for the About page's copy button.
/// The text is pasted into public issues, so it holds counts and switches and names no app or item.
nonisolated struct BugReportDetails: Equatable {
    struct Grant: Equatable {
        let name: String
        let isGranted: Bool
    }

    /// Whether Native is the hiding method chosen in Settings.
    var nativeChosen = false
    /// Whether Native is the one running. A start that fails at launch keeps Native chosen while the
    /// session runs Standard, so a report that gives only the choice can name the wrong method.
    var nativeRunning = false
    var arrangementIsManual = false
    /// Items per section, as Thaw last read the bar.
    var visibleCount = 0
    var hiddenCount = 0
    var alwaysHiddenCount = 0
    var displayCount = 1
    var notchedDisplayCount = 0
    var grants: [Grant] = []

    var hidingMethod: String {
        switch (nativeChosen, nativeRunning) {
        case (true, true): "Native"
        case (true, false): "Standard (Native is chosen but is not running)"
        case (false, true): "Native (Standard is chosen)"
        case (false, false): "Standard"
        }
    }

    /// The build's lines, then one line per fact.
    func text(build: String = Constants.buildDescription) -> String {
        let notches = notchedDisplayCount == 0 ? "none" : String(notchedDisplayCount)
        let permissions = grants.map { "\($0.name) \($0.isGranted ? "granted" : "not granted")" }.joined(separator: ", ")
        return """
        \(build)
        Hiding method: \(hidingMethod)
        Arrangement: \(arrangementIsManual ? "Manual" : "Automatic")
        Items: \(visibleCount) visible, \(hiddenCount) hidden, \(alwaysHiddenCount) always hidden
        Displays: \(displayCount), \(notches) with a notch
        Permissions: \(permissions)
        """
    }
}

extension BugReportDetails {
    /// The details as they stand in the running app.
    @MainActor
    init(appState: AppState) {
        let layout = appState.settings.layout
        let items = appState.itemManager.itemCache
        let permissions = appState.permissions
        let screens = NSScreen.screens
        self.init(
            nativeChosen: layout.enableNativeAppHiding,
            nativeRunning: appState.menuBarManager.nativeAppHidingExperiment.isActive,
            arrangementIsManual: layout.menuBarArrangementMode == .manual,
            visibleCount: items[.visible].count,
            hiddenCount: items[.hidden].count,
            alwaysHiddenCount: items[.alwaysHidden].count,
            displayCount: screens.count,
            notchedDisplayCount: screens.count(where: \.hasNotch),
            grants: [
                Grant(name: "Accessibility", isGranted: permissions.accessibility.hasPermission),
                Grant(name: "Screen Recording", isGranted: permissions.screenRecording.hasPermission),
                Grant(name: "Menu Bar Layout Access", isGranted: permissions.fullDiskAccess.hasPermission),
                Grant(name: "Control Center App List", isGranted: permissions.controlCenterAppList.hasPermission),
            ]
        )
    }
}
