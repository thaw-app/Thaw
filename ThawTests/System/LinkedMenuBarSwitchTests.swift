//
//  LinkedMenuBarSwitchTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("A Menu Bar switch linked to another program")
struct LinkedMenuBarSwitchTests {
    private func encoded(_ value: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    }

    private func preferences(_ records: [(owner: [String: Any], locations: [[String: Any]])]) throws -> [String: Any] {
        let list = records.flatMap { record in
            [record.owner, ["isAllowed": true, "menuItemLocations": record.locations] as [String: Any]]
        }
        return try [StaleMenuBarEntries.listKey: encoded(list)]
    }

    private func bundle(_ id: String) -> [String: Any] {
        ["bundle": ["_0": id]]
    }

    private func program(_ url: String) -> [String: Any] {
        ["adhocBinary": ["_0": ["relative": url]]]
    }

    private let app = "dev.openchamber.desktop"

    private func programs(_ locations: [[String: Any]]) throws -> [String] {
        let prefs = try preferences([(bundle(app), locations)])
        return LinkedMenuBarSwitch { prefs }.programs(for: app, appURL: URL(filePath: "/Applications/OpenChamber.app"))
    }

    @Test("Layout reads the list once per poll and only when an app cannot hide", .scratchDefaults)
    func sharedRead() throws {
        let other = "com.google.antigravity"
        let prefs = try preferences([
            (bundle(app), [bundle("com.google.chrome.for.testing")]),
            (bundle(other), [program("file:///Library/Developer/CommandLineTools/usr/bin/swift-frontend")]),
        ])
        var reads = 0
        let switches = LinkedMenuBarSwitch {
            reads += 1
            return prefs
        }
        let state = AppState()
        let mirror = LayoutStateMirror(appState: state, showsPane: { _ in true }) { _ in }
        mirror.show(LayoutState.Conditions(nativeHiding: .init(isActive: true, untrackedApps: [app, other])))
        func limit(_ id: String, in section: MenuBarSectionName) -> LayoutBarVisibilityLimit? {
            let item = ItemsFixture.item("Item", bundle: id, sourcePID: nil)
            return LayoutBarVisibilityLimit.limit(for: item, in: section, appState: state, switches: switches)
        }
        #expect(limit(app, in: .visible) == nil)
        #expect(limit("com.example.tracked", in: .hidden) == nil)
        #expect(reads == 0)
        #expect(limit(app, in: .hidden) == .linkedElsewhere(["com.google.chrome.for.testing"]))
        #expect(limit(other, in: .hidden) == .linkedElsewhere(["swift-frontend"]))
        #expect(reads == 1)
    }

    @Test("Program names omit paths and preserve the order of the list")
    func programNames() throws {
        let locations = [program("file:///Users/example/Some%20Tool"), program("/usr/bin/tool"), bundle("com.example.other")]
        #expect(try programs(locations) == ["Some Tool", "tool", "com.example.other"])
    }

    @Test("A switch that still lists the app or a helper keeps the generic warning")
    func ownOrHelper() throws {
        #expect(try programs([bundle(app), bundle("com.example.other")]).isEmpty)
        #expect(try programs([bundle(app + ".helper.Renderer")]).isEmpty)
        #expect(try programs([program("file:///Applications/OpenChamber.app/Contents/MacOS/Helper")]).isEmpty)
    }

    @Test("Missing, unreadable and ambiguous records keep the generic warning")
    func unnamedWhenUnsure() throws {
        let denied = LinkedMenuBarSwitch { throw StaleMenuBarEntries.ListUnreadable() }
        #expect(denied.programs(for: app).isEmpty)
        #expect(try programs([]).isEmpty)
        #expect(try programs([bundle("com.example.other"), ["newForm": ["_0": "unknown"]]]).isEmpty)
        #expect(try programs([bundle("")]).isEmpty)
        for path in ["", "file://", "file:///", "relative", "https://example.org/tool"] {
            #expect(try programs([program(path)]).isEmpty)
        }
    }
}
