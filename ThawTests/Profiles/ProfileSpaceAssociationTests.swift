//
//  ProfileSpaceAssociationTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// Pins the Space half of profile auto-switching: the manifest fields, the
/// one-profile-per-Space rule, the reverse lookup, and the export/import
/// round trip. The live switch itself needs a window server and an
/// AppState, so it is out of reach here; everything below runs against a
/// real ProfileManager pointed at a per-test temporary directory, so the
/// on-disk manifest is exercised for real and reloaded where it matters.
@MainActor
@Suite("Profile Space association", .serialized)
struct ProfileSpaceAssociationTests {
    /// A stale settings action must not take an association away from its current owner.
    @Test("An association aimed at a missing profile leaves existing assignments alone", arguments: [false, true])
    func missingTargetPreservesOwner(display: Bool) {
        var profiles = [ProfileMetadata(
            id: UUID(), name: "Owner", createdAt: .now, modifiedAt: .now,
            associatedDisplayUUID: "display", associatedDisplayName: "Display",
            associatedSpaceKey: "space", associatedSpaceName: "Space"
        )]
        let before = profiles
        if display {
            ProfileAssociations.assignDisplay("display", name: "Display", to: UUID(), in: &profiles)
        } else {
            ProfileAssociations.assignSpace("space", name: "Space", to: UUID(), in: &profiles)
        }
        #expect(profiles == before)
    }

    // MARK: Persistence

    @Test("A Space association persists in the manifest with its label")
    func spaceAssociationPersists() throws {
        try ProfileTestDirectory.withManager(seeding: ["Writing"]) { manager, tmp in
            let id = try #require(manager.profiles.first?.id)

            manager.setAssociatedSpace(key: "SPACE-UUID-A", spaceName: "Desktop 2", forProfileID: id)

            #expect(manager.profiles.first?.associatedSpaceKey == "SPACE-UUID-A")
            #expect(manager.profiles.first?.associatedSpaceName == "Desktop 2")

            let reloaded = ProfileManager(profilesDirectory: tmp)
            #expect(reloaded.profiles.first?.associatedSpaceKey == "SPACE-UUID-A")
            #expect(reloaded.profiles.first?.associatedSpaceName == "Desktop 2")
        }
    }

    @Test("Passing nil clears the Space association and its cached label")
    func spaceAssociationCanBeCleared() throws {
        try ProfileTestDirectory.withManager(seeding: ["Writing"]) { manager, tmp in
            let id = try #require(manager.profiles.first?.id)
            manager.setAssociatedSpace(key: "SPACE-UUID-A", spaceName: "Desktop 2", forProfileID: id)

            manager.setAssociatedSpace(key: nil, forProfileID: id)

            #expect(manager.profiles.first?.associatedSpaceKey == nil)
            #expect(manager.profiles.first?.associatedSpaceName == nil)

            let reloaded = ProfileManager(profilesDirectory: tmp)
            #expect(reloaded.profiles.first?.associatedSpaceKey == nil)
            #expect(reloaded.profiles.first?.associatedSpaceName == nil)
        }
    }

    @Test("A manifest written before Space associations existed still loads")
    func legacyManifestDecodes() throws {
        try ProfileTestDirectory.withManager(seeding: ["Legacy"]) { manager, _ in
            // The seeded manifest has metadata without the Space fields, which
            // is exactly what a pre-feature manifest looks like on disk.
            #expect(manager.profiles.count == 1)
            #expect(manager.profiles.first?.associatedSpaceKey == nil)
            #expect(manager.profiles.first?.associatedSpaceName == nil)
        }
    }

    // MARK: Uniqueness

    @Test("Assigning a Space to a second profile takes it from the first")
    func spaceAssociationIsUnique() throws {
        try ProfileTestDirectory.withManager(seeding: ["One", "Two"]) { manager, _ in
            let first = try #require(manager.profiles.first { $0.name == "One" }?.id)
            let second = try #require(manager.profiles.first { $0.name == "Two" }?.id)

            manager.setAssociatedSpace(key: "SPACE-UUID-A", spaceName: "Desktop 1", forProfileID: first)
            manager.setAssociatedSpace(key: "SPACE-UUID-A", spaceName: "Desktop 1", forProfileID: second)

            #expect(manager.profiles.first { $0.id == first }?.associatedSpaceKey == nil)
            #expect(manager.profiles.first { $0.id == first }?.associatedSpaceName == nil)
            #expect(manager.profiles.first { $0.id == second }?.associatedSpaceKey == "SPACE-UUID-A")
        }
    }

    @Test("Moving a profile to another Space leaves the old Space unassigned")
    func reassigningReleasesThePreviousSpace() throws {
        try ProfileTestDirectory.withManager(seeding: ["One"]) { manager, _ in
            let id = try #require(manager.profiles.first?.id)
            manager.setAssociatedSpace(key: "SPACE-UUID-A", forProfileID: id)

            manager.setAssociatedSpace(key: "SPACE-UUID-B", forProfileID: id)

            #expect(manager.profile(forSpaceKey: "SPACE-UUID-A") == nil)
            #expect(manager.profile(forSpaceKey: "SPACE-UUID-B")?.id == id)
        }
    }

    // MARK: Lookup

