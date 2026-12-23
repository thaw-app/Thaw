//
//  AppearancePageTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw

/// Settings › Appearance as the settings window draws it: the line that says which look the page edits, above the
/// controls, and the menu that copies one mode's look over the other's.
@Suite("Appearance page", .serialized, .scratchDefaults)
@MainActor
struct AppearancePageTests {
    private func page(_ appState: AppState) -> OffscreenRender<AnyView> {
        OffscreenRender(
            settingsPage: MenuBarAppearanceSettingsPane(appearanceManager: appState.appearanceManager),
            appState: appState,
            size: CGSize(width: 760, height: 900)
        )
    }

    /// The Copy menu, which VoiceOver names by its title.
    private func copyMenu(on page: OffscreenRender<AnyView>) -> NSObject? {
        page.elements().first { element in
            let title = OffscreenAccessibility.object("accessibilityTitle", of: element)
            return OffscreenAccessibility.role(of: element) == .menuButton
                && ((title as? NSAttributedString)?.string ?? title as? String) == "Copy"
        }
    }

    private func isEnabled(_ element: NSObject?) -> Bool? {
        element?.value(forKey: "accessibilityEnabled") as? Bool
    }

    @Test("The page says which look it edits and switches to the Space's own")
    func scope() async throws {
        let appState = AppState()
        let manager = appState.appearanceManager
        let page = page(appState)
        let texts = await page.texts(once: "Editing the shared look")
        #expect(texts.contains { $0.contains("Every Space uses it.") })

        try page.press("Give This Space Its Own Look")
        #expect(manager.activeSpaceHasOverride)
        await page.settle { page.texts().contains { $0.contains("Stop Using Own Look") } }
        #expect(page.texts().contains { $0.contains("Other Spaces keep the shared look.") })

        let undo = try #require(page.host.window?.undoManager)
        #expect(undo.undoActionName == "Give This Space Its Own Look")
        undo.undo()
        #expect(!manager.activeSpaceHasOverride, "The window's Undo takes the switch back")
    }

    @Test("Copy is there while Light and Dark have their own looks, and has nothing to do while they match")
    func copyMenu() async {
        let appState = AppState()
        let manager = appState.appearanceManager
        manager.configuration.isDynamic = true
        let page = page(appState)
        await page.settle { copyMenu(on: page) != nil }
        #expect(isEnabled(copyMenu(on: page)) == false)

        manager.configuration.lightModeConfiguration.tintKind = .gradient
        await page.settle { isEnabled(copyMenu(on: page)) == true }
        #expect(isEnabled(copyMenu(on: page)) == true)

        manager.configuration.isDynamic = false
        await page.settle { copyMenu(on: page) == nil }
        #expect(copyMenu(on: page) == nil, "With one look for both modes there is nothing to copy")
    }

    @Test("Settings picks the shape from the tabs the menu bar's editor uses, and a pick is an undo step")
    func shapeTabs() async throws {
        let appState = AppState()
        let page = page(appState)
        let notch = { page.elements().first { OffscreenAccessibility.label(of: $0) == "Notch" } }
        await page.settle { notch() != nil }
        OffscreenAccessibility.press(try #require(notch()))
        await page.settle { appState.appearanceManager.editedConfiguration.shapeKind == .notch }
        #expect(appState.appearanceManager.editedConfiguration.shapeKind == .notch)
        #expect(page.host.window?.undoManager?.undoActionName == "Change Appearance", "Picking a shape is an undo step")
    }
}
