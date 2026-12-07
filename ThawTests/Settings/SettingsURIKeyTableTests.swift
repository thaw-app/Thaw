//
//  SettingsURIKeyTableTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// Keeps SettingsURIHandler.keyTable and the two settings models in step.
///
/// The URI handler's allow-list and the handleExternalSettingsChange
/// switches in AdvancedSettings and GeneralSettings are written by hand,
/// so a key can be settable but never applied, or applied but never settable.
/// These tests read the handler bodies straight from source, the same way
/// SettingsURIDispatchInventoryTests guards the dispatch gate, because the
/// change handlers are private and reaching them would launch the app.
@MainActor
@Suite("Settings URI key table")
struct SettingsURIKeyTableTests {
    /// Every case "..." and key == "..." literal inside the handler.
    ///
    /// The switch cases and the equality checks are the only two shapes the
    /// change handlers use to name a key.
    private static func externalChangeKeys(in relativePath: String, functionName: String) throws -> Set<String> {
        let lines = try RepositorySource.lines(relativePath)
        // The handler's own comparisons, plus the key tables it hands to applySettingsURIChange.
        let body = try RepositorySource.body(of: functionName, in: lines, guarded: "the table's drift guard").joined(separator: "\n") + "\n" + lines.joined(separator: "\n")
        var keys: Set<String> = []
        for pattern in ["case \"([^\"]+)\"", "key == \"([^\"]+)\"", "String == \"([^\"]+)\"", "\"([^\"]+)\": \\\\\\."] {
            let regex = try NSRegularExpression(pattern: pattern)
            let range = NSRange(body.startIndex ..< body.endIndex, in: body)
            for match in regex.matches(in: body, range: range) {
                if let keyRange = Range(match.range(at: 1), in: body) {
                    keys.insert(String(body[keyRange]))
                }
            }
        }
        return keys
    }

    @Test("Every table key is registered except the allowlist")
    func everyTableKeyIsRegisteredExceptAllowlist() throws {
        let lines = try RepositorySource.lines("Thaw/System/Defaults.swift")
        let start = try #require(
            lines.firstIndex { $0.contains("var defaultRegistrationValues") },
            "Defaults.defaultRegistrationValues no longer exists; update this test"
        )
        let end = try #require(
            lines.firstIndex { $0.contains("func registerDefaults") },
            "Defaults.registerDefaults no longer exists; update this test"
        )
        let pattern = try NSRegularExpression(pattern: #"^\s*\.([A-Za-z0-9_]+)\s*:"#)
        var registered: Set<String> = []
        for line in lines[start ..< end] {
            let range = NSRange(line.startIndex ..< line.endIndex, in: line)
            if let match = pattern.firstMatch(in: line, range: range),
               let nameRange = Range(match.range(at: 1), in: line)
            {
                registered.insert(String(line[nameRange]))
            }
        }
        #expect(!registered.isEmpty, "Found no registered defaults; the parse has drifted")

        for (uriKey, entry) in SettingsURIHandler.keyTable {
            let caseName = String(describing: entry.defaultsKey)
            if uriKey == "enableSwapBar" || uriKey == "settingsAppearance" {
                #expect(
                    !registered.contains(caseName),
                    "\(uriKey) must stay unregistered so its legacy-key migration still runs"
                )
            } else if SettingsURIHandler.computedBooleans[entry.defaultsKey] != nil {
                // Read through the setting that derives it, never from Defaults.
                #expect(!registered.contains(caseName), "\(uriKey) is computed, so a registered default would go unread")
            } else {
                #expect(
                    registered.contains(caseName),
                    "\(uriKey) maps to \(caseName), which Defaults.registerDefaults never registers"
                )
            }
        }
    }

    @Test("Every table key names a real Defaults.Key")
    func everyTableKeyMapsToARealDefaultsKey() {
        #expect(!SettingsURIHandler.keyTable.isEmpty, "An empty table would satisfy every check below")

        for (uriKey, entry) in SettingsURIHandler.keyTable {
            #expect(
                Defaults.Key(rawValue: entry.defaultsKey.rawValue) == entry.defaultsKey,
                "\(uriKey) maps to a Defaults.Key whose raw value does not round-trip"
            )
        }

        let mappedKeys = SettingsURIHandler.keyTable.map(\.value.defaultsKey)
        #expect(
            Set(mappedKeys).count == mappedKeys.count,
            "Two URI keys map to the same Defaults.Key; one of them would read and write the other's storage"
        )
    }

    @Test("Every external-change case is reachable from the table")
    func everyExternalChangeCaseIsInTheTable() throws {
        let tableKeys = Set(SettingsURIHandler.keyTable.keys)
        let sources = [
            "GeneralSettings", "LayoutSettings", "VisibilitySettings", "ThawBarSettings",
            "SpacesSettings", "PrivacySettings", "ToolsSettings",
        ].map { ("Thaw/Settings/Models/Preferences/\($0).swift", "handleExternalSettingsChange") }

        for (path, function) in sources {
            let keys = try Self.externalChangeKeys(in: path, functionName: function)
            #expect(!keys.isEmpty, "\(path) no longer handles any keys; update this test")
            for key in keys {
                #expect(
                    tableKeys.contains(key),
                    "\(path) applies \(key), but SettingsURIHandler.keyTable never posts it"
                )
            }
        }
    }
}
