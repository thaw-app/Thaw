//
//  SavedTriggers.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Where the Triggers module saves its rules, so Thaw can list what shows items on its own. Thaw
/// only reads them; the module owns and writes the rules.
public enum SavedTriggers {
    /// The key the module saves its rules under, in its own defaults.
    public static let rulesKey = "AppRunningTriggersV1"

    /// The Triggers module's bundle ID for a Thaw, as in com.example.Thaw.module.triggers, which is
    /// also its defaults domain and the sender of its thaw:// requests.
    public static func domain(hostBundleIdentifier: String) -> String {
        hostBundleIdentifier + ModuleLaunchEnvironment.moduleBundleSeparator + ModuleIdentifier.triggers.rawValue
    }

    /// A menu bar item a rule keeps shown, by its persistent identifier and the name the module shows.
    public struct Target: Decodable, Equatable, Sendable {
        public let id: String
        public let name: String

        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// One saved rule: while the app runs, the items it names stay shown.
    public struct Rule: Decodable, Equatable, Sendable {
        public let appName: String
        public let targets: [Target]
        public let isEnabled: Bool

        public init(appName: String, targets: [Target], isEnabled: Bool) {
            self.appName = appName
            self.targets = targets
            self.isEnabled = isEnabled
        }
    }

    /// What the module's defaults hold.
    public enum Reading: Equatable, Sendable {
        /// No rules saved yet.
        case none
        case rules([Rule])
        /// Saved, but not in a form this Thaw reads. The module's window offers to reset them.
        case unreadable
    }

    private struct Saved: Decodable {
        let version: Int
        let rules: [Rule]
    }

    public static func read(moduleDefaults defaults: UserDefaults?) -> Reading {
        guard let defaults, defaults.object(forKey: rulesKey) != nil else { return .none }
        guard let data = defaults.data(forKey: rulesKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.version == 1
        else {
            return .unreadable
        }
        return .rules(saved.rules)
    }
}
