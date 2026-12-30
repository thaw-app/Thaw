//
//  SettingsBackupTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// Scratch suites and temporary folders standing in for Thaw's settings and profiles.
@MainActor
final class BackupScratch {
    let suites = ScratchSuites(prefix: "SettingsBackupTests")
    let folder = FileManager.default.temporaryDirectory.appending(path: "SettingsBackupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    static let exported = Date(timeIntervalSince1970: 1_797_500_000)

    isolated deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A scratch suite, and a profiles folder of its own that doesn't exist yet.
    func makePlace() throws -> SettingsBackup.Place {
        let (defaults, name) = try suites.makeNamed()
        return SettingsBackup.Place(defaults: defaults, domain: name, profilesDirectory: folder.appending(path: "\(UUID().uuidString)/Profiles"))
    }

    func settings(at place: SettingsBackup.Place) -> [String: Any] {
        place.defaults.persistentDomain(forName: place.domain) ?? [:]
    }

    func writeProfiles(_ files: [String: String], to place: SettingsBackup.Place) throws {
        try FileManager.default.createDirectory(at: place.profilesDirectory, withIntermediateDirectories: true)
        for (name, text) in files {
            try Data(text.utf8).write(to: place.profilesDirectory.appending(path: name))
        }
    }

    func profileFileNames(at place: SettingsBackup.Place) throws -> Set<String> {
        try Set(FileManager.default.contentsOfDirectory(atPath: place.profilesDirectory.path(percentEncoded: false)))
    }

    /// A property list in the export's shape, written to a new file.
    func writeFile(
        version: Int = SettingsBackup.settingsVersion,
        appVersion: String = "3.0.2",
        settings: [String: Any] = [:],
        profiles: [String: String] = [:],
        changing change: (inout [String: Any]) -> Void = { _ in /* The fields as an export writes them. */ }
    ) throws -> URL {
        var plist: [String: Any] = [
            "Kind": "Thaw settings",
            "SettingsVersion": version,
            "AppVersion": appVersion,
            "AppBuild": "1",
            "Exported": Self.exported,
            "Settings": settings,
            "Profiles": profiles,
        ]
        change(&plist)
        return try write(PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0))
    }

    func write(_ data: Data) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "\(UUID().uuidString).plist")
        try data.write(to: file)
        return file
    }

    static func profileJSON(id: UUID, name: String) -> String {
        #"{"id": "\#(id.uuidString)", "name": "\#(name)", "automation": {"preHook": {"path": "/tmp/pre.sh", "timeoutSeconds": 5, "isEnabled": true}}}"#
    }

    static func listJSON(_ profiles: [(id: UUID, name: String)]) -> String {
        let entries = profiles.map {
            #"{"id": "\#($0.id.uuidString)", "name": "\#($0.name)", "createdAt": "2026-12-01T10:00:00Z", "modifiedAt": "2026-12-01T10:00:00Z"}"#
        }
        return "[\(entries.joined(separator: ", "))]"
    }

    static func profileFiles(count: Int) -> [String: String] {
        Dictionary(uniqueKeysWithValues: (0 ..< count).map { _ in
            let id = UUID()
            return ("\(id.uuidString).json", profileJSON(id: id, name: "P"))
        })
    }
}

@MainActor
@Suite("Settings export and import")
struct SettingsBackupTests {
    private let scratch = BackupScratch()

