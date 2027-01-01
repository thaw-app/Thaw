//
//  HookStoreTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AutomationCore
import Foundation
import Testing
import ThawModuleKit
import ThawModuleTestSupport

@MainActor
@Suite("Hook store")
struct HookStoreTests {
    private let work = UUID(uuid: (0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11))
    private let home = UUID(uuid: (0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22, 0x22))

    private let suites = ScratchSuites(prefix: "HookStoreTests")

    private func freshDefaults() -> UserDefaults {
        guard let defaults = suites.make() else { fatalError("Could not create a scratch defaults suite") }
        return defaults
    }

    /// A Thaw profiles folder with a manifest and one file per profile.
    private func profilesFolder(_ profiles: [(UUID, String, ProfileAutomation?)]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("thaw-profiles-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = profiles.map { ["id": $0.0.uuidString, "name": $0.1, "createdAt": "2026-01-01T00:00:00Z"] }
        try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appendingPathComponent("profiles.json"))
        for (id, name, automation) in profiles {
            var object: [String: Any] = ["id": id.uuidString, "name": name, "menuBarLayout": [String: Any]()]
            if let automation {
                object["automation"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(automation))
            }
            try JSONSerialization.data(withJSONObject: object).write(to: folder.appendingPathComponent("\(id.uuidString).json"))
        }
        return folder
    }

    @Test("The catalog lists Thaw's profiles by name and reads each one's hooks")
    func catalogReadsThawProfiles() throws {
        let hooks = ProfileAutomation(preHook: HookScript(path: "/tmp/pre.sh"))
        let catalog = try ProfileCatalog(directory: profilesFolder([(work, "Work", hooks), (home, "Home", nil)]))

        #expect(catalog.profiles() == [ProfileSummary(id: work, name: "Work"), ProfileSummary(id: home, name: "Home")])
        #expect(catalog.automation(forProfileID: work) == hooks)
        #expect(catalog.automation(forProfileID: home) == nil)
    }

    @Test("A missing profiles folder is an empty catalog")
    func missingFolderIsEmpty() {
        let catalog = ProfileCatalog(directory: URL(filePath: "/nonexistent/thaw-profiles"))
        #expect(catalog.profiles().isEmpty)
    }

    @Test("Saved hooks come back in a new store")
    func persists() {
        let defaults = freshDefaults()
        let store = HookStore(defaults: defaults)
        store.update { $0.globalPreHook = HookScript(path: "/tmp/pre.sh", timeoutSeconds: 30) }
        store.update { $0.profileHooks[work] = ProfileAutomation(postHook: HookScript(path: "/tmp/post.sh")) }

        let reloaded = HookStore(defaults: defaults)
        #expect(reloaded.configuration == store.configuration)
        #expect(reloaded.configuration.globalPreHook?.timeoutSeconds == 30)
    }

    @Test("The first run takes Thaw's global hooks and every profile's hooks")
    func importsFromThaw() throws {
        let host = freshDefaults()
        try host.set(JSONEncoder().encode(HookScript(path: "/tmp/global-pre.sh")), forKey: HookStore.thawGlobalPreKey)
        try host.set(JSONEncoder().encode(HookScript(path: "/tmp/global-post.sh", isEnabled: false)), forKey: HookStore.thawGlobalPostKey)
        let workHooks = ProfileAutomation(preHook: HookScript(path: "/tmp/work-pre.sh"))
        let catalog = try ProfileCatalog(directory: profilesFolder([(work, "Work", workHooks), (home, "Home", nil)]))
        let store = HookStore(defaults: freshDefaults())

        let importHooks: @MainActor (UserDefaults?, ProfileCatalog) -> Void = store.importFromThaw
        importHooks(host, catalog)

        #expect(store.configuration.globalPreHook == HookScript(path: "/tmp/global-pre.sh"))
        #expect(store.configuration.globalPostHook == HookScript(path: "/tmp/global-post.sh", isEnabled: false))
        #expect(store.configuration.profileHooks == [work: workHooks])
    }

