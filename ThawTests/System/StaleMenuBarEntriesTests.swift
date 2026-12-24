//
//  StaleMenuBarEntriesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("Removed apps in macOS's menu bar app list")
struct StaleMenuBarEntriesTests {
    typealias Entry = StaleMenuBarEntries.Entry

    /// One app running, three registered (one only in the Trash), one only in Spotlight, and one whose search fails.
    private let liveness = Self.fixtureLiveness()

    private nonisolated static func fixtureLiveness() -> StaleMenuBarEntries.Liveness {
        let onDisk: Set = [
            "/Applications/Installed.app", "/Applications/Suite.app", "/Users/t/.Trash/Trashed.app", "/Volumes/X/Spotlit.app", "/usr/local/bin/tool",
        ]
        let registered = [
            "com.example.installed": "/Applications/Installed.app", "com.example.Suite": "/Applications/Suite.app",
            "com.example.trashed": "/Users/t/.Trash/Trashed.app",
        ]
        return StaleMenuBarEntries.Liveness(
            running: ["com.example.running"],
            registered: { registered[$0].map { [URL(filePath: $0)] } ?? [] },
            indexed: { id in
                switch id {
                case "com.example.unsearchable": nil
                case "com.example.spotlit": [URL(filePath: "/Volumes/X/Spotlit.app")]
                case "com.stonerl.Thaw": [URL(filePath: "/Applications/Thaw.app")]
                default: []
                }
            },
            exists: { onDisk.contains($0.path(percentEncoded: false)) },
            trash: URL(filePath: "/Users/t/.Trash"),
            own: "com.stonerl.Thaw"
        )
    }

    private static let bundles = [
        "com.example.gone", "com.example.installed", "com.example.running", "com.example.trashed", "com.example.Suite.helper.Renderer",
        "com.example.spotlit", "com.example.unsearchable", "com.apple.Siri", "com.stonerl.Thaw", "com.stonerl.Thaw.Settings", "NotABundleID",
    ]
    private static let programs = ["file:///usr/local/bin/tool", "file:///tmp/gone%20tool", "file:///Users/t/.Trash/Trashed.app"]
    private static let gone = [
        Entry(kind: .bundle, name: "com.example.gone"), Entry(kind: .bundle, name: "com.example.trashed"),
        Entry(kind: .program, name: "file:///Users/t/.Trash/Trashed.app"), Entry(kind: .program, name: "file:///tmp/gone%20tool"),
    ]

    private func encoded(_ value: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }

    private func decoded(_ value: Any?) throws -> Any {
        try PropertyListSerialization.propertyList(from: #require(value as? Data), format: nil)
    }

    /// Control Center's preferences: the list, a per-app map of Live Activity apps, a plain list and a switch.
    private func preferences() throws -> [String: Any] {
        let keys: [[String: Any]] = Self.bundles.map { ["bundle": ["_0": $0]] }
            + Self.programs.map { ["adhocBinary": ["_0": ["relative": $0]]] }
        return try [
            StaleMenuBarEntries.listKey: encoded(keys.flatMap { [$0, ["isAllowed": true]] }),
            "remoteLiveActivityApplications": encoded(["com.example.gone": ["isAllowed": true], "com.example.installed": ["isAllowed": true]]),
            "presentedLocalLiveActivityApplications": encoded(["com.example.gone"]),
            "showSpotlight": false,
        ]
    }

    @Test("Only apps gone from this Mac are stale: installed, running, helper, Apple, Thaw and unknown entries stay")
    func staleness() async throws {
        let entries = try StaleMenuBarEntries.entries(inPreferences: preferences())
        #expect(entries.count == Self.bundles.count + Self.programs.count)
        #expect(await StaleMenuBarEntries.stale(among: entries, liveness: liveness) == Self.gone)
    }

    @Test("Removing drops only the list's pairs, and never touches the iPhone Live Activity apps")
    func removing() throws {
        let doomed = Set(Self.gone.dropFirst())
        let original = try preferences()
        let cleaned = StaleMenuBarEntries.removing(doomed, fromPreferences: original)
        #expect(Set(StaleMenuBarEntries.entries(inPreferences: cleaned)) == Set(StaleMenuBarEntries.entries(inPreferences: original)).subtracting(doomed))
        #expect(cleaned["remoteLiveActivityApplications"] as? Data == original["remoteLiveActivityApplications"] as? Data, "iPhone apps are never removed")
        let everyGone = StaleMenuBarEntries.removing(Set(Self.gone), fromPreferences: original)
        #expect(everyGone["remoteLiveActivityApplications"] as? Data == original["remoteLiveActivityApplications"] as? Data)
        #expect(cleaned["presentedLocalLiveActivityApplications"] as? Data == original["presentedLocalLiveActivityApplications"] as? Data)
        #expect(cleaned["showSpotlight"] as? Bool == false)
    }

    /// A store kept in memory that records its steps.
    private final class FakeStore {
        var preferences: [String: Any]
        var steps = [String]()
        var backupFails = false
        var writeFails = false
        var restoreFails = false
        var refusesWrites = false
        var isDamagedByRestart = false

        init(_ preferences: [String: Any]) {
            self.preferences = preferences
        }

        @MainActor var store: StaleMenuBarEntries.Store {
            StaleMenuBarEntries.Store(
                read: {
                    self.steps.append("read")
                    return self.preferences
                },
                backup: {
                    self.steps.append("backup")
                    if self.backupFails {
                        throw CocoaError(.fileWriteNoPermission)
                    }
                    return "2026-12-19_120000"
                },
                write: { written in
                    self.steps.append("write")
                    if self.writeFails {
                        throw CocoaError(.fileWriteOutOfSpace)
                    }
                    if !self.refusesWrites {
                        self.preferences = written
                    }
                },
                restore: { name in
                    self.steps.append("restore \(name)")
                    if self.restoreFails {
                        throw CocoaError(.fileWriteOutOfSpace)
                    }
                },
                restart: {
                    self.steps.append("restart")
                    if self.isDamagedByRestart {
                        self.preferences = [StaleMenuBarEntries.listKey: Data([0, 1, 2])]
                    }
                }
            )
        }
    }

    @Test("Only the checked entries go; one the person unchecked stays though stale")
    func uncheckedStays() async throws {
        let fake = try FakeStore(preferences())
        let removal = try await StaleMenuBarEntries.remove(Set(Self.gone.dropFirst()), from: fake.store, liveness: liveness)
        #expect(removal == StaleMenuBarEntries.Removal(removed: Array(Self.gone.dropFirst()), backupName: "2026-12-19_120000"))
        let left = await StaleMenuBarEntries.stale(among: StaleMenuBarEntries.entries(inPreferences: fake.preferences), liveness: liveness)
        #expect(left == [Self.gone[0]])
    }

    @Test("The backup is taken before the write, and a failed backup writes and restarts nothing")
    func backupBeforeWrite() async throws {
        let fake = try FakeStore(preferences())
        _ = try await StaleMenuBarEntries.remove(Set(Self.gone), from: fake.store, liveness: liveness)
        #expect(fake.steps == ["read", "read", "backup", "write", "restart", "read"])

        let failing = try FakeStore(preferences())
        failing.backupFails = true
        await #expect(throws: CocoaError.self) {
            _ = try await StaleMenuBarEntries.remove(Set(Self.gone), from: failing.store, liveness: liveness)
        }
        #expect(failing.steps == ["read", "read", "backup"])
    }

    @Test("Nothing checked, or nothing still stale, touches nothing")
    func nothingToDo() async throws {
        let fake = try FakeStore(preferences())
        #expect(try await StaleMenuBarEntries.remove([], from: fake.store, liveness: liveness).removed.isEmpty)
        #expect(fake.steps.isEmpty)
        let installed = Entry(kind: .bundle, name: "com.example.installed")
        #expect(try await StaleMenuBarEntries.remove([installed], from: fake.store, liveness: liveness).removed.isEmpty)
        #expect(fake.steps == ["read"])
    }

