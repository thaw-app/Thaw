//
//  SettingsBackup.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Thaw's settings and profiles in one property list: what Export writes and Import reads back.
struct SettingsBackup {
    /// Raise when stored settings change in a way an older build would misread. Import refuses a file with a higher one.
    static let settingsVersion = 1

    var version = Self.settingsVersion
    var appVersion: String
    var appBuild: String
    var exported: Date
    /// The defaults domain. Keys that stay on this Mac are left out of an export and ignored in an import.
    var settings: [String: Any]
    /// The profiles folder's files by name: the profile list and one file per profile, as Thaw writes them.
    var profileFiles: [String: Data]

    /// A defaults domain and a profiles folder: where settings are exported from and imported into.
    struct Place {
        var defaults: UserDefaults
        var domain: String
        var profilesDirectory: URL

        /// This copy of Thaw's own. Thaw Debug has a domain of its own and shares the profiles folder.
        static var live: Place {
            Place(defaults: .standard, domain: Constants.bundleIdentifier, profilesDirectory: ProfileManager.defaultDirectory)
        }
    }

    nonisolated enum ReadError: LocalizedError, Equatable {
        case notABackup
        case newerVersion(appVersion: String)

        var errorDescription: String? {
            switch self {
            case .notABackup:
                String(
                    localized: "This file isn’t a \(Constants.displayName) settings export, or it’s damaged.",
                    comment: "Import Settings refused a file. The argument is the app's name."
                )
            case let .newerVersion(appVersion):
                String(
                    localized: "This file was exported from a newer \(Constants.displayName) (\(appVersion)). Update \(Constants.displayName), then import it again.",
                    comment: "Import Settings refused a file from a newer version: the app's name, the version that exported the file, then the app's name again."
                )
            }
        }
    }

    private enum Field {
        static let kind = "Kind"
        static let version = "SettingsVersion"
        static let appVersion = "AppVersion"
        static let appBuild = "AppBuild"
        static let exported = "Exported"
        static let settings = "Settings"
        static let profiles = "Profiles"
    }

    /// What the Kind field holds, so Import can tell its own files from any other property list.
    private static let kind = "Thaw settings"
    /// Far above any real export, so a stray file can't stall Thaw.
    private static let maxFileSize = 32 * 1024 * 1024
    static let profileListName = "profiles.json"
}

// MARK: - Export

extension SettingsBackup {
    /// The settings and profiles at place as they are now.
    static func capture(
        from place: Place,
        appVersion: String = Constants.versionString,
        appBuild: String = Constants.buildString,
        now: Date = .now
    ) throws -> SettingsBackup {
        let domain = place.defaults.persistentDomain(forName: place.domain) ?? [:]
        return try SettingsBackup(
            appVersion: appVersion,
            appBuild: appBuild,
            exported: now,
            settings: domain.filter { !staysOnThisMac($0.key) },
            profileFiles: profileFiles(in: place.profilesDirectory)
        )
    }

    /// The file as an XML property list, with each profile file as its JSON text so it stays readable.
    /// Keeps to Import's limits and refuses a damaged profile, so Export never writes a file that Import refuses.
    func encoded() throws -> Data {
        try Self.checkProfileCount(profileFiles.keys)
        var files = [String: String]()
        for (name, data) in profileFiles {
            guard let text = String(data: data, encoding: .utf8) else {
                throw CocoaError(.fileReadInapplicableStringEncoding)
            }
            guard (try? Self.checkedProfiles([name: text])) != nil else {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: name])
            }
            files[name] = text
        }
        let plist: [String: Any] = [
            Field.kind: Self.kind,
            Field.version: version,
            Field.appVersion: appVersion,
            Field.appBuild: appBuild,
            Field.exported: exported,
            Field.settings: settings,
            Field.profiles: files,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        guard data.count <= Self.maxFileSize else { throw POSIXError(.EFBIG) }
        return data
    }

    static func suggestedFileName(now: Date = .now) -> String {
        let day = now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return "\(Constants.displayName) Settings \(day).plist"
    }

    /// The profile a file in the profiles folder holds, from its name, as ProfileManager names them.
    static func profileID(fileName: String) -> UUID? {
        guard fileName.hasSuffix(".json") else { return nil }
        return UUID(uuidString: String(fileName.dropLast(".json".count)))
    }

    private static func profileFiles(in directory: URL) throws -> [String: Data] {
        guard FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)) else { return [:] }
        var files = [String: Data]()
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            let name = file.lastPathComponent
            if name == profileListName || profileID(fileName: name) != nil {
                files[name] = try Data(contentsOf: file)
            }
        }
        return files
    }
}

// MARK: - Import

extension SettingsBackup {
    /// Reads and checks an export. Its profiles come in as an imported profile does: scripts off until approved.
    init(data: Data, understoodVersion: Int = Self.settingsVersion) throws {
        guard
            data.count <= Self.maxFileSize,
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            plist[Field.kind] as? String == Self.kind,
            let version = plist[Field.version] as? Int, version > 0
        else {
            throw ReadError.notABackup
        }
        let appVersion = plist[Field.appVersion] as? String ?? ""
        guard version <= understoodVersion else {
            throw ReadError.newerVersion(appVersion: appVersion)
        }
        guard
            let settings = plist[Field.settings] as? [String: Any],
            let files = plist[Field.profiles] as? [String: String],
            let exported = plist[Field.exported] as? Date
        else {
            throw ReadError.notABackup
        }
        try self.init(
            version: version,
            appVersion: appVersion,
            appBuild: plist[Field.appBuild] as? String ?? "",
            exported: exported,
            settings: settings,
            profileFiles: Self.checkedProfiles(files)
        )
    }