    @Test("Global hooks import on the first launch that can read Thaw's settings")
    func waitsForHostDefaults() throws {
        let defaults = freshDefaults()
        let catalog = ProfileCatalog(directory: URL(filePath: "/nonexistent"))
        HookStore(defaults: defaults).importFromThaw(hostDefaults: nil, catalog: catalog)

        let host = freshDefaults()
        let hook = HookScript(path: "/tmp/global-post.sh")
        try host.set(JSONEncoder().encode(hook), forKey: HookStore.thawGlobalPostKey)
        let store = HookStore(defaults: defaults)
        store.importFromThaw(hostDefaults: host, catalog: catalog)

        #expect(store.configuration.globalPostHook == hook)
    }

    @Test("Removing a local script before import leaves the other script available")
    func respectsRemovalBeforeImport() throws {
        let defaults = freshDefaults()
        let catalog = ProfileCatalog(directory: URL(filePath: "/nonexistent"))
        let store = HookStore(defaults: defaults)
        store.importFromThaw(hostDefaults: nil, catalog: catalog)
        store.update { $0.globalPreHook = HookScript(path: "/tmp/local.sh") }
        store.update { $0.globalPreHook = nil }

        let host = freshDefaults()
        let hook = HookScript(path: "/tmp/old.sh")
        try host.set(JSONEncoder().encode(hook), forKey: HookStore.thawGlobalPreKey)
        try host.set(JSONEncoder().encode(hook), forKey: HookStore.thawGlobalPostKey)
        let reloaded = HookStore(defaults: defaults)
        reloaded.importFromThaw(hostDefaults: host, catalog: catalog)

        #expect(reloaded.configuration.globalPreHook == nil)
        #expect(reloaded.configuration.globalPostHook == hook)
    }

    @Test("Readable host defaults without new hooks do not rewrite saved settings")
    func skipsEmptyImport() throws {
        let defaults = freshDefaults()
        let host = freshDefaults()
        let catalog = ProfileCatalog(directory: URL(filePath: "/nonexistent"))
        let store = HookStore(defaults: defaults)
        store.importFromThaw(hostDefaults: host, catalog: catalog)
        #expect(defaults.data(forKey: SavedScripts.configurationKey) == nil)
        #expect(defaults.stringArray(forKey: SavedScripts.knownProfilesKey) == nil)

        let hook = HookScript(path: "/tmp/global.sh")
        try host.set(JSONEncoder().encode(hook), forKey: HookStore.thawGlobalPreKey)
        store.importFromThaw(hostDefaults: host, catalog: catalog)
        #expect(store.configuration.globalPreHook == hook)

        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let saved = try encoder.encode(store.configuration)
        defaults.set(saved, forKey: SavedScripts.configurationKey)
        store.importFromThaw(hostDefaults: host, catalog: catalog)
        #expect(defaults.data(forKey: SavedScripts.configurationKey) == saved)
        #expect(defaults.stringArray(forKey: SavedScripts.knownProfilesKey) == nil)
    }

    @Test("Missing and unreadable global scripts can arrive on separate launches")
    func retriesEachGlobalHook() throws {
        let defaults = freshDefaults()
        let host = freshDefaults()
        let catalog = ProfileCatalog(directory: URL(filePath: "/nonexistent"))
        HookStore(defaults: defaults).importFromThaw(hostDefaults: host, catalog: catalog)

        let hook = HookScript(path: "/tmp/global.sh")
        try host.set(JSONEncoder().encode(hook), forKey: HookStore.thawGlobalPreKey)
        host.set(Data("invalid".utf8), forKey: HookStore.thawGlobalPostKey)
        let store = HookStore(defaults: defaults)
        store.importFromThaw(hostDefaults: host, catalog: catalog)
        #expect(store.configuration.globalPreHook == hook)
        #expect(store.configuration.globalPostHook == nil)
        store.update { $0.globalPreHook = nil }

        try host.set(JSONEncoder().encode(hook), forKey: HookStore.thawGlobalPostKey)
        let reloaded = HookStore(defaults: defaults)
        reloaded.importFromThaw(hostDefaults: host, catalog: catalog)
        #expect(reloaded.configuration.globalPreHook == nil)
        #expect(reloaded.configuration.globalPostHook == hook)
    }