    @Test("A backup copies the file into its own folder and keeps the newest ten")
    func backupsKeepTen() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "StaleMenuBarEntriesTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "group.com.apple.controlcenter.plist")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try encoded(["showSpotlight": true]).write(to: file)
        let backups = root.appending(path: "backups")
        let names = try (0 ..< 12).map { try MenuBarAppListBackups.save(file, in: backups, now: Date(timeIntervalSince1970: 1_800_000_000 + Double($0) * 60)) }
        let kept = try FileManager.default.contentsOfDirectory(atPath: backups.path(percentEncoded: false)).sorted()
        #expect(kept == Array(names.suffix(10)))
        #expect(try Data(contentsOf: backups.appending(path: "\(names[11])/\(file.lastPathComponent)")) == Data(contentsOf: file))
    }

    @Test("Entries macOS kept are told apart from those that went")
    func refusedWrite() async throws {
        let fake = try FakeStore(preferences())
        fake.refusesWrites = true
        let removal = try await StaleMenuBarEntries.remove(Set(Self.gone), from: fake.store, liveness: liveness)
        #expect(removal.removed.isEmpty)
        #expect(removal.kept == Self.gone)
        #expect(removal.backupName == "2026-12-19_120000")
    }

    @Test("A list that cannot be read after the restart leaves the removal unconfirmed")
    func unreadableAfterRestart() async throws {
        let fake = try FakeStore(preferences())
        fake.isDamagedByRestart = true
        let removal = try await StaleMenuBarEntries.remove(Set(Self.gone), from: fake.store, liveness: liveness)
        #expect(removal == .init(removed: Self.gone, backupName: "2026-12-19_120000", isVerified: false))
        #expect(ToolsTaskPerformer.describe(removal).hasPrefix("\(Constants.displayName) could not read the menu bar list after the restart."))
    }

    @Test("What is said after a removal counts only the apps that went, and names the backup", arguments: [
        (0, 2, "macOS kept Control Center's app list as it was. Nothing was removed."),
        (1, 1, "Removed 1 app from the menu bar list. macOS kept the others."),
        (2, 0, "Removed 2 apps from the menu bar list."),
    ])
    func removalText(removed: Int, kept: Int, said: String) {
        let removal = StaleMenuBarEntries.Removal(removed: Array(Self.gone.prefix(removed)), backupName: "Backup 1", kept: Array(Self.gone.suffix(kept)))
        #expect(ToolsTaskPerformer.describe(removal) == "\(said) Backup saved as Backup 1. Relaunching…")
    }

    @Test("An error says whether the list was changed, and names the backup when there is one")
    func errorTexts() {
        #expect(StaleMenuBarEntries.ListUnreadable().localizedDescription.contains("Privacy page"))
        #expect(StaleMenuBarEntries.ListDamaged().localizedDescription.contains("Nothing was changed."))
        let failed = StaleMenuBarEntries.WriteFailed(backupName: "Backup 1").localizedDescription
        #expect(failed.contains("put back as it was") && failed.contains("Backup 1"))
        let damaged = StaleMenuBarEntries.ListLeftDamaged(backupName: "Backup 1").localizedDescription
        #expect(damaged.contains("may be damaged") && damaged.contains("Backup 1"))
    }

    @Test("Looking for removed apps reads the list once and changes nothing")
    func findOnlyReads() async throws {
        let fake = try FakeStore(preferences())
        let found = try await StaleMenuBarEntries.find(in: fake.store, liveness: liveness)
        #expect(found.entries == Self.gone)
        #expect(fake.steps == ["read"])
    }

    @Test("A failed write puts the backup back, and says so when that fails too")
    func failedWrite() async throws {
        let fake = try FakeStore(preferences())
        fake.writeFails = true
        await #expect(throws: StaleMenuBarEntries.WriteFailed.self) {
            _ = try await StaleMenuBarEntries.remove(Set(Self.gone), from: fake.store, liveness: liveness)
        }
        #expect(fake.steps.suffix(2) == ["write", "restore 2026-12-19_120000"])
        fake.restoreFails = true
        await #expect(throws: StaleMenuBarEntries.ListLeftDamaged.self) {
            _ = try await StaleMenuBarEntries.remove(Set(Self.gone), from: fake.store, liveness: liveness)
        }
        #expect(!fake.steps.contains("restart"))
    }

    @Test("A list that cannot be read is an error, not an empty list")
    func damagedList() async throws {
        let fake = FakeStore([StaleMenuBarEntries.listKey: Data([0, 1, 2])])
        await #expect(throws: StaleMenuBarEntries.ListDamaged.self) {
            _ = try await StaleMenuBarEntries.find(in: fake.store, liveness: liveness)
        }
        #expect(StaleMenuBarEntries.hasReadableList([:]))
        #expect(try StaleMenuBarEntries.hasReadableList(preferences()))
    }

    @Test("What could not be checked is marked unsure: a drive that is away, or no answer from Spotlight")
    func unsure() async {
        let away = Entry(kind: .program, name: "file:///Volumes/Away/tool")
        let found = await StaleMenuBarEntries.found(among: [away, Self.gone[0]], liveness: liveness)
        #expect(found == .init(entries: [away, Self.gone[0]], unsure: [away]))
        var silent = liveness
        silent.spotlightAnswers = false
        let unanswered = await StaleMenuBarEntries.found(among: Array(Self.gone.prefix(2)), liveness: silent)
        #expect(unanswered == .init(entries: Array(Self.gone.prefix(2)), unsure: [Self.gone[0]]), "one in the Trash is gone for certain")
    }
}
