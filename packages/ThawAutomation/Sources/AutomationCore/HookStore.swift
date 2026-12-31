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
    /// Returns the same profiles for the Scripts window to display.
    @discardableResult
    public func importFromThaw(hostDefaults: UserDefaults?, catalog: ProfileCatalog) -> [ProfileSummary] {
        let decoder = JSONDecoder()
        func globalHook(_ key: String, unlessImported marker: String) -> HookScript? {
            guard !defaults.bool(forKey: marker) else { return nil }
            return hostDefaults?.data(forKey: key).flatMap { try? decoder.decode(HookScript.self, from: $0) }
        }
        let importsGlobals = hostDefaults != nil && !defaults.bool(forKey: Key.importedGlobals)
        var known = Set(defaults.stringArray(forKey: Key.knownProfiles) ?? [])
        let profiles = catalog.profiles()
        let unseen = profiles.filter { !known.contains($0.id.uuidString) }
        guard importsGlobals || !unseen.isEmpty else { return profiles }

        update { configuration in
            if importsGlobals {
                configuration.globalPreHook = configuration.globalPreHook ?? globalHook(Self.thawGlobalPreKey, unlessImported: Key.importedPre)
                configuration.globalPostHook = configuration.globalPostHook ?? globalHook(Self.thawGlobalPostKey, unlessImported: Key.importedPost)
            }
            for profile in unseen {
                if let automation = catalog.automation(forProfileID: profile.id) {
                    configuration.profileHooks[profile.id] = automation
                }
            }
        }
        known.formUnion(unseen.map(\.id.uuidString))
        defaults.set(known.sorted(), forKey: Key.knownProfiles)
        return profiles
    }
}