    @Test("An export imported elsewhere brings its settings and profiles, and that Mac keeps its own keys")
    func roundTrip() throws {
        let source = try scratch.makePlace()
        source.defaults.set(false, forKey: "ShowIceIcon")
        source.defaults.set(2.5, forKey: "RehideInterval")
        source.defaults.set(3, forKey: "RehideStrategy")
        source.defaults.set(Data([1, 2, 3]), forKey: "Hotkeys")
        source.defaults.set(["visible": ["a", "b"]], forKey: "MenuBarItemManager.savedSectionOrder")
        source.defaults.set(Data([4, 2]), forKey: CustomMenuBarItems.storeKey)
        let desk = UUID()
        try scratch.writeProfiles([
            SettingsBackup.profileListName: BackupScratch.listJSON([(desk, "Desk")]),
            "\(desk.uuidString).json": BackupScratch.profileJSON(id: desk, name: "Desk"),
            "notes.txt": "not a profile",
        ], to: source)

        let data = try SettingsBackup.capture(from: source, appVersion: "3.1.0", appBuild: "310", now: BackupScratch.exported).encoded()
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("<key>ShowIceIcon</key>") && text.contains(#""name": "Desk""#), "the file reads as text")
        let file = try scratch.write(data)
        let read = try SettingsBackup.read(from: file)
        #expect(read.appVersion == "3.1.0" && read.appBuild == "310" && read.exported == BackupScratch.exported)

        let target = try scratch.makePlace()
        target.defaults.set(true, forKey: "ShowIceIcon")
        target.defaults.set(true, forKey: "EnableSwapBar")
        target.defaults.set(Data([9]), forKey: "MenuBarLayoutTableBookmark")
        let old = UUID()
        try scratch.writeProfiles(["\(old.uuidString).json": BackupScratch.profileJSON(id: old, name: "Old")], to: target)
        var migrations = 0
        try SettingsBackup.importFile(at: file, into: target) { migrations += 1 }

        let imported = scratch.settings(at: target)
        #expect(imported["ShowIceIcon"] as? Bool == false)
        #expect(imported["RehideInterval"] as? Double == 2.5)
        #expect(imported["RehideStrategy"] as? Int == 3)
        #expect(imported["Hotkeys"] as? Data == Data([1, 2, 3]))
        #expect(imported["MenuBarItemManager.savedSectionOrder"] as? [String: [String]] == ["visible": ["a", "b"]])
        #expect(imported[CustomMenuBarItems.storeKey] as? Data == Data([4, 2]), "the user's own items carry over")
        #expect(imported["EnableSwapBar"] == nil, "a setting the export doesn't have is replaced too")
        #expect(imported["MenuBarLayoutTableBookmark"] as? Data == Data([9]), "this Mac's own keys stay")
        #expect(migrations == 1)

        #expect(try scratch.profileFileNames(at: target) == [SettingsBackup.profileListName, "\(desk.uuidString).json"])
        let profiles = ProfileManager(profilesDirectory: target.profilesDirectory)
        #expect(profiles.profiles.map(\.name) == ["Desk"])
        let hook = try #require(profiles.loadProfile(id: desk).automation?.preHook)
        #expect(hook.path == "/tmp/pre.sh")
        #expect(!hook.isEnabled, "a script comes in switched off, as in an imported profile")
    }

    @Test("Keys that belong to this Mac stay out of an export, and a file that carries them can't bring them in")
    func localKeysStayOut() throws {
        let local = [
            "NSWindow Frame Settings", "NSStatusItem Visible Thaw.ControlItem.Hidden", "SUEnableAutomaticChecks", "SUFeedURL",
            "ThawDebugFeedURL", "MenuBarLayoutTableBookmark", "NativeVisibilityRecoveryFileBookmark", "SettingsURIEnabled",
            "SettingsURIWhitelist", "hasSeenOnboarding", "hasCompletedFirstLaunch", "UnresponsiveMenuBarItems",
            "MenuBarSearchPanelFrame_1", "MenuBarItemManager.pendingRelocations", "ManualBarAtQuit", "SwapActive",
            "GlobalPreProfileHook", "GlobalPostProfileHook", "OverrideIndicatorSwitchedOff", "OverrideIndicatorSectionsBefore",
        ]
        let source = try scratch.makePlace()
        for key in local {
            source.defaults.set("here", forKey: key)
        }
        source.defaults.set(true, forKey: "ShowIceIcon")
        var backup = try SettingsBackup.capture(from: source)
        #expect(Set(backup.settings.keys) == ["ShowIceIcon"])
        #expect(backup.profileFiles.isEmpty, "a Mac without a profiles folder exports none")

        for key in local {
            backup.settings[key] = "planted"
        }
        let target = try scratch.makePlace()
        target.defaults.set("mine", forKey: "SUEnableAutomaticChecks")
        try backup.restore(into: target)
        let imported = scratch.settings(at: target)
        #expect(imported["SUEnableAutomaticChecks"] as? String == "mine")
        #expect(Set(imported.keys) == ["ShowIceIcon", "SUEnableAutomaticChecks"])
    }

    @Test("A file from a newer settings version is refused, naming that version, and nothing changes")
    func newerVersionRefused() throws {
        let target = try scratch.makePlace()
        target.defaults.set(true, forKey: "ShowIceIcon")
        let file = try scratch.writeFile(version: SettingsBackup.settingsVersion + 1, appVersion: "9.0", settings: ["ShowIceIcon": false])
        #expect(throws: SettingsBackup.ReadError.newerVersion(appVersion: "9.0")) {
            try SettingsBackup.importFile(at: file, into: target) { Issue.record("a refused file was migrated") }
        }
        #expect(scratch.settings(at: target)["ShowIceIcon"] as? Bool == true)
        #expect(!FileManager.default.fileExists(atPath: target.profilesDirectory.path(percentEncoded: false)))
        #expect(SettingsBackup.ReadError.newerVersion(appVersion: "9.0").errorDescription?.contains("9.0") == true)
    }

