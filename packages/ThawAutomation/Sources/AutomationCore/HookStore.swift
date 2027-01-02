//
//  HookStore.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation
import ThawModuleKit

/// Keeps the module's scripts in its own defaults, and takes over the
/// scripts Thaw stored before they moved into the module.
@MainActor
@Observable
public final class HookStore {
    /// The keys Thaw stored its global scripts under.
    public static let thawGlobalPreKey = "GlobalPreProfileHook"
    public static let thawGlobalPostKey = "GlobalPostProfileHook"

    private enum Key {
        static let configuration = SavedScripts.configurationKey
        // Earlier versions marked both scripts imported together.
        static let importedGlobals = "ImportedThawGlobalHooks"
        static let importedPre = "ImportedThawGlobalPreHook"
        static let importedPost = "ImportedThawGlobalPostHook"
        static let knownProfiles = SavedScripts.knownProfilesKey
    }

    public private(set) var configuration: HookConfiguration

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        configuration = defaults.data(forKey: Key.configuration)
            .flatMap { try? JSONDecoder().decode(HookConfiguration.self, from: $0) } ?? HookConfiguration()
    }

    public func update(_ change: (inout HookConfiguration) -> Void) {
        let pre = configuration.globalPreHook
        let post = configuration.globalPostHook
        change(&configuration)
        if let data = try? JSONEncoder().encode(configuration) {
            defaults.set(data, forKey: Key.configuration)
            // A local edit, including removal, settles that script just like an import.
            if configuration.globalPreHook != pre {
                defaults.set(true, forKey: Key.importedPre)
            }
            if configuration.globalPostHook != post {
                defaults.set(true, forKey: Key.importedPost)
            }
        }
    }

    /// Takes each global script when it becomes readable, and the scripts of every
    /// profile the module hasn't seen before. A profile imported from a file
    /// later still brings its scripts, which Thaw already switched off.
    public func importFromThaw(hostDefaults: UserDefaults?, catalog: ProfileCatalog) {
        importFromThaw(hostDefaults: hostDefaults, catalog: catalog, profiles: catalog.profiles())
    }

    /// Imports profile hooks before returning the same profiles for editing.
    public func profilesForEditing(in catalog: ProfileCatalog) -> [ProfileSummary] {
        let profiles = catalog.profiles()
        importFromThaw(hostDefaults: nil, catalog: catalog, profiles: profiles)
        return profiles
    }

    private func importFromThaw(hostDefaults: UserDefaults?, catalog: ProfileCatalog, profiles: [ProfileSummary]) {
        let decoder = JSONDecoder()
        let host = defaults.bool(forKey: Key.importedGlobals) ? nil : hostDefaults
        func globalHook(_ key: String, unlessImported marker: String) -> HookScript? {
            guard let host, !defaults.bool(forKey: marker), let data = host.data(forKey: key) else { return nil }
            return try? decoder.decode(HookScript.self, from: data)
        }
        let pre = configuration.globalPreHook == nil ? globalHook(Self.thawGlobalPreKey, unlessImported: Key.importedPre) : nil
        let post = configuration.globalPostHook == nil ? globalHook(Self.thawGlobalPostKey, unlessImported: Key.importedPost) : nil
        var known = Set(defaults.stringArray(forKey: Key.knownProfiles) ?? [])
        let unseen = profiles.filter { !known.contains($0.id.uuidString) }
        guard pre != nil || post != nil || !unseen.isEmpty else { return }

        update { configuration in
            if let pre { configuration.globalPreHook = pre }
            if let post { configuration.globalPostHook = post }
            for profile in unseen {
                if let automation = catalog.automation(forProfileID: profile.id) {
                    configuration.profileHooks[profile.id] = automation
                }
            }
        }
        if !unseen.isEmpty {
            known.formUnion(unseen.map(\.id.uuidString))
            defaults.set(known.sorted(), forKey: Key.knownProfiles)
        }
    }
}
