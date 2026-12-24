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
        /// Returns the copy's name.
        var backup: () throws -> String
        var write: ([String: Any]) throws -> Void
        /// Puts the named copy's bytes back over the list. Throws unless the list then holds them.
        var restore: (String) throws -> Void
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
        let listed = try entries(inPreferences: readList(from: store))
        return await found(among: listed, liveness: (liveness ?? .live()).verifyingSpotlight())
    }

    @MainActor
    private static func readList(from store: Store) throws -> [String: Any] {
        let preferences = try store.read()
        guard hasReadableList(preferences) else { throw ListDamaged() }
        return preferences
    }

    /// Looks again first, so an app put back since the list was shown stays.
    /// With nothing left to remove, nothing is backed up, written or restarted.
    @MainActor
    static func remove(_ checked: Set<Entry>, from store: Store = .live, liveness: Liveness? = nil) async throws -> Removal {
        guard !checked.isEmpty else { return Removal(removed: []) }
        let listed = try entries(inPreferences: readList(from: store))
        let gone = await stale(among: listed, liveness: (liveness ?? .live()).verifyingSpotlight()).filter(checked.contains)
        guard !gone.isEmpty else { return Removal(removed: []) }
        // Nothing awaits from this read to the write, so a change made during the check is kept.
        let fresh = try readList(from: store)
        let doomed = gone.filter(Set(entries(inPreferences: fresh)).contains)
        guard !doomed.isEmpty else { return Removal(removed: []) }
        let backup = try store.backup()
        do {
            try store.write(removing(Set(doomed), fromPreferences: fresh))
        } catch {
            // The write is in place, so a failed one can leave the file cut off.
            do {
                try store.restore(backup)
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

@MainActor
extension StaleMenuBarEntries.Store {
    /// Read and written through the grant on the Privacy page or Full Disk Access.
    static var live: Self {
        let file = URL(fileURLWithPath: CFPreferencesTrackedApplications.defaultDomain + ".plist")
        return Self(
            read: {
                // Takes the picked file's grant; without it or Full Disk Access the read fails.
                guard PickedFileAccess.controlCenterAppList.hasAccess || PickedFileAccess.controlCenterVisibilityRecovery.hasAccess,
                      let data = try? Data(contentsOf: file)
                else { throw StaleMenuBarEntries.ListUnreadable() }
                guard let preferences = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
                    throw StaleMenuBarEntries.ListDamaged()
                }
                return preferences
            },
            backup: { try MenuBarAppListBackups.save(file) },
            write: { preferences in
                // In place: the grant covers this one file, not its folder.
                try PropertyListSerialization.data(fromPropertyList: preferences, format: .binary, options: 0).write(to: file)
            },
            restore: { name in
                let copy = MenuBarAppListBackups.folder.appending(path: name, directoryHint: .isDirectory).appending(path: file.lastPathComponent)
                let saved = try Data(contentsOf: copy)
                try saved.write(to: file)
                guard try Data(contentsOf: file) == saved else { throw CocoaError(.fileWriteUnknown) }
            },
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

    /// Returns the folder's name.
    static func save(_ file: URL, in root: URL = folder, now: Date = .now, keep: Int = 10) throws -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        let name = formatter.string(from: now)
        let destination = root.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: file, to: destination.appending(path: file.lastPathComponent))
        let all = try FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false)).filter { !$0.hasPrefix(".") }.sorted()
        for old in all.dropLast(keep) {
            try? FileManager.default.removeItem(at: root.appending(path: old))
        }
        return name
    }
}
