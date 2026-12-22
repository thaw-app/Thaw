//
//  ThawCtlKeyListTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// ThawCtl can't import the app, so its pickers repeat the thaw:// key names by hand.
/// This reads them from ThawCtl's source and checks them against what the handler accepts, both ways.
@MainActor
@Suite("ThawCtl key list")
struct ThawCtlKeyListTests {
    /// The part of a source file between two markers.
    private static func source(_ relativePath: String, from start: String, to end: String) throws -> Substring {
        // ThawTests/System/<this file> -> repository root
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(relativePath), encoding: .utf8)
        let from = try #require(text.range(of: start), "\(start) is gone from \(relativePath); update this test to follow it")
        let to = try #require(text.range(of: end, range: from.upperBound ..< text.endIndex))
        return text[from.upperBound ..< to.lowerBound]
    }

    /// The names one of ContentView's key lists spells out.
    private static func thawCtlKeys(_ list: String) throws -> [String] {
        let body = try source("packages/ThawCtl/Sources/ThawCtl/ContentView.swift", from: "var \(list): [String] {", to: "\n    }\n")
        let keys = body.matches(of: /"(\w+)"/).map { String($0.1) }
        try #require(!keys.isEmpty, "\(list) names no keys; update this test to follow it")
        return keys
    }

    /// The names handleSingleKeyGet's switch spells out.
    private static func namedGetKeys() throws -> [String] {
        try source("Thaw/System/SettingsURIHandler+Reading.swift", from: "func handleSingleKeyGet(", to: "default:")
            .matches(of: /case "(\w+)":/).map { String($0.1) }
    }

    /// Keys the app accepts that ThawCtl leaves out on purpose.
    private static let leftOut: Set<String> = [
        // Answers only for a named display; "displays" lists every one.
        "display",
    ]

    @Test("ThawCtl offers no key the app refuses")
    func offeredKeysAreAccepted() throws {
        // handleToggle's rule: a per-display flag, or a writable Boolean in the key table.
        let notToggled = try Self.thawCtlKeys("booleanKeys").filter {
            let key = SettingsURIHandler.canonicalKey($0)
            return !(PerDisplayURIKeys.key(key)?.isFlag ?? SettingsURIHandler.keyTable[key].map { $0.isBoolean && $0.isWritable } ?? false)
        }
        #expect(notToggled.isEmpty, "thaw://toggle refuses \(notToggled)")

        // thaw://get answers the names its switch spells out, then any settings key.
        let named = try Self.namedGetKeys()
        let notRead = try Self.thawCtlKeys("getKeys").filter { !named.contains($0) && !SettingsURIHandler.isValidSettingsKey($0) }
        #expect(notRead.isEmpty, "thaw://get has no answer for \(notRead)")
    }

    @Test("ThawCtl offers every key the app accepts")
    func acceptedKeysAreOffered() throws {
        let toggled = try Set(Self.thawCtlKeys("booleanKeys"))
        let toggleable = SettingsURIHandler.keyTable.filter { $0.value.isBoolean && $0.value.isWritable }.keys
            + PerDisplayURIKeys.all.filter(\.isFlag).map(\.name)
        let notToggled = toggleable.filter { !toggled.contains($0) && !Self.leftOut.contains($0) }.sorted()
        #expect(notToggled.isEmpty, "ThawCtl's toggle list lacks \(notToggled)")

        // getKeys starts from booleanKeys.
        let read = try toggled.union(Self.thawCtlKeys("getKeys"))
        let readable = try Self.namedGetKeys() + SettingsURIHandler.keyTable.keys + PerDisplayURIKeys.all.map(\.name)
        let notRead = readable.filter { !read.contains($0) && !Self.leftOut.contains($0) }.sorted()
        #expect(notRead.isEmpty, "ThawCtl's get list lacks \(notRead)")
    }
}