    @Test("A file that isn't a Thaw export, or holds a profile Thaw can't read, is refused and nothing changes")
    func notAnExportRefused() throws {
        let target = try scratch.makePlace()
        target.defaults.set(true, forKey: "ShowIceIcon")
        let id = UUID()
        let files = try [
            scratch.write(Data("not a property list".utf8)),
            scratch.write(PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "com.example"], format: .xml, options: 0)),
            scratch.writeFile { $0["Kind"] = "Something else" },
            scratch.writeFile { $0["SettingsVersion"] = 0 },
            scratch.writeFile { $0["Settings"] = "none" },
            scratch.writeFile(profiles: ["../escape.json": BackupScratch.profileJSON(id: id, name: "Out")]),
            scratch.writeFile(profiles: ["\(id.uuidString).json": "{ not json"]),
            scratch.writeFile(profiles: [SettingsBackup.profileListName: #"{"not": "a list"}"#]),
        ]
        for file in files {
            #expect(throws: SettingsBackup.ReadError.notABackup) {
                try SettingsBackup.importFile(at: file, into: target) { Issue.record("a refused file was migrated") }
            }
        }
        #expect(scratch.settings(at: target)["ShowIceIcon"] as? Bool == true)
        #expect(!FileManager.default.fileExists(atPath: target.profilesDirectory.path(percentEncoded: false)))
    }

    @Test("A file with more profiles than an import takes is refused")
    func tooManyProfilesRefused() throws {
        let count = ProfileImportPolicy.maxEntries + 1
        let file = try scratch.writeFile(profiles: BackupScratch.profileFiles(count: count))
        #expect(throws: ProfileImportPolicy.ImportError.tooManyProfiles(count)) {
            try SettingsBackup.read(from: file)
        }
    }

    @Test("Export doesn't write a file Import would refuse for its profile count or its size")
    func exportKeepsToImportLimits() throws {
        let source = try scratch.makePlace()
        let count = ProfileImportPolicy.maxEntries + 1
        try scratch.writeProfiles(BackupScratch.profileFiles(count: count), to: source)
        #expect(throws: ProfileImportPolicy.ImportError.tooManyProfiles(count)) {
            try SettingsBackup.capture(from: source).encoded()
        }

        var large = try SettingsBackup.capture(from: scratch.makePlace())
        large.settings["Large"] = Data(count: 32 * 1024 * 1024)
        #expect(throws: POSIXError.self) { try large.encoded() }
    }

    @Test("Export refuses a damaged profile or profile list and names the file", arguments: [true, false])
    func damagedProfileIsNotExported(isList: Bool) throws {
        let source = try scratch.makePlace()
        let desk = UUID()
        let profile = "\(desk.uuidString).json"
        var files = [
            SettingsBackup.profileListName: BackupScratch.listJSON([(desk, "Desk")]),
            profile: BackupScratch.profileJSON(id: desk, name: "Desk"),
        ]
        let damaged = isList ? SettingsBackup.profileListName : profile
        files[damaged] = files[damaged].map { String($0.dropLast(5)) }
        try scratch.writeProfiles(files, to: source)

        let error = #expect(throws: CocoaError.self) { try SettingsBackup.capture(from: source).encoded() }
        #expect(error?.code == .fileReadCorruptFile)
        #expect(error?.localizedDescription.contains(damaged) == true)

        let file = scratch.folder.appending(path: "Damaged.plist")
        let flow = SettingsBackupFlow(choosers: .init(save: { _ in file }, open: { nil }), place: source)
        flow.export()
        #expect(flow.errorMessage != nil && flow.status == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    }

    @Test("A profile the list names without its file is left out when the export is imported")
    func listedProfileWithoutFileLeftOut() throws {
        let source = try scratch.makePlace()
        let kept = UUID()
        try scratch.writeProfiles([
            SettingsBackup.profileListName: BackupScratch.listJSON([(kept, "Kept"), (UUID(), "Gone")]),
            "\(kept.uuidString).json": BackupScratch.profileJSON(id: kept, name: "Kept"),
        ], to: source)
        let file = try scratch.write(SettingsBackup.capture(from: source).encoded())

        let target = try scratch.makePlace()
        try SettingsBackup.importFile(at: file, into: target) { /* No settings to migrate. */ }
        #expect(ProfileManager(profilesDirectory: target.profilesDirectory).profiles.map(\.name) == ["Kept"])
    }

    @Test("An export from an older version comes in through the migrations a launch runs", .scratchDefaults)
    func olderExportMigrates() throws {
        let name = ScratchDefaults.name("SettingsBackupTests")
        try ScratchDefaults.installStore(named: name)
        defer { ScratchDefaults.restoreStore(removing: name) }
        let place = SettingsBackup.Place(defaults: Defaults.store, domain: name, profilesDirectory: scratch.folder.appending(path: "Migrated/Profiles"))
        let file = try scratch.writeFile(appVersion: "3.0.2", settings: [
            Defaults.Key.lastWhatsNewVersion.rawValue: "3.0.2",
            MigrationManager.statusMenuPanelOptionKey: true,
        ])

        try SettingsBackup.importFile(at: file, into: place) { MigrationManager().migrateSettings(spaces: []) }

        #expect(Defaults.bool(forKey: .rightClickOpensMenu), "3.0's right click opened the menu, so the imported settings keep it")
        #expect(Defaults.store.object(forKey: MigrationManager.statusMenuPanelOptionKey) == nil, "a retired option goes")
    }

    @Test("The suggested name says which Thaw and which day")
    func suggestedName() throws {
        let day = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 23, minute: 30)))
        #expect(SettingsBackup.suggestedFileName(now: day) == "\(Constants.displayName) Settings 2026-12-17.plist")
    }
}