    @Test("A Space key resolves back to the profile that holds it")
    func spaceLookupFindsItsProfile() throws {
        try ProfileTestDirectory.withManager(seeding: ["One", "Two"]) { manager, _ in
            let second = try #require(manager.profiles.first { $0.name == "Two" }?.id)
            manager.setAssociatedSpace(key: "SPACE-UUID-A", forProfileID: second)

            #expect(manager.profile(forSpaceKey: "SPACE-UUID-A")?.id == second)
            #expect(manager.profile(forSpaceKey: "SPACE-UUID-B") == nil)
        }
    }

    @Test("Space and display associations are independent")
    func spaceAndDisplayAssociationsCoexist() throws {
        try ProfileTestDirectory.withManager(seeding: ["Desk"]) { manager, _ in
            let id = try #require(manager.profiles.first?.id)

            manager.setAssociatedDisplay(uuid: "UUID-A", forProfileID: id)
            manager.setAssociatedSpace(key: "SPACE-UUID-A", forProfileID: id)

            #expect(manager.profiles.first?.associatedDisplayUUID == "UUID-A")
            #expect(manager.profiles.first?.associatedSpaceKey == "SPACE-UUID-A")

            manager.setAssociatedSpace(key: nil, forProfileID: id)
            #expect(manager.profiles.first?.associatedDisplayUUID == "UUID-A")
            #expect(manager.profiles.first?.associatedSpaceKey == nil)

            manager.setAssociatedSpace(key: "SPACE-UUID-A", forProfileID: id)
            manager.setAssociatedDisplay(uuid: nil, forProfileID: id)
            #expect(manager.profiles.first?.associatedDisplayUUID == nil)
            #expect(manager.profiles.first?.associatedSpaceKey == "SPACE-UUID-A")
        }
    }

    // MARK: Export / import

    @Test("A Space association survives a single-profile export and import")
    func singleExportRoundTripsTheSpace() throws {
        try ProfileTestDirectory.withManager(seeding: ["Exported"]) { manager, tmp in
            let id = try #require(manager.profiles.first?.id)
            manager.setAssociatedSpace(key: "SPACE-UUID-A", spaceName: "Desktop 3", forProfileID: id)
            let file = tmp.appendingPathComponent("export.json")

            try manager.exportProfile(id: id, to: file)
            try manager.importProfile(from: file)

            // The import reconciles ownership through the setter, so the
            // freshly imported copy takes the Space from the original.
            #expect(manager.profiles.count == 2)
            let imported = try #require(manager.profiles.first { $0.id != id })
            #expect(imported.associatedSpaceKey == "SPACE-UUID-A")
            #expect(imported.associatedSpaceName == "Desktop 3")
            #expect(manager.profiles.first { $0.id == id }?.associatedSpaceKey == nil)
            #expect(manager.profile(forSpaceKey: "SPACE-UUID-A")?.id == imported.id)
        }
    }

    @Test("A bundle export carries every profile's Space association")
    func bundleExportRoundTripsTheSpaces() throws {
        try ProfileTestDirectory.withManager(seeding: ["One", "Two"]) { manager, tmp in
            let first = try #require(manager.profiles.first { $0.name == "One" }?.id)
            let second = try #require(manager.profiles.first { $0.name == "Two" }?.id)
            manager.setAssociatedSpace(key: "SPACE-UUID-A", spaceName: "Desktop 1", forProfileID: first)
            manager.setAssociatedSpace(key: "SPACE-UUID-B", spaceName: "Desktop 2", forProfileID: second)

            let json = try #require(manager.exportAllProfiles().json)
            let file = tmp.appendingPathComponent("bundle.json")
            try Data(json.utf8).write(to: file)

            let fresh = ProfileManager(profilesDirectory: tmp.appendingPathComponent("fresh", isDirectory: true))
            try fresh.importProfile(from: file)

            #expect(fresh.profiles.count == 2)
            #expect(fresh.profile(forSpaceKey: "SPACE-UUID-A")?.name == "One")
            #expect(fresh.profile(forSpaceKey: "SPACE-UUID-A")?.associatedSpaceName == "Desktop 1")
            #expect(fresh.profile(forSpaceKey: "SPACE-UUID-B")?.name == "Two")
            #expect(fresh.profile(forSpaceKey: "SPACE-UUID-B")?.associatedSpaceName == "Desktop 2")
        }
    }

    @Test("An export made before Space associations existed still imports")
    func legacyExportImports() throws {
        try ProfileTestDirectory.withManager(seeding: ["Exported"]) { manager, tmp in
            let id = try #require(manager.profiles.first?.id)
            let file = tmp.appendingPathComponent("legacy.json")
            try manager.exportProfile(id: id, to: file)

            // Strip the Space keys the way an older build's export lacks them.
            var object = try #require(
                JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
            )
            var entries = try #require(object["entries"] as? [[String: Any]])
            entries[0].removeValue(forKey: "associatedSpaceKey")
            entries[0].removeValue(forKey: "associatedSpaceName")
            object["entries"] = entries
            try JSONSerialization.data(withJSONObject: object).write(to: file)

            try manager.importProfile(from: file)

            #expect(manager.profiles.count == 2)
            #expect(manager.profiles.allSatisfy { $0.associatedSpaceKey == nil })
        }
    }
}