    static func read(from file: URL) throws -> SettingsBackup {
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= maxFileSize else { throw ReadError.notABackup }
        return try SettingsBackup(data: Data(contentsOf: file))
    }

    /// Reads the export at file again, replaces the settings and profiles at place with it, then
    /// brings them up to date with migrate.
    static func importFile(at file: URL, into place: Place, migrate: () -> Void) throws {
        try read(from: file).restore(into: place)
        migrate()
    }

    /// Replaces the profiles, then the settings. When the profiles can't be replaced, neither changes.
    func restore(into place: Place) throws {
        try replaceProfiles(in: place.profilesDirectory)
        let defaults = place.defaults
        // Key by key through defaults, not setPersistentDomain, so the migrations that follow can remove what it wrote.
        for key in (defaults.persistentDomain(forName: place.domain) ?? [:]).keys where settings[key] == nil && !Self.staysOnThisMac(key) {
            defaults.removeObject(forKey: key)
        }
        for (key, value) in settings where !Self.staysOnThisMac(key) {
            defaults.set(value, forKey: key)
        }
    }

    /// Writes the files beside the folder first, so a failure halfway leaves the folder as it was.
    private func replaceProfiles(in directory: URL) throws {
        let fileManager = FileManager.default
        let parent = directory.deletingLastPathComponent()
        let staging = parent.appending(path: ".\(directory.lastPathComponent)-import-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            for (name, data) in profileFiles {
                try data.write(to: staging.appending(path: name), options: .atomic)
            }
            if fileManager.fileExists(atPath: directory.path(percentEncoded: false)) {
                _ = try fileManager.replaceItemAt(directory, withItemAt: staging)
            } else {
                try fileManager.moveItem(at: staging, to: directory)
            }
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }

    /// Each profile file decoded, so a damaged one refuses the file before anything is written.
    private static func checkedProfiles(_ files: [String: String]) throws -> [String: Data] {
        try checkProfileCount(files.keys)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let carried = Set(files.keys.compactMap(profileID(fileName:)))
        var checked = [String: Data]()
        for (name, text) in files {
            let data = Data(text.utf8)
            if name == profileListName, let list = try? decoder.decode([ProfileMetadata].self, from: data) {
                // A profile listed without its file can't be applied, so the list comes in without it.
                let listed = list.filter { carried.contains($0.id) }
                checked[name] = listed.count == list.count ? data : try encoder.encode(listed)
            } else if let id = profileID(fileName: name), let profile = try? decoder.decode(Profile.self, from: data) {
                let safe = Profile(
                    id: id,
                    name: profile.name,
                    createdAt: profile.createdAt,
                    modifiedAt: profile.modifiedAt,
                    content: ProfileImportPolicy.sanitized(profile.content)
                )
                checked[name] = try encoder.encode(safe)
            } else {
                throw ReadError.notABackup
            }
        }
        return checked
    }

    private static func checkProfileCount(_ names: some Collection<String>) throws {
        let profileCount = names.count { $0 != profileListName }
        guard profileCount <= ProfileImportPolicy.maxEntries else {
            throw ProfileImportPolicy.ImportError.tooManyProfiles(profileCount)
        }
    }
}

// MARK: - Keys that stay on this Mac

extension SettingsBackup {
    /// Left out of exports, and kept as they are by imports: what only holds on this Mac or right now, such as AppKit's
    /// and the updater's records, file access and trust granted here, prompts answered, and what Thaw learned of the items here.
    /// Scripts stay too: the Scripts module takes the global ones over unreviewed, unlike a profile's, which come in off.
    static func staysOnThisMac(_ key: String) -> Bool {
        localPrefixes.contains { key.hasPrefix($0) } || key.hasSuffix("Bookmark") || localKeys.contains(key)
    }

    private static let localPrefixes = ["NS", "SU", "MenuBarSearchPanelFrame_"]

    private static let localKeys: Set<String> = Set([
        Defaults.Key.settingsURIEnabled, .settingsURIWhitelist, .settingsURISigningIdentities, .settingsURICodeHashes,
        .hasCompletedFirstLaunch, .hasSeenUpdateConsent, .hasSeenOnboarding, .onboardingVersion,
        .hasAnsweredHiddenAppsRestoreOffer, .dismissedFirstRunHints,
        .unresponsiveMenuBarItems, .cannotCompleteMenuBarItems, .strandedMenuBarItems, .menuBarFailureLedgerVersion,
        .menuBarItemVolatilityIndex, .swapActive, .globalPreProfileHook, .globalPostProfileHook,
    ].map(\.rawValue)).union([
        "ThawDebugFeedURL",
        "ResetsTipsAtNextLaunch",
        "FocusFilterRequestedProfileID",
        "ManualBarAtQuit",
        "RetiredItemNames",
        Defaults.Key.overflowItemWidths.rawValue,
        "OverrideIndicatorSwitchedOff",
        "OverrideIndicatorSectionsBefore",
        "MenuBarItemManager.knownItemIdentifiers",
        "MenuBarItemManager.expectedMenuBarHosts",
        "MenuBarItemManager.learnedOpenMethods",
        "MenuBarItemManager.ignoredRealClicks",
        "ThawBar.lastBarColors",
        "MenuBarItemManager.pressEndedApp",
        "MenuBarItemManager.learnedVolatileTitleOwners",
        "MenuBarItemManager.menuBarAgentIgnoresPreferredPositions",
        "MenuBarItemManager.menuBarAgentIgnoresPreferredPositionsOSBuild",
        "MenuBarItemManager.positionStoreHygieneCandidates",
        "MenuBarItemManager.pendingRelocations",
        "MenuBarItemManager.pendingReturnDestinations",
    ])
}
