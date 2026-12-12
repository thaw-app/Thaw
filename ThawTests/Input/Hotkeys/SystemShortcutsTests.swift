//
//  SystemShortcutsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Carbon.HIToolbox
import Foundation
import Testing
@testable import Thaw
import ThawUI

/// macOS's own shortcuts as the system lists them: CopySymbolicHotKeys says which are on, with Carbon modifiers;
/// System Settings' tables and the person's changes name them, with NSEvent flags.
@Suite("System shortcuts")
struct SystemShortcutsTests {
    private static let commandSpace = KeyCombination(key: .space, modifiers: .command)
    private static let optionCommandSpace = KeyCombination(key: .space, modifiers: [.option, .command])
    private static let controlUp = KeyCombination(key: .upArrow, modifiers: .control)
    private static let shiftCommand3 = KeyCombination(key: .three, modifiers: [.shift, .command])
    private static let optionCommand8 = KeyCombination(key: .eight, modifiers: [.option, .command])
    private static let forceQuit = KeyCombination(key: .escape, modifiers: [.option, .command])

    private static func claimed(_ keyCode: Int, _ carbonModifiers: Int, on: Bool = true) -> [String: Any] {
        [kHISymbolicHotKeyCode: keyCode, kHISymbolicHotKeyModifiers: carbonModifiers, kHISymbolicHotKeyEnabled: on]
    }

    private static func flags(_ flags: NSEvent.ModifierFlags) -> Int {
        Int(flags.rawValue)
    }

    /// System Settings' list as macOS ships it.
    private static let entries = [
        SystemShortcuts.Entry(id: 64, combination: commandSpace, isEnabled: true, name: "Show Spotlight search"),
        SystemShortcuts.Entry(id: 32, combination: controlUp, isEnabled: true, name: "Mission Control"),
        SystemShortcuts.Entry(id: 28, combination: shiftCommand3, isEnabled: true, name: "Save picture of screen as a file"),
        SystemShortcuts.Entry(id: 15, combination: optionCommand8, isEnabled: false, name: "Turn zoom on or off"),
    ]

    @Test("Only what macOS has on counts, named as System Settings names it")
    func onlyWhatIsOn() {
        let fn = kEventKeyModifierFnMask
        let system = SystemShortcuts(
            claimed: [
                Self.claimed(kVK_Space, cmdKey),
                // Arrows report Fn whether or not it is held.
                Self.claimed(kVK_UpArrow, controlKey | fn),
                // Fn with a letter means Globe is held, which no Thaw shortcut can include.
                Self.claimed(kVK_ANSI_F, controlKey | fn),
                Self.claimed(kVK_Escape, cmdKey | optionKey),
                Self.claimed(kVK_ANSI_3, cmdKey | shiftKey, on: false),
                Self.claimed(Int(UInt16.max), 0),
                "not a hotkey",
            ],
            entries: Self.entries,
            changes: [:]
        )

        #expect(system.use(of: Self.commandSpace) == .named("Show Spotlight search"))
        #expect(system.use(of: Self.controlUp) == .named("Mission Control"))
        #expect(system.use(of: Self.forceQuit) == .unnamed, "On, but System Settings doesn't list it")
        #expect(system.use(of: Self.shiftCommand3) == nil, "Turned off")
        #expect(system.use(of: KeyCombination(key: .f, modifiers: .control)) == nil)
        #expect(SystemShortcuts().use(of: Self.commandSpace) == nil)
    }

    @Test("A change in System Settings moves the name with the keys, and a default left alone keeps its keys")
    func changesApply() {
        let changes: [String: Any] = [
            "64": ["enabled": true, "value": ["parameters": [32, kVK_Space, Self.flags([.option, .command])], "type": "standard"]],
            "15": ["enabled": NSNumber(value: true)],
            "32": ["enabled": false],
        ]
        let system = SystemShortcuts(
            claimed: [
                Self.claimed(kVK_Space, cmdKey | optionKey),
                Self.claimed(kVK_ANSI_8, cmdKey | optionKey),
                Self.claimed(kVK_UpArrow, controlKey),
            ],
            entries: Self.entries,
            changes: changes
        )

        #expect(system.use(of: Self.optionCommandSpace) == .named("Show Spotlight search"))
        #expect(system.use(of: Self.commandSpace) == nil)
        #expect(system.use(of: Self.optionCommand8) == .named("Turn zoom on or off"), "Turned on with the keys it ships with")
        #expect(system.use(of: Self.controlUp) == .unnamed, "Its entry is off, so the name doesn't go to whatever now has the keys")
    }

