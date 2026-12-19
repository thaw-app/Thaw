//
//  ShortcutsPaneTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The Shortcuts page drawn off screen against an AppState that is never started, worked through its filter field.
@MainActor
@Suite("Shortcuts page filtering", .serialized, .scratchDefaults)
struct ShortcutsPaneTests {
    private typealias Page = OffscreenRender<AnyView>

    private func page(_ appState: AppState) -> Page {
        Page(settingsPage: HotkeysSettingsPane(settings: appState.settings.hotkeys), appState: appState, size: CGSize(width: 760, height: 2400))
    }

    private func filterField(of page: Page) throws -> NSTextField {
        try #require(page.views(NSTextField.self).first { $0.isEditable })
    }

    @Test("Typing lists the matches of every tab under the tabs' names, and clearing goes back to the tab you were on")
    func filterAndClear() async throws {
        let appState = AppState()
        let page = page(appState)
        appState.navigationState.requestedSettingsSection = "Layout"
        #expect(await page.texts(once: "Show Layout in a window").contains("Show Layout in a window"))

        let field = try filterField(of: page)
        page.type("zen", into: field)
        let found = await page.texts(once: "Toggle Zen Mode")
        #expect(found.contains("Toggle Zen Mode"))
        #expect(found.contains("Visibility"), "under its tab's name, with the tabs gone")
        #expect(!found.contains("Show Layout in a window"))

        page.type("nothing is called this", into: field)
        #expect(await page.texts(once: "No shortcuts match").contains { $0.hasPrefix("No shortcuts match") })

        page.type("", into: field)
        let back = await page.texts(once: "Show Layout in a window")
        #expect(back.contains("Show Layout in a window") && !back.contains("Toggle Zen Mode"), "the Layout tab again")
    }

    @Test("A shortcut for an item whose app isn't running says so, and Unassigned leaves it out")
    func itemNotRunning() async throws {
        let appState = AppState()
        appState.menuBarManager.itemHotkeys["com.example.gone:Gone"] = Hotkey(
            action: .openMenuBarItem,
            keyCombination: KeyCombination(key: .g, modifiers: [.control, .option])
        )
        let page = page(appState)
        page.type("⌃⌥", into: try filterField(of: page))
        let found = await page.texts(once: "Not running")
        #expect(found.contains("Gone") && found.contains("Menu Bar Items"))

        let unassigned = try #require(page.elements(role: .radioButton, label: "Unassigned").first)
        OffscreenAccessibility.press(unassigned)
        #expect(await page.texts(once: "No shortcuts match").contains { $0.hasPrefix("No shortcuts match") })
    }

    @Test("An item's recorder takes the same place and size as the page's other recorders")
    func itemRecordersLineUp() async throws {
        let appState = AppState()
        let keys: [(id: String, key: KeyCode)] = [("com.example.a:A", .g), ("com.example.longer.helper:Middle", .h)]
        for (id, key) in keys {
            appState.menuBarManager.itemHotkeys[id] = Hotkey(action: .openMenuBarItem, keyCombination: KeyCombination(key: key, modifiers: [.control, .option]))
        }
        appState.settings.hotkeys.hotkey(withAction: .toggleZenMode)?.keyCombination = KeyCombination(key: .z, modifiers: [.control, .option])
        let page = page(appState)
        page.type("⌃⌥", into: try filterField(of: page))

        // The test's hotkeys aren't enabled, so every recorder offers to record.
        func recorders() -> [CGRect] {
            page.elements(role: .button, label: "Record Shortcut").compactMap { ($0.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue }
        }
        await page.settle { recorders().count == 3 }
        let frames = recorders()
        try #require(frames.count == 3, "Toggle Zen Mode and both items")
        #expect(frames.allSatisfy { $0.minX == frames[0].minX && $0.size == frames[0].size }, "\(frames)")
    }

    @Test("Two shortcuts with the same keys each say which other one uses them")
    func duplicateKeys() async throws {
        let appState = AppState()
        let keys = KeyCombination(key: .z, modifiers: [.control, .option])
        appState.settings.hotkeys.hotkey(withAction: .toggleZenMode)?.keyCombination = keys
        appState.settings.hotkeys.hotkey(withAction: .toggleSwap)?.keyCombination = keys
        let page = page(appState)
        let texts = await page.texts(once: "Also used by")
        #expect(texts.contains { $0.hasPrefix("Also used by") && $0.contains("Toggle Zen Mode") })
        #expect(texts.contains { $0.hasPrefix("Also used by") && $0.contains("Swap shown and hidden items") })
    }
}
