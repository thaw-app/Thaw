//
//  ShortcutNoticeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Carbon.HIToolbox
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The line under a shortcut's row, drawn off screen against an AppState that is never started, so no hotkey registers.
@MainActor
@Suite("Shortcut notices", .serialized, .scratchDefaults)
struct ShortcutNoticeTests {
    private static let keys = KeyCombination(key: .k, modifiers: [.control, .option, .command])
    private static let size = CGSize(width: 760, height: 1600)

    @MainActor
    private struct Page {
        let appState = AppState()
        let menus: Hotkey
        let reveal: Hotkey

        init() throws {
            menus = try #require(appState.settings.hotkeys.hotkey(withAction: .toggleApplicationMenus))
            reveal = try #require(appState.settings.hotkeys.hotkey(withAction: .revealSystemMenuBar))
        }

        func render() -> OffscreenRender<AnyView> {
            OffscreenRender(settingsPage: HotkeysSettingsPane(settings: appState.settings.hotkeys), appState: appState, size: ShortcutNoticeTests.size)
        }
    }

    @Test("Thaw's shortcuts on the same keys each say so under their own row, and Use Only Here takes the keys from the others")
    func sharedKeys() async throws {
        let page = try Page()
        let weather = Hotkey(action: .openMenuBarItem, keyCombination: Self.keys)
        page.appState.menuBarManager.itemHotkeys = ["com.example.weather:Weather": weather]
        page.menus.keyCombination = Self.keys
        page.reveal.keyCombination = Self.keys
        let render = page.render()

        let texts = await render.texts(once: "Also used by")
        let menusRow = try #require(texts.firstIndex(of: "Hide or show app menus"))
        let menusNotice = try #require(texts.firstIndex(of: "Also used by Reveal the menu bar and Weather"))
        let revealRow = try #require(texts.firstIndex(of: "Reveal the menu bar"))
        #expect(menusRow < menusNotice && menusNotice < revealRow, "VoiceOver reads the notice with its own row")
        #expect(texts.contains("Also used by Hide or show app menus and Weather"))

        try render.press("Use Only Here")
        #expect(page.reveal.keyCombination == nil)
        #expect(weather.keyCombination == nil, "An item whose app isn't running is named by its identifier")
        #expect(page.menus.keyCombination == Self.keys)
        #expect(await render.settle { !render.texts().contains { $0.hasPrefix("Also used by") } })
    }

    @Test("Keys macOS refused say so, and taking shared keys from the other shortcut asks for them again")
    func refusedKeys() async throws {
        let page = try Page()
        page.reveal.keyCombination = Self.keys
        // As the settings process shows the app's answer.
        page.reveal.isEnabledInApp = false
        let render = page.render()

        let shown = await render.texts(once: "couldn’t turn on")
        #expect(shown.contains { $0.contains("couldn’t turn on \(Self.keys.displayValue(spaceName: "Space"))") })

        var asked = 0
        page.reveal.keyCombinationDidChange = { asked += 1 }
        page.menus.keyCombination = Self.keys
        await render.settle { render.texts().contains("Also used by Hide or show app menus") }
        try render.press("Use Only Here", at: 1)
        #expect(page.menus.keyCombination == nil)
        #expect(asked == 1, "Only one of two registrations of the same keys may have succeeded")
    }

    @Test("The Layout window's item editor says so under the item's shortcut")
    func layoutEditor() async throws {
        let world = LayoutEditorWorld()
        let alpha = LayoutEditorWorld.item("Alpha")
        world.seat([alpha], in: .visible)
        world.appState.settings.hotkeys.hotkey(withAction: .searchMenuBarItems)?.keyCombination = Self.keys
        let itemHotkey = Hotkey(action: .openMenuBarItem, keyCombination: Self.keys)
        world.appState.menuBarManager.itemHotkeys = [alpha.uniqueIdentifier: itemHotkey]
        let target = LayoutEditTarget(displayUUID: "D1", displayID: 1, spaceKey: "S1", displayName: "Display", spaceName: "Desktop 1")
        let model = LayoutDashboardModel(undoManager: world.appState.layoutUndo, readTarget: { target })
        model.selection.update([LayoutSelection.Unit(memberIDs: [alpha.uniqueIdentifier], isSelectable: true)], in: .visible)
        model.selection.click(alpha.uniqueIdentifier, in: .visible, kind: .replace)
        let render = OffscreenRender(
            settingsPage: LayoutDashboardView(appState: world.appState, model: model),
            appState: world.appState,
            size: CGSize(width: 1100, height: 1700)
        )

        let texts = await render.texts(once: "Also used by")
        let shortcut = try #require(texts.firstIndex(of: "Shortcut"))
        let notice = try #require(texts.firstIndex(of: "Also used by Search menu bar items"))
        #expect(shortcut < notice)
    }

    @Test("A macOS shortcut on the same keys is named in System Settings' words")
    func macOSKeys() async throws {
        let commandSpace = KeyCombination(key: .space, modifiers: .command)
        let system = SystemShortcuts(
            claimed: [[kHISymbolicHotKeyCode: kVK_Space, kHISymbolicHotKeyModifiers: cmdKey, kHISymbolicHotKeyEnabled: true]],
            entries: [SystemShortcuts.Entry(id: 64, combination: commandSpace, isEnabled: true, name: "Show Spotlight search")],
            changes: [:]
        )
        let hotkey = Hotkey(action: .toggleSwap, keyCombination: commandSpace)
        let row = ThawForm {
            HotkeyRecorder(hotkey: hotkey) { Text(verbatim: "Swap") }
                .shortcutNotice(for: hotkey)
                .environment(\.systemShortcuts) { system }
        }
        let render = OffscreenRender(settingsPage: row, appState: AppState(), size: CGSize(width: 600, height: 300))

        #expect(await render.texts(once: "macOS").contains("macOS also uses this for “Show Spotlight search”."))
    }

    @Test("Each notice says what else has the keys")
    func namesTheOtherUse() throws {
        let roster = ThawShortcutRoster(AppState())
        let quit = try #require(StandardShortcut.matching(typing: "q", modifiers: .command))
        let lockScreen = try #require(StandardShortcut.matching(typing: "q", modifiers: [.control, .command]))

        #expect(roster.message(for: .standard(quit)).contains("Apps also use this for “Quit”"))
        #expect(roster.message(for: .standard(lockScreen)).contains("macOS also uses this for “Lock Screen”"))
        #expect(roster.message(for: .macOS(nil)).contains("macOS shortcut"))
    }
}
