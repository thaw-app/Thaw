//
//  TimeMachineHistory.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// When the latest Time Machine backup finished, from Time Machine's own
/// settings, where each destination lists its completed backups under
/// SnapshotDates. Opening the settings file takes Full Disk Access, but the
/// preferences daemon serves the domain to any app outside the sandbox, as
/// this helper is, so reading it asks the person for nothing.
struct TimeMachineHistory: Equatable {
    /// The newest completed backup on any destination, or nil before the first one.
    var latestBackup: Date?

    /// The settings as they are now, or nil when no destination is set up or
    /// the settings can't be read.
    static func read() -> TimeMachineHistory? {
        let domain = "com.apple.TimeMachine" as CFString
        // Reads what Time Machine wrote since the last look instead of this process's cached copy.
        CFPreferencesSynchronize(domain, kCFPreferencesAnyUser, kCFPreferencesAnyHost)
        return parse(destinations: CFPreferencesCopyValue("Destinations" as CFString, domain, kCFPreferencesAnyUser, kCFPreferencesAnyHost))
    }

    static func parse(destinations: Any?) -> TimeMachineHistory? {
        guard let destinations = destinations as? [[String: Any]], !destinations.isEmpty else { return nil }
        let dates = destinations.flatMap { $0["SnapshotDates"] as? [Date] ?? [] }
        return TimeMachineHistory(latestBackup: dates.max())
    }

    /// The menu's first line, with the date in the system's relative style,
    /// such as "Latest backup: today at 9:41 AM".
    func menuTitle(locale: Locale = .autoupdatingCurrent) -> String {
        guard let latestBackup else {
            return String(localized: "No backup yet")
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        formatter.formattingContext = .middleOfSentence
        return String(localized: "Latest backup: \(formatter.string(from: latestBackup))")
    }
}