@MainActor
@Suite("Export and Import on the Troubleshooting page")
struct SettingsBackupFlowTests {
    private let scratch = BackupScratch()

    @Test("Export writes the file chosen and says so; closing the panel writes nothing")
    func export() throws {
        let place = try scratch.makePlace()
        place.defaults.set(false, forKey: "ShowIceIcon")
        let file = scratch.folder.appending(path: "Chosen.plist")
        var suggested: String?
        var answer: URL?
        let flow = SettingsBackupFlow(choosers: .init(save: { suggested = $0; return answer }, open: { nil }), place: place)

        flow.export(now: BackupScratch.exported)
        #expect(suggested == SettingsBackup.suggestedFileName(now: BackupScratch.exported))
        #expect(flow.status == nil)

        try FileManager.default.createDirectory(at: scratch.folder, withIntermediateDirectories: true)
        answer = file
        flow.export()
        #expect(try SettingsBackup.read(from: file).settings["ShowIceIcon"] as? Bool == false)
        #expect(flow.status == "Saved as Chosen.plist.")

        answer = scratch.folder.appending(path: "Missing/Chosen.plist")
        flow.export()
        #expect(flow.errorMessage != nil)
        #expect(String(localized: flow.errorTitle) == "Couldn’t export settings")
    }

    @Test("Import refuses a file it can't read before asking, and asks with the version and date of one it can")
    func chooseImport() throws {
        var answer: URL?
        let flow = try SettingsBackupFlow(choosers: .init(save: { _ in nil }, open: { answer }), place: scratch.makePlace())
        flow.chooseImport()
        #expect(flow.pendingImport == nil && flow.errorMessage == nil)

        answer = try scratch.writeFile { $0["Kind"] = "Something else" }
        flow.chooseImport()
        #expect(flow.pendingImport == nil)
        #expect(flow.errorMessage == SettingsBackup.ReadError.notABackup.errorDescription)
        #expect(String(localized: flow.errorTitle) == "Couldn’t import settings")

        let good = try scratch.writeFile(appVersion: "3.0.2")
        answer = good
        flow.chooseImport()
        let pending = try #require(flow.pendingImport)
        #expect(pending.file == good && pending.id == good)
        #expect(pending.appVersion == "3.0.2" && pending.exported == BackupScratch.exported)
    }

    @Test("Confirming has the app import the file, then shows what it said or why it failed")
    func confirmImport() async throws {
        let flow = try SettingsBackupFlow(choosers: .init(save: { _ in nil }, open: { nil }), place: scratch.makePlace())
        let file = scratch.folder.appending(path: "Thaw Settings.plist")
        let pending = SettingsBackupFlow.PendingImport(file: file, appVersion: "3.0.2", exported: BackupScratch.exported)
        flow.pendingImport = pending
        var asked = [ToolsTask]()

        await flow.confirmImport(pending) { task, report in
            asked.append(task)
            report(.restored(written: 1, skipped: 0))
            report(.message("Settings imported. Relaunching…"))
        }
        #expect(asked == [.importSettings(file)])
        #expect(flow.pendingImport == nil && !flow.isImporting)
        #expect(flow.status == "Settings imported. Relaunching…")

        await flow.confirmImport(pending) { _, _ in throw ToolsTaskFailure(message: "The app refused.") }
        #expect(flow.errorMessage == "The app refused.")
        #expect(String(localized: flow.errorTitle) == "Couldn’t import settings")
    }
}
