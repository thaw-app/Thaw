//
//  ShortcutConflictTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Carbon.HIToolbox
import Testing
@testable import Thaw
import ThawUI

/// What a row says about its keys, from Thaw's own shortcuts and a snapshot of macOS's.
@Suite("Shortcut conflicts")
struct ShortcutConflictTests {
    private typealias Target = HotkeysSettingsLink.Target

    private static let swap = Target(kind: .action, id: HotkeyAction.toggleSwap.rawValue)
    private static let zen = Target(kind: .action, id: HotkeyAction.toggleZenMode.rawValue)
    private static let clock = Target(kind: .item, id: "com.apple.menuextra.clock:Clock")
    private static let work = Target(kind: .profile, id: "B2A3C1D4-0000-0000-0000-000000000000")

    private static let commandSpace = KeyCombination(key: .space, modifiers: .command)
    private static let commandTab = KeyCombination(key: .tab, modifiers: .command)
    private static let commandQ = KeyCombination(key: .q, modifiers: .command)
    private static let free = KeyCombination(key: .k, modifiers: [.control, .option, .command])

    /// macOS with Spotlight on ⌘Space and the app switcher, which System Settings doesn't list, on ⌘Tab.
    private static let system = SystemShortcuts(
        claimed: [
            [kHISymbolicHotKeyCode: kVK_Space, kHISymbolicHotKeyModifiers: cmdKey, kHISymbolicHotKeyEnabled: true],
            [kHISymbolicHotKeyCode: kVK_Tab, kHISymbolicHotKeyModifiers: cmdKey, kHISymbolicHotKeyEnabled: true],
            [kHISymbolicHotKeyCode: kVK_ANSI_Q, kHISymbolicHotKeyModifiers: cmdKey, kHISymbolicHotKeyEnabled: true],
        ],
        entries: [SystemShortcuts.Entry(id: 64, combination: commandSpace, isEnabled: true, name: "Show Spotlight search")],
        changes: [:]
    )

    private func conflict(
        _ combination: KeyCombination?,
        of target: Target? = swap,
        typing: String = "",
        isRefused: Bool = false,
        thaw: [Target: KeyCombination] = [:],
        system: SystemShortcuts = system
    ) -> ShortcutConflict? {
        ShortcutConflicts(thaw: thaw, system: system).conflict(for: combination, of: target, typing: typing, isRefused: isRefused)
    }

    @Test("Other Thaw shortcuts on the same keys come first, every one named, and a shortcut doesn't clash with itself")
    func thawFirst() {
        let thaw = [Self.swap: Self.commandSpace, Self.zen: Self.commandSpace, Self.work: Self.commandSpace, Self.clock: Self.free]

        #expect(conflict(Self.commandSpace, isRefused: true, thaw: thaw) == .thaw([Self.zen, Self.work]))
        #expect(conflict(Self.free, of: Self.clock, thaw: thaw) == nil)
        #expect(conflict(Self.free, of: nil, thaw: thaw) == .thaw([Self.clock]), "A row whose shortcut isn't one of Thaw's yet")
        #expect(conflict(nil, thaw: thaw) == nil, "A row without keys never clashes")
    }

    @Test("Keys macOS refused are said before what else uses them")
    func refusedNext() {
        #expect(conflict(Self.commandSpace, isRefused: true) == .refused(Self.commandSpace))
        #expect(conflict(nil, isRefused: true) == nil)
    }

    @Test("A macOS shortcut that is on is named in System Settings' words, or by the menu item every app has")
    func macOSShortcuts() {
        #expect(conflict(Self.commandSpace) == .macOS("Show Spotlight search"))
        #expect(conflict(Self.commandTab) == .macOS(nil))
        let quit = StandardShortcut.matching(typing: "q", modifiers: .command)
        #expect(quit != nil)
        #expect(conflict(Self.commandQ, typing: "q") == quit.map(ShortcutConflict.standard), "On, but unnamed: the menu item names it")
        #expect(conflict(Self.commandSpace, system: SystemShortcuts()) == nil, "Spotlight's shortcut turned off frees the keys")
    }

    @Test("Standard menu shortcuts are matched by the character the key types, as menus match them")
    func standardShortcuts() throws {
        // ⌘A on a French layout, where that key types q.
        let azertyQuit = try #require(conflict(KeyCombination(key: .a, modifiers: .command), typing: "Q", system: SystemShortcuts()))
        guard case let .standard(quit) = azertyQuit else {
            Issue.record("expected a standard shortcut, got \(azertyQuit)")
            return
        }
        #expect(String(localized: quit.title) == "Quit")
        #expect(!quit.isMacOS)

        let lockScreen = try #require(StandardShortcut.matching(typing: "q", modifiers: [.control, .command]))
        #expect(lockScreen.isMacOS, "The Apple menu belongs to macOS")
        #expect(StandardShortcut.matching(typing: "q", modifiers: [.option, .command]) == nil)
        #expect(conflict(Self.free, typing: "k", system: SystemShortcuts()) == nil)
    }
}
