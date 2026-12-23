//
//  OverrideIndicatorQuiet.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import MenuBarModel
import SQLite3

/// The Live Activity switch macOS keeps for every app that holds System & App Protection Override.
///
/// From macOS 27.3, while an app with the override uses Accessibility, the menu bar shows the
/// override indicator as a Live Activity, and MenuBarAgent creates that again, allowed, every time
/// an app uses it, so Native hiding cannot hide it. System Settings offers one switch per app,
/// each behind an admin password. macOS keeps those switches as one list of bundle identifiers
/// whose Live Activity is off, and the agent that draws the indicator re-reads it on a Darwin
/// notification, the same one System Settings posts. With every app on the list, the indicator is
/// a small icon that Native hiding hides like any other. Only this indicator's Live Activity is
/// governed by the list; deliveries, timers and calls are not touched.
///
/// These are the pure rules; OverrideIndicatorQuieter keeps the list up to date.
nonisolated enum OverrideIndicatorQuiet {
    static let domain = "com.apple.universalaccess"
    static let key = "APIUsageLiveActivityHiddenClients"
    static let changedNotification = "com.apple.accessibility.api-usage.live-activity-hidden-clients.changed"

    /// `current` with every candidate not yet on it appended, and the ones appended. An app that
    /// does not hold the override is a harmless entry: the list is read only for apps that do.
    static func switchedOff(current: [String], candidates: Set<String>) -> (list: [String], added: [String]) {
        let added = candidates.subtracting(current).sorted()
        return (current + added, added)
    }

    /// `current` with the entries Thaw added taken out again, leaving what the user chose.
    static func restored(current: [String], added: Set<String>) -> [String] {
        current.filter { !added.contains($0) }
    }

    /// The list as macOS keeps it.
    static func readList() -> [String] {
        CFPreferencesCopyValue(key as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
    }

    /// The key the person's go-ahead is kept under, in the domain of the switches themselves.
    /// cfprefsd takes a write there only from a process the user gave the file or Full Disk Access,
    /// so a value under it says the switch in Thaw's settings was turned on. Thaw's own defaults cannot say that:
    /// anything running as the user can write them.
    static let consentKey = "\(Bundle.main.bundleIdentifier ?? "com.stonerl.Thaw").HidesOverrideIndicator"

    /// Whether the go-ahead is on record.
    static func hasConsent() -> Bool {
        CFPreferencesCopyValue(consentKey as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Bool == true
    }

    /// Puts the go-ahead on record, or takes it off. Off the main actor: the write waits on cfprefsd.
    @concurrent
    static func writeConsent(_ given: Bool) async -> Bool {
        write(given ? true : nil, forKey: consentKey)
    }

    /// The file macOS keeps the switches in.
    static let fileURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Preferences/\(domain).plist")

    /// Files only Full Disk Access opens; any one of them being readable is the grant. Which exist
    /// depends on the Mac, so several are tried, the grants database among them since it is on every Mac.
    static var fullDiskAccessProbes: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            "Library/Safari/Bookmarks.plist",
            "Library/Messages/chat.db",
            "Library/Mail",
            "Library/Application Support/com.apple.TCC/TCC.db",
        ].map { home.appending(path: $0).path } + [grantsDatabaseURL.path]
    }

    /// Whether Thaw has Full Disk Access. cfprefsd takes this domain only from a process that has
    /// it (System Settings, or Terminal with the grant) or was given the file in an open panel;
    /// otherwise the write is refused as if the app were sandboxed.
    static func hasFullDiskAccess() -> Bool {
        fullDiskAccessProbes.contains { path in
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else { return false }
            if isDirectory.boolValue {
                return (try? FileManager.default.contentsOfDirectory(atPath: path)) != nil
            }
            guard let handle = FileHandle(forReadingAtPath: path) else { return false }
            try? handle.close()
            return true
        }
    }

    /// Whether Thaw may change the switches: the file picked in an open panel, or Full Disk Access.
    @MainActor
    static func canWriteSwitches(
        file: PickedFileAccess = .overrideIndicatorSwitches,
        hasFullDiskAccess: () -> Bool = hasFullDiskAccess
    ) -> Bool {
        file.hasReadWriteAccess || hasFullDiskAccess()
    }

    /// Opens the Full Disk Access list in System Settings.
    static let fullDiskAccessSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")

    /// Writes the list and tells the agent that draws the indicator, as System Settings does.
    /// Off the main actor: the write waits on cfprefsd.
    @concurrent
    static func writeList(_ list: [String]) async -> Bool {
        guard write(list, forKey: key) else { return false }
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(changedNotification as CFString), nil, nil, true
        )
        return true
    }

    /// Sets one key of the domain, or removes it when `value` is nil. The write goes through
    /// cfprefsd, which takes it with the picked file or Full Disk Access; should it refuse, the
    /// file is rewritten with this one key changed, which cfprefsd picks up as it does any outside edit.
    private static func write<Value: Equatable>(_ value: Value?, forKey key: String) -> Bool {
        CFPreferencesSetValue(key as CFString, value.map { $0 as AnyObject }, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let stored = { CFPreferencesCopyValue(key as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Value }
        if CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost), stored() == value {
            return true
        }
        // Replacing the file would drop a grant made for that one file, so only Full Disk Access rewrites it.
        return hasFullDiskAccess() && writeFile(value, forKey: key)
    }

    private static func writeFile<Value: Equatable>(_ value: Value?, forKey key: String) -> Bool {
        var plist: [String: Any] = [:]
        // Asked of the entry itself, so a link to a missing file counts and is refused below.
        if (try? FileManager.default.attributesOfItem(atPath: fileURL.path)) != nil {
            // A file that cannot be read is left alone: rewriting it would drop every other setting in it.
            guard let read = readFile() else { return false }
            plist = read
        }
        plist[key] = value
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0),
              (try? data.write(to: fileURL, options: .atomic)) != nil
        else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        CFPreferencesAppSynchronize(domain as CFString)
        // Checked against the file: the process cache still holds the value cfprefsd refused.
        return readFile()?[key] as? Value == value
    }

    /// The settings in the file, or nil when its path goes through a link: with Full Disk Access,
    /// following one would copy some other protected file to where any process can read it.
    static func readFile(at url: URL = fileURL) -> [String: Any]? {
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard let data = try? file.readToEnd() else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    /// Whether a menu bar item is the override indicator's, by the owner macOS files it under.
    static func isIndicatorItem(namespace: String, bundleIdentifier: String?) -> Bool {
        namespace == indicatorBundleID || bundleIdentifier == indicatorBundleID
    }

    /// The agent that draws the System & App Protection Override indicator.
    static let indicatorBundleID = "com.apple.accessibility.AXVisualSupportAgent"

    /// Everything that could use the override: the apps running now, Thaw itself, and every client
    /// macOS has granted the override to, which includes tools without a bundle (a script run from a
    /// terminal, an SSH session) that no app list ever shows. The grants are read from the TCC
    /// database, which Full Disk Access opens; without it, the picked file included, the read is
    /// refused and the apps are all there is.
    @MainActor
    static func candidates() async -> Set<String> {
        var ids = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if let own = Bundle.main.bundleIdentifier {
            ids.insert(own)
        }
        await ids.formUnion(grantedClients())
        return ids
    }

    /// The database macOS keeps the override grants in. Readable with Full Disk Access.
    static let grantsDatabaseURL = URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC/TCC.db")

    /// The clients granted Accessibility, by bundle identifier or by path, as the indicator counts
    /// them. The database is opened read-only and never written, off the main actor.
    @concurrent
    static func grantedClients() async -> Set<String> {
        var db: OpaquePointer?
        // A failed open still hands back a handle to close.
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(grantsDatabaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else { return [] }
        let sql = """
        SELECT DISTINCT client FROM access
        WHERE service IN ('kTCCServiceAccessibility', 'kTCCServiceListenEvent', 'kTCCServicePostEvent') AND auth_value = 2
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return [] }
        defer { sqlite3_finalize(statement) }
        var clients = Set<String>()
        while sqlite3_step(statement) == SQLITE_ROW {
            if let text = sqlite3_column_text(statement, 0) {
                clients.insert(String(cString: text))
            }
        }
        return clients
    }
}
