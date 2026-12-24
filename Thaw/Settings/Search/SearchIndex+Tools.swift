//
//  SearchIndex+Tools.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: Tools

    /// Rows in the Troubleshooting pane, in the pane's own order. Mostly one-shot
    /// maintenance actions with no persisted settings property; the diagnostic
    /// logging toggle is the exception and keeps its property link so the
    /// drift guard covers it.
    static let toolsEntries: [SearchEntry] = [
        // Above the tabs, so it names no section.
        SearchEntry(
            id: "tools.symptoms",
            title: "What's happening?",
            descriptionText: String(localized: "Choose what you see, such as a missing icon or items in the wrong order, and \(Constants.displayName) checks the likely causes."),
            pane: .tools,
            keywords: String(
                localized: "missing, icon, gone, wrong order, order, hidden items, won't show, thaw bar, opens, looks different, appearance, problem, symptom, check, troubleshoot, help",
                comment: "Words that find the What's happening? setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "advanced.enableDiagnosticLogging",
            title: "Enable diagnostic logging",
            descriptionText: String(localized: "Writes detailed debug logs to a file for troubleshooting. Log files are saved to ~/Library/Logs/Thaw/."),
            pane: .tools,
            section: "Diagnostics",
            keywords: String(
                localized: "diagnostic, logging, debug, logs, troubleshoot, tools",
                comment: "Words that find the Enable diagnostic logging setting in Settings search, separated by commas."
            ).searchTerms,
            property: .tools("enableDiagnosticLogging")
        ),
        SearchEntry(
            id: "tools.diagnosticLogMaxSizeMB",
            title: "Maximum file size",
            descriptionText: String(localized: "A new log file starts once the current one reaches this size."),
            pane: .tools,
            section: "Diagnostics",
            keywords: String(
                localized: "log, size, megabytes, rotate, rotation, diagnostics",
                comment: "Words that find the Maximum file size setting in Settings search, separated by commas."
            ).searchTerms,
            property: .tools("diagnosticLogMaxSizeMB"),
            needsDiagnosticLogging: true
        ),
        SearchEntry(
            id: "tools.diagnosticLogRetentionDays",
            title: "Delete logs after",
            descriptionText: String(localized: "Older log files are deleted after this many days."),
            pane: .tools,
            section: "Diagnostics",
            keywords: String(
                localized: "log, retention, days, keep, delete, diagnostics",
                comment: "Words that find the Delete logs after setting in Settings search, separated by commas."
            ).searchTerms,
            property: .tools("diagnosticLogRetentionDays"),
            needsDiagnosticLogging: true
        ),
        SearchEntry(
            id: "tools.diagnosticLogRotationInterval",
            title: "Start a new file",
            descriptionText: String(localized: "Start a new log file every hour or day, on top of the size limit."),
            pane: .tools,
            section: "Diagnostics",
            keywords: String(
                localized: "log, rotate, rotation, hourly, daily, diagnostics",
                comment: "Words that find the Start a new file setting in Settings search, separated by commas."
            ).searchTerms,
            property: .tools("diagnosticLogRotationInterval"),
            needsDiagnosticLogging: true
        ),
        SearchEntry(
            id: "tools.exportLogs",
            title: "Export logs",
            descriptionText: String(localized: "Zip the logs and any capture samples into one file to attach to a bug report."),
            pane: .tools,
            section: "Files for a bug report",
            keywords: String(
                localized: "export, logs, zip, bug report, attach, capture samples, diagnostics",
                comment: "Words that find the Export logs setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.saveItemList",
            title: "Save item list",
            descriptionText: String(localized: "Save a list of every menu bar item Thaw can see."),
            pane: .tools,
            section: "Files for a bug report",
            keywords: String(
                localized: "item list, dump, items, menu bar items, bug report, diagnostics",
                comment: "Words that find the Save item list setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.settingsBackup",
            title: "Export or import settings",
            descriptionText: String(localized: "Save your settings and profiles to a file, or replace them with ones you exported."),
            pane: .tools,
            section: "Reset",
            keywords: String(
                localized: "export, import, backup, restore, save, file, settings, profiles, another Mac, recover",
                comment: "Words that find the Export or import settings setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.resetAllSettings",
            title: "Reset all settings",
            descriptionText: String(localized: "Restore every \(Constants.displayName) setting to its default value."),
            pane: .tools,
            section: "Reset",
            keywords: String(
                localized: "reset, defaults, settings, tools",
                comment: "Words that find the Reset all settings setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.restoreMissingMenuBarItems",
            title: "Restore missing menu bar items",
            descriptionText: String(localized: "Restore app visibility without resetting saved positions or section assignments."),
            pane: .tools,
            section: "Repair",
            keywords: String(
                localized: "missing, icons, visibility, recovery, native, hidden, control center",
                comment: "Words that find the Restore missing menu bar items setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.restartMenuBar",
            title: "Restart the menu bar",
            descriptionText: String(localized: "Restarts the system's menu bar service when it gets stuck, for example on top of full-screen apps. Your layout is kept."),
            pane: .tools,
            section: "Repair",
            keywords: String(
                localized: "restart, menu bar, stuck, full screen, fullscreen, killall, MenuBarAgent, tools",
                comment: "Words that find the Restart the menu bar setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.resetMenuBarLayoutPositions",
            title: "Rebuild macOS's saved menu bar layout",
            descriptionText: String(localized: "Deletes every saved item position and restarts the system's menu bar service, so the layout rebuilds from scratch. Thaw saves a backup first. Use this when items won't return to the menu bar after you rearrange."),
            pane: .tools,
            section: "Repair",
            keywords: String(
                localized: "layout, positions, reset, backup, restore, rebuild, menu bar host, tools",
                comment: "Words that find the Rebuild macOS's saved menu bar layout setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.removeStaleMenuBarEntries",
            title: "Find removed apps in the menu bar list",
            descriptionText: String(localized: "Finds the apps macOS still lists in Control Center's menu bar app list after they were deleted, and removes the ones you check. Thaw saves a backup first, then restarts the menu bar."),
            pane: .tools,
            section: "Repair",
            keywords: String(
                localized: "stale, removed, deleted, uninstalled, apps, menu bar, Control Center, clean up, tools",
                comment: "Words that find the Find removed apps in the menu bar list tool in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "tools.resetPermissions",
            title: "Reset permissions",
            descriptionText: String(localized: "Clear Accessibility and Screen Recording decisions for \(Constants.displayName)."),
            pane: .tools,
            section: "Repair",
            keywords: String(
                localized: "permissions, accessibility, screen recording, tccutil, tools",
                comment: "Words that find the Reset permissions setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
    ]
}
