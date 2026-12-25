//
//  StaleMenuBarEntries+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import Subprocess
import System

extension StaleMenuBarEntries {
    nonisolated struct Removal: Equatable, Sendable {
        /// May be fewer than were checked.
        var removed: [Entry]
        /// Nil when nothing was written, so nothing was restarted either.
        var backupName: String?
        /// Checked apps the list still names after the restart.
        var kept: [Entry] = []
        /// False when the list could not be read after the restart.
        var isVerified = true
    }

    /// Tests pass their own.
    @MainActor
    struct Store {
        var read: () throws -> [String: Any]
        /// Copies the preferences with the given list in them. Returns the copy's name.
        var backup: ([String: Any]) throws -> String
        /// Changes only the list. Throws unless the list then reads as written.
        var write: ([String: Any]) throws -> Void
        /// Restarts whatever caches the list.
        var restart: () async -> Void
    }

    /// An empty read would otherwise look like a list with nothing to remove.
    nonisolated struct ListUnreadable: LocalizedError {
        var errorDescription: String? {
            String(localized: "\(Constants.displayName) can't read Control Center's app list. Grant Control Center App List on the Privacy page, then try again.")
        }
    }

    /// The file or its list is not in the form this reads.
    nonisolated struct ListDamaged: LocalizedError {
        var errorDescription: String? {
            String(localized: "Control Center's app list is not in a form \(Constants.displayName) can read. Nothing was changed.")
        }
    }

    /// The write failed before anything was restarted. The backup is kept.
    nonisolated struct WriteFailed: LocalizedError {
        var backupName: String

        var errorDescription: String? {
            String(localized: "The menu bar app list could not be changed and was put back as it was. Backup saved as \(backupName).")
        }
    }

    /// Neither the write nor putting the copy back worked. The backup is kept.
    nonisolated struct ListLeftDamaged: LocalizedError {
        var backupName: String

        var errorDescription: String? {
            String(localized: "The menu bar app list could not be changed or put back, so it may be damaged. A copy from before is in \(Constants.displayName)'s Menu Bar App List Backups folder, saved as \(backupName).")
        }
    }

    @MainActor
    static func find(in store: Store = .live, liveness: Liveness? = nil) async throws -> Found {
        let listed = try readList(from: store)
        return await found(among: entries(inPreferences: listed), menuItems: menuItems(inPreferences: listed), liveness: (liveness ?? .live()).verifyingSpotlight())
    }

    @MainActor
    private static func readList(from store: Store) throws -> [String: Any] {
        let preferences = try store.read()
        guard hasReadableList(preferences) else { throw ListDamaged() }
        return preferences
    }

    /// Looks again first, so an app put back since the list was shown stays.
    /// With nothing left to remove, nothing is backed up, written or restarted.
    /// `waitForMoves` runs after that look, which can take long enough for an item move to start.
    @MainActor
    static func remove(
        _ checked: Set<Entry>,
        from store: Store = .live,
        liveness: Liveness? = nil,
        waitForMoves: () async -> Void
    ) async throws -> Removal {
        guard !checked.isEmpty else { return Removal(removed: []) }
        let listed = try readList(from: store)
        let governed = menuItems(inPreferences: listed)
        let gone = await found(among: entries(inPreferences: listed), menuItems: governed, liveness: (liveness ?? .live()).verifyingSpotlight())
            .entries.filter(checked.contains)
        guard !gone.isEmpty else { return Removal(removed: []) }
        await waitForMoves()
        // Nothing awaits from this read to the write, so a change made during the check is kept.
        let fresh = try readList(from: store)
        let freshEntries = Set(entries(inPreferences: fresh))
        let freshItems = menuItems(inPreferences: fresh)
        let current = liveness ?? .live()
        let doomed = gone.filter { entry in
            freshEntries.contains(entry) && freshItems[entry] == governed[entry]
                && !([entry] + (governed[entry] ?? []).compactMap(\.self)).contains(where: current.isBack)
        }
        guard !doomed.isEmpty else { return Removal(removed: []) }
        let backup = try store.backup(fresh)
        do {
            try store.write(removing(Set(doomed), fromPreferences: fresh))
        } catch {
            do {
                try store.write(fresh)
            } catch {
                throw ListLeftDamaged(backupName: backup)
            }
            throw WriteFailed(backupName: backup)
        }
        await store.restart()
        // From here the menu bar has restarted, so every outcome is returned for the caller to relaunch.
        guard let left = try? Set(entries(inPreferences: readList(from: store))) else {
            return Removal(removed: doomed, backupName: backup, isVerified: false)
        }
        return Removal(removed: doomed.filter { !left.contains($0) }, backupName: backup, kept: doomed.filter(left.contains))
    }
}