    @Test("A completed import from an earlier version still covers both scripts")
    func honorsPreviousImport() throws {
        let defaults = freshDefaults()
        defaults.set(true, forKey: "ImportedThawGlobalHooks")
        let host = freshDefaults()
        let data = try JSONEncoder().encode(HookScript(path: "/tmp/old.sh"))
        host.set(data, forKey: HookStore.thawGlobalPreKey)
        host.set(data, forKey: HookStore.thawGlobalPostKey)
        let store = HookStore(defaults: defaults)
        store.importFromThaw(hostDefaults: host, catalog: ProfileCatalog(directory: URL(filePath: "/nonexistent")))

        #expect(store.configuration == HookConfiguration())
    }

    @Test("Thaw's global hooks are taken once and never overwrite later edits")
    func importsGlobalsOnce() throws {
        let host = freshDefaults()
        try host.set(JSONEncoder().encode(HookScript(path: "/tmp/global-pre.sh")), forKey: HookStore.thawGlobalPreKey)
        let catalog = ProfileCatalog(directory: URL(filePath: "/nonexistent"))
        let store = HookStore(defaults: freshDefaults())
        store.importFromThaw(hostDefaults: host, catalog: catalog)
        store.update { $0.globalPreHook = nil }

        store.importFromThaw(hostDefaults: host, catalog: catalog)

        #expect(store.configuration.globalPreHook == nil)
    }

    @Test("The Scripts editor loads a new profile's hooks before an edit and its first switch")
    func editsBeforeFirstSwitch() throws {
        let store = HookStore(defaults: freshDefaults())
        let before = HookScript(path: "/tmp/before.sh", isEnabled: false)
        let after = HookScript(path: "/tmp/after.sh")
        let folder = try profilesFolder([(work, "Work", ProfileAutomation(preHook: before))])
        defer { try? FileManager.default.removeItem(at: folder) }
        let catalog = ProfileCatalog(directory: folder)
        store.importFromThaw(hostDefaults: nil, catalog: ProfileCatalog(directory: URL(filePath: "/nonexistent")))
        #expect(store.configuration.profileHooks[work] == nil)
        let profiles = store.profilesForEditing(in: catalog)
        let id = try #require(profiles.first?.id)
        #expect(store.configuration.profileHooks[id]?.preHook == before)

        store.update { $0.profileHooks[id, default: ProfileAutomation()].postHook = after }
        store.importFromThaw(hostDefaults: nil, catalog: catalog)

        #expect(store.configuration.profileHooks[id] == ProfileAutomation(preHook: before, postHook: after))
    }

    @Test("A profile's hooks are taken when the module first sees it, and not again")
    func importsEachProfileOnce() throws {
        let folder = try profilesFolder([(work, "Work", nil)])
        let catalog = ProfileCatalog(directory: folder)
        let store = HookStore(defaults: freshDefaults())
        store.importFromThaw(hostDefaults: nil, catalog: catalog)

        // A profile imported from a file later arrives with its hooks switched off.
        let imported = ProfileAutomation(preHook: HookScript(path: "/tmp/shared.sh", isEnabled: false))
        let later = try profilesFolder([(work, "Work", ProfileAutomation(preHook: HookScript(path: "/tmp/ignored.sh"))), (home, "Home", imported)])
        store.importFromThaw(hostDefaults: nil, catalog: ProfileCatalog(directory: later))

        #expect(store.configuration.profileHooks[home] == imported)
        #expect(store.configuration.profileHooks[work] == nil)
    }
}