    @Test("System Settings' tables give each entry its identifier, default keys and name")
    func readsTables() {
        let table: [Any] = [
            [
                "identifier": "spotlight",
                "elements": [
                    ["sybmolichotkey": 64, "key": kVK_Space, "modifier": Self.flags(.command), "name": "DO_NOT_LOCALIZE: Show Spotlight search"],
                    ["sybmolichotkey": 160, "key": 65535, "modifier": 0, "name": "DO_NOT_LOCALIZE: Show Apps"],
                    ["sybmolichotkey": 15, "key": kVK_ANSI_8, "modifier": Self.flags([.option, .command]), "name": "DO_NOT_LOCALIZE: Zoom", "enabled": false],
                    ["sybmolichotkey": 99, "key": kVK_ANSI_X, "modifier": 0, "name": "DO_NOT_LOCALIZE: Untranslated"],
                    ["key": kVK_UpArrow, "modifier": Self.flags(.control), "name": "DO_NOT_LOCALIZE: PageUp"],
                    "not an entry",
                ] as [Any],
            ],
        ]
        let names = ["Show Spotlight search": "Show Spotlight search", "Show Apps": "Show Apps", "Zoom": "Turn zoom on or off", "PageUp": "Page Up"]

        let entries = SystemShortcuts.entries(fromTable: table, name: { names[$0] })

        #expect(entries == [
            SystemShortcuts.Entry(id: 64, combination: Self.commandSpace, isEnabled: true, name: "Show Spotlight search"),
            SystemShortcuts.Entry(id: 160, combination: nil, isEnabled: true, name: "Show Apps"),
            SystemShortcuts.Entry(id: 15, combination: Self.optionCommand8, isEnabled: false, name: "Turn zoom on or off"),
        ])
        #expect(SystemShortcuts.entries(fromTable: "not a table", name: { $0 }).isEmpty)
    }

    @Test("The Keyboard settings bundle's tables are read with the names its strings give")
    func readsBundle() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "KeyboardSettings-\(UUID().uuidString).appex")
        defer { try? FileManager.default.removeItem(at: folder) }
        let resources = folder.appending(path: "Contents/Resources/en.lproj")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "test.keyboard-settings", "CFBundleDevelopmentRegion": "en"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: folder.appending(path: "Contents/Info.plist"))
        let table = [["sybmolichotkey": 32, "key": kVK_UpArrow, "modifier": Self.flags(.control), "name": "DO_NOT_LOCALIZE: All windows"]]
        try PropertyListSerialization.data(fromPropertyList: table, format: .xml, options: 0)
            .write(to: resources.appending(path: "DefaultShortcutsTable.xml"))
        try Data("\"All windows\" = \"Mission Control\";".utf8).write(to: resources.appending(path: "DefaultShortcutsTable.strings"))

        let entries = SystemShortcuts.entries(inKeyboardSettings: Bundle(url: folder))

        #expect(entries == [SystemShortcuts.Entry(id: 32, combination: Self.controlUp, isEnabled: true, name: "Mission Control")])
        #expect(SystemShortcuts.entries(inKeyboardSettings: nil).isEmpty)
    }

    @MainActor
    @Test("A page's rows share one reading of the system, and a second later it is read again")
    func rowsShareOneReading() {
        let spotlight = SystemShortcuts(claimed: [Self.claimed(kVK_Space, cmdKey)], entries: Self.entries, changes: [:])
        var readings = [spotlight, SystemShortcuts()]
        let recent = RecentSystemShortcuts { readings.removeFirst() }
        let start = ContinuousClock.now

        #expect(recent.read(now: start) == spotlight)
        #expect(recent.read(now: start + .milliseconds(900)) == spotlight)
        #expect(readings.count == 1, "Read once for the rows drawn within a second")
        #expect(recent.read(now: start + .seconds(1)) == SystemShortcuts())
        #expect(readings.isEmpty)
    }
}