extension StaleMenuBarEntries {
    /// The list in the preferences at a path, read and written through cfprefsd, which can hold changes the file does not have yet.
    /// The other preferences beside it are never written.
    nonisolated struct StoredList {
        var domain: String

        var file: URL {
            URL(fileURLWithPath: domain + ".plist")
        }

        /// False when the file is there but refused.
        var isMissing: Bool {
            do {
                return try !file.checkResourceIsReachable()
            } catch {
                return (error as? CocoaError)?.code == .fileReadNoSuchFile
            }
        }

        /// Only the list. Empty when macOS has not made one.
        func read() throws -> [String: Any] {
            _ = synchronize()
            if let value { return [listKey: value] }
            // A refused read also comes back as no value, so only the file can show that there is no list.
            guard !isMissing else { return [:] }
            guard let data = try? Data(contentsOf: file) else { throw ListUnreadable() }
            guard let preferences = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { throw ListDamaged() }
            guard preferences[listKey] == nil else { throw ListUnreadable() }
            return [:]
        }

        func write(_ preferences: [String: Any]) throws {
            guard let list = preferences[listKey] as? Data else { throw CocoaError(.fileWriteUnknown) }
            CFPreferencesSetValue(listKey as CFString, list as CFData, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            guard synchronize(), value as? Data == list else { throw CocoaError(.fileWriteUnknown) }
        }

        private var value: Any? {
            CFPreferencesCopyValue(listKey as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        }

        private func synchronize() -> Bool {
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        }
    }
}

@MainActor
extension StaleMenuBarEntries.Store {
    /// Read and written through the grant on the Privacy page or Full Disk Access.
    static var live: Self {
        let list = StaleMenuBarEntries.StoredList(domain: CFPreferencesTrackedApplications.defaultDomain)
        return Self(
            read: {
                // Takes the picked file's grant; without it or Full Disk Access the read fails.
                guard PickedFileAccess.controlCenterAppList.hasAccess || PickedFileAccess.controlCenterVisibilityRecovery.hasAccess
                else {
                    // The access check also fails when macOS has not made the file.
                    guard list.isMissing else { throw StaleMenuBarEntries.ListUnreadable() }
                    return [:]
                }
                return try list.read()
            },
            backup: { try MenuBarAppListBackups.save(list.file, list: $0[StaleMenuBarEntries.listKey] as? Data) },
            write: list.write,
            restart: { await MaintenanceTools.restartControlCenterAndMenuBar() }
        )
    }
}

extension StaleMenuBarEntries.Liveness {
    @MainActor
    static func live() -> Self {
        Self(
            running: Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)),
            registered: { NSWorkspace.shared.urlsForApplications(withBundleIdentifier: $0) },
            indexed: { await spotlight($0) },
            exists: { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) },
            trash: FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash"),
            own: Bundle.main.bundleIdentifier
        )
    }

    /// Nil when the search fails.
    @concurrent
    private nonisolated static func spotlight(_ bundleID: String) async -> [URL]? {
        let result = try? await Subprocess.run(
            .path(FilePath("/usr/bin/mdfind")),
            arguments: ["kMDItemCFBundleIdentifier == '\(bundleID)'"],
            output: .string(limit: 256 * 1024),
            error: .discarded
        )
        guard let result, result.terminationStatus.isSuccess else { return nil }
        return result.standardOutput.split(separator: "\n").map { URL(filePath: String($0)) }
    }
}

nonisolated enum MenuBarAppListBackups {
    static var folder: URL {
        .applicationSupportDirectory.appending(path: "Thaw/Menu Bar App List Backups", directoryHint: .isDirectory)
    }

    /// Returns the folder's name. The copy gets the given list, since the file can lack a change macOS has yet to save to it.
    static func save(_ file: URL, list: Data?, in root: URL = folder, now: Date = .now, keep: Int = 10) throws -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        let name = formatter.string(from: now)
        let destination = root.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let copy = destination.appending(path: file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: copy)
        if let list, var saved = try PropertyListSerialization.propertyList(from: Data(contentsOf: copy), format: nil) as? [String: Any],
           saved[StaleMenuBarEntries.listKey] as? Data != list
        {
            saved[StaleMenuBarEntries.listKey] = list
            try PropertyListSerialization.data(fromPropertyList: saved, format: .binary, options: 0).write(to: copy)
        }
        let all = try FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false)).filter { !$0.hasPrefix(".") }.sorted()
        for old in all.dropLast(keep) {
            try? FileManager.default.removeItem(at: root.appending(path: old))
        }
        return name
    }
}
