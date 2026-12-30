//
//  ProfileManagerStorageTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Observation
import Testing
@testable import Thaw
import ThawModuleKit
import ThawUI

/// Saving, editing and exporting profiles on disk. Profiles live in a throwaway
/// directory and settings in a throwaway suite, and nothing here applies a profile.
@MainActor
@Suite("Profile manager storage", .serialized, .scratchDefaults)
struct ProfileManagerStorageTests {
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private static func manifest(in directory: URL) throws -> [ProfileMetadata] {
        let data = try Data(contentsOf: directory.appendingPathComponent("profiles.json"))
        return try decoder.decode([ProfileMetadata].self, from: data)
    }

    private static func fileExists(_ id: UUID, in directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("\(id.uuidString).json").path)
    }

    @Test("A new manager over an empty directory has no profiles and creates the directory")
    func emptyDirectory() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let manager = ProfileManager(profilesDirectory: tmp)
        #expect(manager.profiles.isEmpty)
        #expect(FileManager.default.fileExists(atPath: tmp.path))
    }

    @Test("A manifest that cannot be read loads as no profiles")
    func unreadableManifest() throws {
        let tmp = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: tmp) }
        try Data("garbage".utf8).write(to: tmp.appendingPathComponent("profiles.json"))
        #expect(ProfileManager(profilesDirectory: tmp).profiles.isEmpty)
    }

    @Test("A manifest that cannot be read keeps its file and the saved profile shortcuts")
    func unreadableManifestIsKept() throws {
        let tmp = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let unreadable = Data("garbage".utf8)
        try unreadable.write(to: tmp.appendingPathComponent("profiles.json"))
        let shortcuts = [UUID().uuidString: Data([1])]
        HotkeyBindingStore.profiles.setRawBindings(shortcuts)
        let manager = ProfileManager(profilesDirectory: tmp)
        let appState = AppState()
        manager.appState = appState

        manager.rebuildProfileHotkeys()
        #expect(HotkeyBindingStore.profiles.rawBindings() == shortcuts, "no profile is listed, but none was deleted")

        #expect(throws: DecodingError.self) {
            try manager.saveProfile(name: "New", from: appState)
        }
        #expect(try Data(contentsOf: tmp.appendingPathComponent("profiles.json")) == unreadable)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tmp.path) == ["profiles.json"])
    }

    @Test("A directory with no manifest yet takes its first profile")
    func firstProfileWithoutManifest() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let id = try ProfileManager(profilesDirectory: tmp).saveProfile(name: "First", from: AppState())
        #expect(try Self.manifest(in: tmp).map(\.id) == [id])
    }

    @Test("Saving captures the current settings and adds the profile to the manifest")
    func saveCapturesCurrentState() throws {
        try ProfileTestDirectory.withManager(seeding: []) { manager, tmp in
            let appState = AppState()
            appState.settings.visibility.showOnHover = !Defaults.DefaultValue.showOnHover
            appState.settings.visibility.tooltipDelay = 2.5
            appState.settings.displaySettings.confirmSpacingRelaunch = false

            let id = try manager.saveProfile(name: "Work", from: appState)

            #expect(manager.profiles.map(\.name) == ["Work"])
            #expect(try Self.manifest(in: tmp).map(\.id) == [id])
            let saved = try manager.loadProfile(id: id)
            #expect(saved.name == "Work")
            #expect(saved.generalSettings.showOnHover == !Defaults.DefaultValue.showOnHover)
            #expect(saved.advancedSettings.tooltipDelay == 2.5)
            #expect(saved.confirmSpacingRelaunch == false)
        }
    }

    @Test("Deleting removes the file and the manifest entry")
    func deleteProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B"]) { manager, tmp in
            let first = try #require(manager.profiles.first)
            let snapshot = try ProfileDeletion.snapshotForUndo { try manager.loadProfile(id: first.id) }
            #expect(snapshot?.id == first.id)
            #expect(snapshot?.name == "A")
            try manager.deleteProfile(id: first.id)
            #expect(manager.profiles.map(\.name) == ["B"])
            #expect(!Self.fileExists(first.id, in: tmp))
            #expect(try Self.manifest(in: tmp).map(\.name) == ["B"])
        }
    }

    /// A missing listed file must not make its stale manifest entry impossible to remove.
    @Test("Deleting a listed profile whose file is gone removes its manifest entry")
    func deleteMissingProfileFile() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B"]) { manager, tmp in
            let first = try #require(manager.profiles.first)
            try FileManager.default.removeItem(at: tmp.appendingPathComponent("\(first.id.uuidString).json"))

            let snapshot = try ProfileDeletion.snapshotForUndo { try manager.loadProfile(id: first.id) }
            try manager.deleteProfile(id: first.id)

            #expect(snapshot == nil)
            #expect(manager.profiles.map(\.name) == ["B"])
            #expect(try Self.manifest(in: tmp).map(\.name) == ["B"])
            #expect(ProfileManager(profilesDirectory: tmp).profiles.map(\.name) == ["B"])
        }
    }

    /// Only missing files are ignored; invalid saved content must remain available for recovery.
    @Test("Preparing deletion of an invalid profile throws and keeps its file and manifest")
    func deleteInvalidProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, tmp in
            let first = try #require(manager.profiles.first)
            let file = tmp.appendingPathComponent("\(first.id.uuidString).json")
            let invalidContent = Data("invalid profile".utf8)
            try invalidContent.write(to: file)

            #expect(throws: (any Error).self) {
                try ProfileDeletion.snapshotForUndo { try manager.loadProfile(id: first.id) }
            }

            #expect(try Data(contentsOf: file) == invalidContent)
            #expect(manager.profiles.map(\.id) == [first.id])
            #expect(try Self.manifest(in: tmp).map(\.id) == [first.id])
        }
    }

    /// An unknown identifier must not alter any listed profile.
    @Test("Deleting an unknown profile throws and keeps the manifest")
    func deleteUnknownProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            #expect(throws: (any Error).self) {
                try manager.deleteProfile(id: UUID())
            }
            #expect(manager.profiles.count == 1)
        }
    }

    @Test("Renaming or duplicating an older profile keeps it not storing the Always Hidden switch")
    func rewritesKeepAnOldProfileNotStoringTheSwitch() throws {
        try ProfileTestDirectory.withManager(seeding: ["Old"]) { manager, tmp in
            let meta = try #require(manager.profiles.first)
            #expect(try !manager.loadProfile(id: meta.id).storesAlwaysHiddenSection, "the seed is an older file")

            try manager.renameProfile(id: meta.id, to: "Renamed")
            #expect(try !manager.loadProfile(id: meta.id).storesAlwaysHiddenSection)

            try manager.duplicateProfile(id: meta.id, newName: "Copy")
            let copyID = try #require(manager.profiles.last { $0.name == "Copy" }?.id)
            #expect(try !manager.loadProfile(id: copyID).storesAlwaysHiddenSection)
        }
    }

    @Test("Renaming changes the file and the manifest but keeps the identity")
    func renameProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["Old"]) { manager, tmp in
            let meta = try #require(manager.profiles.first)
            try manager.renameProfile(id: meta.id, to: "New")
            #expect(manager.profiles.first?.name == "New")
            #expect(manager.profiles.first?.id == meta.id)
            #expect(try manager.loadProfile(id: meta.id).name == "New")
            #expect(try Self.manifest(in: tmp).first?.name == "New")
            #expect(try #require(manager.profiles.first).modifiedAt >= meta.modifiedAt)
        }
    }

    @Test("Duplicating makes a new identity with the same content and layout switches")
    func duplicateProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["Source"]) { manager, tmp in
            let source = try #require(manager.profiles.first)
            manager.setLayoutBehavior(keepsChanges: false, reappliesAtLaunch: true, forProfileID: source.id)
            var profile = try manager.loadProfile(id: source.id)
            profile.hotkeys = ["toggleHidden": Data([1, 2, 3])]
            try manager.replaceProfile(profile)

            try manager.duplicateProfile(id: source.id, newName: "Copy")

            #expect(manager.profiles.count == 2)
            let copy = try #require(manager.profiles.last)
            #expect(copy.name == "Copy")
            #expect(copy.id != source.id)
            #expect(copy.keepsLayoutChanges == false)
            #expect(copy.reappliesAtLaunch == true)
            #expect(try manager.loadProfile(id: copy.id).hotkeys == ["toggleHidden": Data([1, 2, 3])])
            #expect(Self.fileExists(copy.id, in: tmp))
        }
    }

    @Test("Exporting one profile writes a bundle carrying its associations")
    func exportProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["Desk"]) { manager, tmp in
            let meta = try #require(manager.profiles.first)
            manager.setAssociatedDisplay(uuid: "DISPLAY-1", displayName: "Studio", forProfileID: meta.id)
            manager.setAssociatedSpace(key: "space-1", spaceName: "Desktop 1", forProfileID: meta.id)
            manager.setLayoutBehavior(keepsChanges: true, forProfileID: meta.id)
            let url = tmp.appendingPathComponent("export.json")

            try manager.exportProfile(id: meta.id, to: url)

            let bundle = try Self.decoder.decode(ProfileExportBundle.self, from: Data(contentsOf: url))
            let entry = try #require(bundle.entries.first)
            #expect(bundle.entries.count == 1)
            #expect(entry.profile.id == meta.id)
            #expect(entry.associatedDisplayUUID == "DISPLAY-1")
            #expect(entry.associatedDisplayName == "Studio")
            #expect(entry.associatedSpaceKey == "space-1")
            #expect(entry.associatedSpaceName == "Desktop 1")
            #expect(entry.keepsLayoutChanges == true)
            #expect(entry.reappliesAtLaunch == nil)
        }
    }

    @Test("Exporting every profile lists them all and skips ones whose file is gone")
    func exportAllProfiles() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B", "C"]) { manager, tmp in
            let gone = manager.profiles[1].id
            try FileManager.default.removeItem(at: tmp.appendingPathComponent("\(gone.uuidString).json"))

            let json = try #require(manager.exportAllProfiles().json)
            let bundle = try Self.decoder.decode(ProfileExportBundle.self, from: Data(json.utf8))
            #expect(bundle.entries.map(\.profile.name) == ["A", "C"])
            #expect(bundle.version == 1)
        }
    }

    @Test("An exported profile imports back as a new identity with its display")
    func exportThenImport() throws {
        try ProfileTestDirectory.withManager(seeding: ["Travel"]) { manager, tmp in
            let meta = try #require(manager.profiles.first)
            manager.setAssociatedDisplay(uuid: "DISPLAY-2", displayName: "Laptop", forProfileID: meta.id)
            let url = tmp.appendingPathComponent("travel.json")
            try manager.exportProfile(id: meta.id, to: url)

            try manager.importProfile(from: url)

            #expect(manager.profiles.count == 2)
            let imported = try #require(manager.profiles.last)
            #expect(imported.id != meta.id)
            #expect(imported.name == "Travel")
            #expect(imported.associatedDisplayUUID == "DISPLAY-2", "the import takes the display")
            #expect(manager.profiles.first?.associatedDisplayUUID == nil, "the original gives it up")
            #expect(try Self.manifest(in: tmp).count == 2)
        }
    }

    /// Undo restores the shortcut saved before deletion, unless another profile has claimed it.
    @Test("Restoring a deleted profile preserves its shortcut without stealing one", arguments: [false, true])
    func undoRestoresApplyShortcut(claimed: Bool) throws {
        try ProfileTestDirectory.withManager(seeding: ["Deleted", "Other"]) { manager, _ in
            let deleted = manager.profiles[0].id
            let other = manager.profiles[1].id
            let combination = KeyCombination(key: .a, modifiers: [.command, .option])
            let shortcut = try JSONEncoder().encode(combination)
            let store = HotkeyBindingStore.profiles
            store.setRawBindings([deleted.uuidString: shortcut])
            let restore = try ProfileUndoStep.delete(id: deleted).apply(to: manager)
            // Live hotkey rebuilding drops deleted IDs. Model that cleanup without registering global shortcuts.
            store.setRawBindings(claimed ? [other.uuidString: shortcut] : [:])

            let redo = try restore.apply(to: manager)

            #expect(ProfileApplyShortcuts().shortcut(for: deleted) == (claimed ? nil : shortcut))
            #expect(ProfileApplyShortcuts().shortcut(for: other) == (claimed ? shortcut : nil))
            #expect(manager.profiles.contains { $0.id == deleted })
            let restoreAgain = try redo.apply(to: manager)
            store.setRawBindings([:])
            _ = try restoreAgain.apply(to: manager)
            #expect(ProfileApplyShortcuts().shortcut(for: deleted) == shortcut)
            #expect(try HotkeyBindingStore.combination(from: shortcut) == combination)
        }
    }

    /// Redo captures a newly assigned shortcut rather than reverting to the original snapshot.
    @Test("Profile deletion redo prefers the current apply shortcut")
    func redoPreservesUpdatedApplyShortcut() throws {
        try ProfileTestDirectory.withManager(seeding: ["Deleted"]) { manager, _ in
            let id = manager.profiles[0].id
            let original = try JSONEncoder().encode(KeyCombination(key: .a, modifiers: [.command, .option]))
            let updated = try JSONEncoder().encode(KeyCombination(key: .b, modifiers: [.command, .option]))
            let store = HotkeyBindingStore.profiles
            store.setRawBindings([id.uuidString: original])
            let restore = try ProfileUndoStep.delete(id: id).apply(to: manager)
            store.setRawBindings([:])
            let redo = try restore.apply(to: manager)
            store.setRawBindings([id.uuidString: updated])

            let restoreAgain = try redo.apply(to: manager)
            store.setRawBindings([:])
            _ = try restoreAgain.apply(to: manager)

            #expect(ProfileApplyShortcuts().shortcut(for: id) == updated)
        }
    }

    @Test("A shortcut cleared after undoing a deletion stays cleared through redo and undo")
    func clearedApplyShortcutStaysCleared() throws {
        try ProfileTestDirectory.withManager(seeding: ["Deleted"]) { manager, _ in
            let id = manager.profiles[0].id
            let shortcut = try JSONEncoder().encode(KeyCombination(key: .a, modifiers: [.command, .option]))
            let store = HotkeyBindingStore.profiles
            store.setRawBindings([id.uuidString: shortcut])
            let restore = try ProfileUndoStep.delete(id: id).apply(to: manager)
            store.setRawBindings([:])
            let redo = try restore.apply(to: manager)
            store.setRawBindings([:])

            let restoreAgain = try redo.apply(to: manager)
            _ = try restoreAgain.apply(to: manager)

            #expect(ProfileApplyShortcuts().shortcut(for: id) == nil)
        }
    }

    /// Rename and saved-content undo preserve their inverse operations across repeated edits.
    @Test("Profile undo round-trips renaming and replacing saved content")
    func undoRenameAndReplace() throws {
        try ProfileTestDirectory.withManager(seeding: ["Original"]) { manager, _ in
            let id = manager.profiles[0].id
            let undoRename = try ProfileUndoStep.rename(id: id, to: "Renamed").apply(to: manager)
            #expect(manager.profiles[0].name == "Renamed")
            _ = try undoRename.apply(to: manager)
            #expect(manager.profiles[0].name == "Original")
            let original = try manager.loadProfile(id: id)
            var updated = original
            updated.generalSettings.showOnHover.toggle()
            let undoReplace = try ProfileUndoStep.replace([updated]).apply(to: manager)
            #expect(try manager.loadProfile(id: id).generalSettings.showOnHover == updated.generalSettings.showOnHover)
            _ = try undoReplace.apply(to: manager)
            #expect(try manager.loadProfile(id: id).generalSettings.showOnHover == original.generalSettings.showOnHover)
        }
    }

    @Test("Undoing and redoing a layout save of the active profile hands New Items placement that saved order")
    func undoLayoutSaveRearmsActiveLayout() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            let id = manager.profiles[0].id
            var original = try manager.loadProfile(id: id)
            original.menuBarLayout.itemOrder = ["visible": ["test.first", "test.second"]]
            try manager.replaceProfile(original)
            let appState = AppState()
            manager.appState = appState
            manager.activeProfileID = id

            let saved = try ProfilePagePerformer(profileManager: manager, appState: appState).perform(.update(id: id, scope: .layoutOnly))
            let savedOrder = try #require(appState.itemManager.activeProfileLayout?.itemOrder)
            try #require(savedOrder != original.menuBarLayout.itemOrder)

            let redo = try #require(saved.undo).apply(to: manager)
            #expect(appState.itemManager.activeProfileLayout?.itemOrder == original.menuBarLayout.itemOrder)

            _ = try redo.apply(to: manager)
            #expect(appState.itemManager.activeProfileLayout?.itemOrder == savedOrder)
        }
    }

    @Test("Restoring a deleted profile puts it back at its old place and reclaims its display")
    func restoreProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B", "C"]) { manager, _ in
            var removed = manager.profiles[1]
            let profile = try manager.loadProfile(id: removed.id)
            try manager.deleteProfile(id: removed.id)
            manager.setAssociatedDisplay(uuid: "D", displayName: "Display", forProfileID: manager.profiles[0].id)
            manager.setAssociatedSpace(key: "S", spaceName: "Space", forProfileID: manager.profiles[1].id)
            removed.associatedDisplayUUID = "D"
            removed.associatedSpaceKey = "S"

            try manager.restoreProfile(profile, metadata: removed, at: 1, wasActive: true)

            #expect(manager.profiles.map(\.name) == ["A", "B", "C"])
            #expect(manager.profiles[0].associatedDisplayUUID == nil)
            #expect(manager.profiles[2].associatedSpaceKey == nil)
            #expect(manager.profiles[1].associatedDisplayUUID == "D")
            #expect(manager.activeProfileID == removed.id)
        }
    }

    @Test("Undoing duplication clears a copy that became active after it was created")
    func undoActiveDuplicate() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            let original = try #require(manager.profiles.first)
            try manager.duplicateProfile(id: original.id, newName: "Copy")
            let copy = try #require(manager.profiles.last)
            manager.activeProfileID = copy.id
            let appState = AppState()
            manager.appState = appState
            appState.itemManager.rearmActiveProfileLayout(
                pinnedHidden: [], pinnedAlwaysHidden: [], sectionOrder: [:], itemSectionMap: [:], itemOrder: [:]
            )
            #expect(appState.itemManager.activeProfileLayout != nil)

            let restore = try ProfileUndoStep.delete(id: copy.id).apply(to: manager)

            #expect(manager.activeProfileID == nil)
            #expect(appState.itemManager.activeProfileLayout == nil)
            #expect(manager.profiles.map(\.id) == [original.id])
            _ = try restore.apply(to: manager)
            #expect(manager.activeProfileID == copy.id)
        }
    }

    @Test("Undoing Create Profile makes the earlier profile active again, after a redo too, or none once it is deleted")
    func undoCreateRestoresActive() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B"]) { manager, _ in
            let (previous, created) = (manager.profiles[0].id, manager.profiles[1].id)
            manager.activeProfileID = created
            let appState = AppState()
            manager.appState = appState
            appState.itemManager.rearmActiveProfileLayout(
                pinnedHidden: [], pinnedAlwaysHidden: [], sectionOrder: [:], itemSectionMap: [:], itemOrder: [:]
            )

            var step = ProfileUndoStep.delete(id: created, previousActiveID: previous)
            step = try step.apply(to: manager)
            #expect(manager.activeProfileID == previous)
            #expect(appState.itemManager.activeProfileLayout != nil, "the earlier profile's layout stays held")

            step = try step.apply(to: manager)
            #expect(manager.activeProfileID == created, "redo")
            step = try step.apply(to: manager)
            #expect(manager.activeProfileID == previous, "undo after a redo")

            step = try step.apply(to: manager)
            try manager.deleteProfile(id: previous)
            _ = try step.apply(to: manager)
            #expect(manager.activeProfileID == nil, "the earlier profile is gone")
            #expect(appState.itemManager.activeProfileLayout == nil)
        }
    }

    @Test("Undoing creation keeps a different profile active")
    func undoCreationPreservesCurrentProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["Created", "Current"]) { manager, _ in
            let created = manager.profiles[0].id
            let current = manager.profiles[1].id
            manager.activeProfileID = current

            let restore = try ProfileUndoStep.delete(id: created).apply(to: manager)

            #expect(manager.activeProfileID == current)
            #expect(manager.profiles.map(\.id) == [current])
            _ = try restore.apply(to: manager)
            #expect(manager.activeProfileID == current)
        }
    }

    @Test("Redoing deletion checks the active profile again")
    func redoDeletionPreservesLaterProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B"]) { manager, _ in
            let first = manager.profiles[0].id
            let second = manager.profiles[1].id
            manager.activeProfileID = first
            let restore = try ProfileUndoStep.delete(id: first).apply(to: manager)
            let redo = try restore.apply(to: manager)
            #expect(manager.activeProfileID == first)
            manager.activeProfileID = second

            _ = try redo.apply(to: manager)

            #expect(manager.activeProfileID == second)
            #expect(manager.profiles.map(\.id) == [second])
        }
    }

    @Test("Restoring a profile that is still listed replaces its entry and clamps the index")
    func restoreExistingProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            var meta = try #require(manager.profiles.first)
            let profile = try manager.loadProfile(id: meta.id)
            meta.name = "Renamed"
            try manager.restoreProfile(profile, metadata: meta, at: 99, wasActive: false)
            #expect(manager.profiles.map(\.name) == ["Renamed"])
            #expect(manager.activeProfileID == nil)
        }
    }

    @Test("Spacing broadcasts reach every profile, seeding missing displays from the template")
    func broadcastSpacing() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B"]) { manager, _ in
            var first = try manager.loadProfile(id: manager.profiles[0].id)
            first.displayConfigurations["DISPLAY"] = DisplayThawBarConfiguration.defaultConfiguration.withUseThawBar(true)
            try manager.replaceProfile(first)
            var second = try manager.loadProfile(id: manager.profiles[1].id)
            second.globalDisplayConfiguration = DisplayThawBarConfiguration.defaultConfiguration.withGridColumns(8)
            try manager.replaceProfile(second)

            try manager.updateAllProfilesItemSpacingOffset(displayUUID: "DISPLAY", offset: 4)

            let a = try manager.loadProfile(id: manager.profiles[0].id)
            let b = try manager.loadProfile(id: manager.profiles[1].id)
            #expect(a.displayConfigurations["DISPLAY"]?.itemSpacingOffset == 4)
            #expect(a.displayConfigurations["DISPLAY"]?.useThawBar == true, "the existing entry keeps its other values")
            #expect(b.displayConfigurations["DISPLAY"]?.itemSpacingOffset == 4)
            #expect(b.displayConfigurations["DISPLAY"]?.gridColumns == 8, "a missing entry starts from the profile's own template")
        }
    }

    @Test("Global broadcasts set the template and, when asked, every display entry")
    func broadcastGlobal() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            let id = manager.profiles[0].id
            var profile = try manager.loadProfile(id: id)
            profile.displayConfigurations = ["X": .defaultConfiguration]
            try manager.replaceProfile(profile)
            let config = DisplayThawBarConfiguration.defaultConfiguration.withGridColumns(7)

            try manager.updateAllProfilesGlobalConfiguration(config, propagateToDisplays: false)
            #expect(try manager.loadProfile(id: id).globalDisplayConfiguration == config)
            #expect(try manager.loadProfile(id: id).displayConfigurations["X"] == .defaultConfiguration)

            try manager.updateAllProfilesGlobalConfiguration(config, propagateToDisplays: true)
            #expect(try manager.loadProfile(id: id).displayConfigurations["X"] == config)
        }
    }

    /// Each time the list is published, every profile shortcut is rebuilt.
    @Test("An update across every profile publishes the profile list once")
    func bulkUpdatesPublishOnce() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B", "C"]) { manager, _ in
            let appState = AppState()
            manager.appState = appState
            let published = ObservedChangeCount()
            published.watch { _ = manager.profiles }

            _ = try ProfilePagePerformer(profileManager: manager, appState: appState).perform(.updateSettingsInEveryProfile)
            #expect(published.count == 1)

            try manager.updateAllProfilesItemSpacingOffset(displayUUID: "DISPLAY", offset: 4)
            #expect(published.count == 2)
        }
    }

    @Test("A profile that could not be saved in an update across every profile is left out of its undo")
    func bulkUpdateUndoSkipsUnsavedProfiles() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B"]) { manager, _ in
            let locked = manager.profileURL(for: manager.profiles[0].id).path
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: locked)
            defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: locked) }

            let result = manager.updateConfigurationInEveryProfile(from: AppState())
            #expect(result.failed == 1)
            #expect(result.previous.map(\.id) == [manager.profiles[1].id])
        }
    }

    @Test("Layout behavior changes only the switches it is given and ignores unknown profiles")
    func layoutBehavior() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, tmp in
            let id = manager.profiles[0].id
            #expect(manager.profiles[0].keepsLayoutChanges)
            #expect(!manager.profiles[0].reappliesAtLaunch)
            manager.setLayoutBehavior(reappliesAtLaunch: true, forProfileID: id)
            #expect(manager.profiles[0].keepsLayoutChangesSetting == nil)
            #expect(manager.profiles[0].reappliesAtLaunch)
            manager.setLayoutBehavior(keepsChanges: false, forProfileID: UUID())
            #expect(manager.profiles[0].keepsLayoutChanges)
            let stored = try Self.manifest(in: tmp)
            #expect(stored.first?.reappliesAtLaunchSetting == true)
        }
    }

    @Test("A Space key finds the profile that owns it")
    func profileForSpace() throws {
        try ProfileTestDirectory.withManager(seeding: ["A", "B"]) { manager, _ in
            manager.setAssociatedSpace(key: "k", spaceName: nil, forProfileID: manager.profiles[1].id)
            #expect(manager.profile(forSpaceKey: "k")?.name == "B")
            #expect(manager.profile(forSpaceKey: "other") == nil)
        }
    }

    @Test("Updating configuration only rewrites settings and keeps the layout")
    func updateConfigurationOnly() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            let id = manager.profiles[0].id
            var profile = try manager.loadProfile(id: id)
            profile.menuBarLayout.customNames = ["com.example:item": "Example"]
            let automation = ProfileAutomation(preHook: HookScript(path: "/test/pre.sh", timeoutSeconds: 12))
            profile.automation = automation
            try manager.replaceProfile(profile)
            let appState = AppState()
            appState.settings.visibility.showOnHoverDelay = 1.75
            appState.settings.displaySettings.unconfirmedSpacingProfileScope = .allProfiles

            try manager.updateProfile(id: id, scope: .configurationOnly, appState: appState)

            let updated = try manager.loadProfile(id: id)
            #expect(updated.advancedSettings.showOnHoverDelay == 1.75)
            #expect(updated.unconfirmedSpacingProfileScope == .allProfiles)
            #expect(updated.menuBarLayout.customNames == ["com.example:item": "Example"])
            #expect(updated.automation == automation)
        }
    }

    /// Full captures must retain profile-specific automation, including disabled hooks.
    @Test("Updating everything preserves identity and hooks without leaving a temporary profile", arguments: [false, true])
    func updateAll(hasHooks: Bool) throws {
        let automation = hasHooks ? ProfileAutomation(
            preHook: HookScript(path: "/test/pre.scpt", timeoutSeconds: 23, isEnabled: false),
            postHook: HookScript(path: "/test/post.sh", timeoutSeconds: 47)
        ) : nil
        try ProfileTestDirectory.withManager(seeding: ["Keep"]) { manager, tmp in
            let meta = manager.profiles[0]
            var original = try manager.loadProfile(id: meta.id)
            original.automation = automation
            try manager.replaceProfile(original)
            let appState = AppState()
            appState.settings.visibility.autoRehide = !Defaults.DefaultValue.autoRehide

            try manager.updateProfile(id: meta.id, scope: .all, appState: appState)

            #expect(manager.profiles.map(\.id) == [meta.id])
            #expect(manager.profiles[0].name == "Keep")
            let updated = try manager.loadProfile(id: meta.id)
            #expect(updated.name == "Keep")
            #expect(updated.createdAt == meta.createdAt)
            #expect(updated.automation == automation)
            #expect(try ProfileManager(profilesDirectory: tmp).loadProfile(id: meta.id).automation == automation)
            #expect(updated.generalSettings.autoRehide == !Defaults.DefaultValue.autoRehide)
            let files = try FileManager.default.contentsOfDirectory(atPath: tmp.path).filter { $0.hasSuffix(".json") }
            #expect(files.count == 2, "the profile and the manifest, no leftover temporary file")
        }
    }

    /// An unreadable original must fail before creating a temporary capture or replacing its file.
    @Test("Updating an unreadable profile preserves its file and manifest")
    func updateUnreadableProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["Keep"]) { manager, tmp in
            let id = manager.profiles[0].id
            let url = tmp.appendingPathComponent("\(id.uuidString).json")
            let invalidContent = Data("invalid profile".utf8)
            try invalidContent.write(to: url)
            let manifestURL = tmp.appendingPathComponent("profiles.json")
            let manifest = try Data(contentsOf: manifestURL)

            #expect(throws: DecodingError.self) {
                try manager.updateProfile(id: id, scope: .all, appState: AppState())
            }

            #expect(try Data(contentsOf: url) == invalidContent)
            #expect(try Data(contentsOf: manifestURL) == manifest)
            #expect(manager.profiles.map(\.id) == [id])
            #expect(try FileManager.default.contentsOfDirectory(atPath: tmp.path).count == 2)
        }
    }

    @Test("Updating a profile that is not listed does nothing")
    func updateUnknown() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            try manager.updateProfileWithCurrentState(id: UUID(), appState: AppState())
            #expect(manager.profiles.map(\.name) == ["A"])
        }
    }

    @Test("Updating only the layout keeps the profile's groups unless fresh ones are given")
    func updateLayoutOnly() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            let id = manager.profiles[0].id
            let groups = MenuBarItemGroupSet(suppressedAutomaticNamespaces: ["com.example"])
            var profile = try manager.loadProfile(id: id)
            profile.menuBarLayout.itemGroups = groups
            try manager.replaceProfile(profile)
            let appState = AppState()
            try #require(appState.itemGroupManager.snapshot() != groups)

            try manager.updateProfileLayout(id: id, itemManager: appState.itemManager)
            #expect(try manager.loadProfile(id: id).menuBarLayout.itemGroups == groups)

            try manager.updateProfile(id: id, scope: .layoutOnly, appState: appState)
            let updated = try manager.loadProfile(id: id)
            #expect(updated.menuBarLayout.itemGroups == appState.itemGroupManager.snapshot())
            #expect(updated.menuBarLayout.newItemsPlacement == appState.itemManager.newItemsPlacement)
        }
    }

    @Test("Only fresh layout updates to the active profile rearm the live layout")
    func rearmRule() {
        let id = UUID()
        #expect(ProfileManager.shouldRearmActiveLayout(updatedID: id, activeID: id, scope: .all))
        #expect(ProfileManager.shouldRearmActiveLayout(updatedID: id, activeID: id, scope: .layoutOnly))
        #expect(!ProfileManager.shouldRearmActiveLayout(updatedID: id, activeID: id, scope: .configurationOnly))
        #expect(!ProfileManager.shouldRearmActiveLayout(updatedID: id, activeID: UUID(), scope: .all))
        #expect(!ProfileManager.shouldRearmActiveLayout(updatedID: id, activeID: nil, scope: .layoutOnly))
    }

    @Test("The current layout snapshot carries the item manager's placement")
    func currentLayoutSnapshot() throws {
        try ProfileTestDirectory.withManager(seeding: []) { _, _ in
            let appState = AppState()
            Defaults.set(["com.example:item": "Example"], forKey: .menuBarItemCustomNames)
            Defaults.set(["com.example:item": Data([7])], forKey: .menuBarItemHotkeys)
            let snapshot = ProfileLiveState.currentLayoutSnapshot(from: appState)
            #expect(snapshot.customNames == ["com.example:item": "Example"])
            #expect(snapshot.itemHotkeys == ["com.example:item": Data([7])])
            #expect(snapshot.newItemsPlacement == appState.itemManager.newItemsPlacement)
            #expect(snapshot.itemGroups == appState.itemGroupManager.snapshot())
            for (section, uids) in snapshot.itemOrder ?? [:] {
                for uid in uids {
                    #expect(snapshot.itemSectionMap?[uid] == section)
                }
            }
        }
    }

    @Test("Reapplying with no app state or no active profile does nothing")
    func reapplyWithoutState() throws {
        try ProfileTestDirectory.withManager(seeding: ["A"]) { manager, _ in
            manager.activeProfileID = manager.profiles[0].id
            manager.reapplyActiveProfile()
            #expect(manager.layoutTask == nil, "no app state")

            let appState = AppState()
            manager.appState = appState
            manager.activeProfileID = nil
            manager.reapplyActiveProfile()
            #expect(manager.layoutTask == nil, "no active profile")
        }
    }

    @Test("A Focus Filter request for the active profile only marks the filter active")
    func focusFilterForActiveProfile() async throws {
        let tmp = try ProfileTestDirectory.make(seeding: ["A"])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let manager = ProfileManager(profilesDirectory: tmp)
        let id = try #require(manager.profiles.first?.id)
        manager.activeProfileID = id

        await manager.applyFocusFilterProfile(requested: nil)
        #expect(!manager.focusFilterActive)
        await manager.applyFocusFilterProfile(requested: "not a uuid")
        #expect(!manager.focusFilterActive)
        await manager.applyFocusFilterProfile(requested: id.uuidString)
        #expect(manager.focusFilterActive)
        #expect(manager.layoutTask == nil)
    }

    @Test("A Focus Filter request for another profile does nothing without app state")
    func focusFilterWithoutAppState() async throws {
        let tmp = try ProfileTestDirectory.make(seeding: ["A"])
        defer { try? FileManager.default.removeItem(at: tmp) }
        let manager = ProfileManager(profilesDirectory: tmp)
        let id = try #require(manager.profiles.first?.id)
        await manager.applyFocusFilterProfile(requested: id.uuidString)
        #expect(manager.activeProfileID == nil)
        #expect(!manager.focusFilterActive)
    }
}

/// Counts every change to what `read` reads, watching again after each one.
@MainActor
private final class ObservedChangeCount {
    private(set) var count = 0

    func watch(_ read: @escaping @MainActor () -> Void) {
        withObservationTracking(read) {
            MainActor.assumeIsolated {
                self.count += 1
                self.watch(read)
            }
        }
    }
}
