//
//  ToolsSettingsPaneTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import SwiftUI
import Testing
@testable import Thaw

/// The words Troubleshooting asks with before a tool runs, and the tabs a search result opens.
///
/// Nothing here presses a tool's button: its confirmation is a real alert panel, on screen, and
/// confirming one in the app restarts the menu bar or deletes preferences.
@MainActor
@Suite("Troubleshooting page", .serialized, .scratchDefaults)
struct ToolsSettingsPaneTests {
    private static let actions: [MaintenanceToolAction] = [
        .resetSettings, .resetMenuBarLayoutPositions, .restartMenuBar, .resetPermissions, .enterReducedMode,
    ]

    @Test("Each tool asks, confirms and fails in words of its own")
    func wordsOfItsOwn() {
        let titles = Self.actions.map(\.confirmationTitle)
        let buttons = Self.actions.map { String(localized: $0.confirmationButtonTitle) }
        let errors = Self.actions.map { String(localized: $0.errorTitle) }
        let messages = Self.actions.map { String(localized: $0.confirmationMessage) }
        for words in [titles, buttons, errors, messages] {
            #expect(words.allSatisfy { !$0.isEmpty })
            #expect(Set(words).count == Self.actions.count, "no two tools share \(words)")
        }
        #expect(titles.allSatisfy { $0.hasSuffix("?") }, "a confirmation asks")
        #expect(errors.allSatisfy { $0.hasPrefix("Couldn’t") })
    }

    @Test("What each confirmation says it keeps or loses")
    func confirmationMessages() {
        func message(_ action: MaintenanceToolAction) -> String {
            String(localized: action.confirmationMessage)
        }
        #expect(message(.resetMenuBarLayoutPositions).contains("A backup is saved first"))
        #expect(message(.restartMenuBar).contains("Your layout is kept"))
        #expect(message(.resetSettings).contains("can't be undone"))
        #expect(message(.resetPermissions).contains("Accessibility and Screen Recording"))
        #expect(message(.enterReducedMode).contains(String(localized: ReducedModeOfferButton.consequence)))
    }

    @Test("A tool names itself to the app by its raw value")
    func identity() {
        for action in Self.actions {
            #expect(action.id == action)
            #expect(MaintenanceToolAction(rawValue: action.rawValue) == action)
        }
    }

    @Test(
        "A search result opens the tab that holds its section",
        arguments: [
            ("Diagnostics", TroubleshootingTab.diagnostics),
            ("Files for a bug report", .diagnostics),
            ("Repair", .repair),
            ("Reset", .reset),
        ]
    )
    func tabForSection(section: String, tab: TroubleshootingTab) {
        #expect(TroubleshootingTab(section: section) == tab)
    }

    @Test("A section on no tab opens none, and each tab has its own title and symbol")
    func tabs() {
        #expect(TroubleshootingTab(section: "Layout backups") == nil)
        #expect(TroubleshootingTab(section: "") == nil)
        let titles = TroubleshootingTab.allCases.map { String(localized: $0.title) }
        #expect(titles == ["Diagnostics", "Repair", "Reset"])
        #expect(Set(TroubleshootingTab.allCases.map(\.systemImage)).count == TroubleshootingTab.allCases.count)
    }

    @Test("A tool's button on the page names the button that confirms it")
    func buttonsMatchTheirConfirmations() async {
        let appState = AppState()
        let page = OffscreenRender(
            settingsPage: ToolsSettingsPane(settings: appState.settings.tools),
            appState: appState,
            size: CGSize(width: 760, height: 1600)
        )
        _ = await page.texts(once: "Detailed logging")

        appState.navigationState.requestedSettingsSection = "Repair"
        _ = await page.texts(once: "Missing menu bar items")
        for action in [MaintenanceToolAction.restartMenuBar, .resetMenuBarLayoutPositions, .resetPermissions] {
            let label = String(localized: action.confirmationButtonTitle) + "…"
            #expect(!page.elements(role: .button, label: label).isEmpty, "Repair has \(label)")
        }
        #expect(!page.elements(role: .button, label: "Restore Missing Items…").isEmpty)

        appState.navigationState.requestedSettingsSection = "Reset"
        _ = await page.texts(once: "All settings")
        #expect(!page.elements(role: .button, label: "Reset \(Constants.displayName)…").isEmpty)
        #expect(page.elements(role: .button, label: "Restart Menu Bar…").isEmpty, "Reset shows only its own tools")
    }
}
