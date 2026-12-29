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
        return LinkedMenuBarSwitch(read: { prefs }, appURLs: { _ in [] }).programs(for: app, appURL: URL(filePath: "/Applications/OpenChamber.app"))
    }

    @Test("Layout reads the list once per poll and only when an app cannot hide", .scratchDefaults)
    func sharedRead() throws {
        let other = "com.google.antigravity"
        let helperApp = "com.example.helper"
        let unregistered = "com.example.unregistered"
        let prefs = try preferences([
            (bundle(app), [bundle("com.google.chrome.for.testing")]),
            (bundle(other), [program("file:///Library/Developer/CommandLineTools/usr/bin/swift-frontend")]),
            (bundle(helperApp), [program("file:///Applications/HelperApp.app/Contents/MacOS/Helper")]),
            (bundle(unregistered), [program("file:///usr/bin/tool")]),
        ])
        var reads = 0
        let switches = LinkedMenuBarSwitch(
            read: {
                reads += 1
                return prefs
            },
            appURLs: {
                switch $0 {
                case other: [URL(filePath: "/Applications/Antigravity.app")]
                case helperApp: [URL(filePath: "/Applications/HelperApp.app")]
                default: []
                }
            }
        )
        let state = AppState()
        let mirror = LayoutStateMirror(appState: state, showsPane: { _ in true }) { _ in }
        mirror.show(LayoutState.Conditions(nativeHiding: .init(isActive: true, untrackedApps: [app, other, helperApp, unregistered])))
        func limit(_ id: String, in section: MenuBarSectionName) -> LayoutBarVisibilityLimit? {
            let item = ItemsFixture.item("Item", bundle: id, sourcePID: nil)
            return LayoutBarVisibilityLimit.limit(for: item, in: section, appState: state, switches: switches)
        }
        #expect(limit(app, in: .visible) == nil)
        #expect(limit("com.example.tracked", in: .hidden) == nil)
        #expect(reads == 0)
        #expect(limit(app, in: .hidden) == .linkedElsewhere(["com.google.chrome.for.testing"]))
        #expect(limit(other, in: .hidden) == .linkedElsewhere(["swift-frontend"]))
        #expect(limit(helperApp, in: .hidden) == .cannotHide)
        #expect(limit(unregistered, in: .hidden) == .cannotHide)
        #expect(reads == 1)
    }

    @Test("Program names omit paths and preserve the order of the list")
    func programNames() throws {
        let locations = [program("file:///Users/example/Some%20Tool"), program("/usr/bin/tool"), bundle("com.example.other")]
        #expect(try programs(locations) == ["Some Tool", "tool", "com.example.other"])
    }

    @Test("Repeated program and bundle names appear once in order")
    func deduplicatesNames() throws {
        let locations = [
            program("/opt/a/tool"),
            bundle("com.example.other"),
            program("/opt/b/tool"),
            bundle("com.example.other"),
        ]
        #expect(try programs(locations) == ["tool", "com.example.other"])
    }

    @Test("Omitting appURL resolves the app bundle and keeps the generic warning when none is found")
    func omittedAppURL() throws {
        let appURL = URL(filePath: "/Applications/OpenChamber.app")
        let helper = program("file:///Applications/OpenChamber.app/Contents/MacOS/Helper")
        let executable = program("file:///Applications/OpenChamber.app/Contents/MacOS/OpenChamber")
        let outside = program("file:///usr/bin/tool")
        let otherBundle = bundle("com.google.chrome.for.testing")

        func lookup(_ locations: [[String: Any]], resolved: [URL]) throws -> [String] {
            let prefs = try preferences([(bundle(app), locations)])
            return LinkedMenuBarSwitch(read: { prefs }, appURLs: { _ in resolved }).programs(for: app)
        }

        #expect(try lookup([helper], resolved: [appURL]).isEmpty)
        #expect(try lookup([executable], resolved: [appURL]).isEmpty)
        #expect(try lookup([outside], resolved: [appURL]) == ["tool"])
        #expect(try lookup([executable], resolved: []).isEmpty)
        #expect(try lookup([outside], resolved: []).isEmpty)
        #expect(try lookup([otherBundle], resolved: []) == ["com.google.chrome.for.testing"])
    }

    @Test("A switch that still lists the app or a helper keeps the generic warning")
    func ownOrHelper() throws {
        #expect(try programs([bundle(app), bundle("com.example.other")]).isEmpty)
        #expect(try programs([bundle(app + ".helper.Renderer")]).isEmpty)
        #expect(try programs([program("file:///Applications/OpenChamber.app/Contents/MacOS/Helper")]).isEmpty)
    }

    @Test("Missing, unreadable and ambiguous records keep the generic warning")
    func unnamedWhenUnsure() throws {
        let denied = LinkedMenuBarSwitch(read: { throw StaleMenuBarEntries.ListUnreadable() }, appURLs: { _ in [] })
        #expect(denied.programs(for: app).isEmpty)
        #expect(try programs([]).isEmpty)
        #expect(try programs([bundle("com.example.other"), ["newForm": ["_0": "unknown"]]]).isEmpty)
        #expect(try programs([bundle("")]).isEmpty)
        for path in ["", "file://", "file:///", "relative", "https://example.org/tool"] {
            #expect(try programs([program(path)]).isEmpty)
        }
    }
}
