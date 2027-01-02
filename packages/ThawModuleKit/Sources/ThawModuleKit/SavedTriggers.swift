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

    private struct Saved: Codable {
        var version = 1
        let rules: [AppRunningTrigger]
    }

    /// Returns nil for a new store. An invalid rule makes the whole save unreadable.
    public static func loadRules(from defaults: UserDefaults) throws -> [AppRunningTrigger]? {
        guard defaults.object(forKey: rulesKey) != nil else { return nil }
        guard let data = defaults.data(forKey: rulesKey) else {
            throw CocoaError(.coderReadCorrupt)
        }
        let saved = try JSONDecoder().decode(Saved.self, from: data)
        guard saved.version == 1,
              saved.rules.allSatisfy(\.isValid),
              Set(saved.rules.map(\.id)).count == saved.rules.count
        else {
            throw CocoaError(.coderReadCorrupt)
        }
        return saved.rules
    }

    /// Encodes the module's rules in the versioned format shared with Thaw.
    public static func encode(_ rules: [AppRunningTrigger]) throws -> Data {
        try JSONEncoder().encode(Saved(rules: rules))
    }

    public static func read(moduleDefaults defaults: UserDefaults?) -> Reading {
        guard let defaults else { return .none }
        do {
            guard let rules = try loadRules(from: defaults) else { return .none }
            return .rules(rules.map { rule in
                Rule(appName: rule.appName, targets: rule.targets.map { Target(id: $0.id, name: $0.name) }, isEnabled: rule.isEnabled)
            })
        } catch {
            return .unreadable
        }
    }
}
