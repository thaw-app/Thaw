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

    /// The English text, whatever language the Mac running the tests uses.
    private static func english(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = Locale(identifier: "en")
        return String(localized: resource)
    }

    /// A label as the page draws it, in the language of the Mac running the tests.
    private static func shown(_ resource: LocalizedStringResource) -> String {
        String(localized: resource)
    }

    @Test("Each tool asks, confirms and fails in words of its own")
    func wordsOfItsOwn() {
        // The title is already a String in the Mac's language, so only its presence and difference are checked.
        let titles = Self.actions.map(\.confirmationTitle)
        let buttons = Self.actions.map { Self.english($0.confirmationButtonTitle) }
        let errors = Self.actions.map { Self.english($0.errorTitle) }
        let messages = Self.actions.map { Self.english($0.confirmationMessage) }
        for words in [titles, buttons, errors, messages] {
            #expect(words.allSatisfy { !$0.isEmpty })
            #expect(Set(words).count == Self.actions.count, "no two tools share \(words)")
        }
        #expect(errors.allSatisfy { $0.hasPrefix("Couldn’t") })
    }

    @Test("What each confirmation says it keeps or loses")
    func confirmationMessages() {
        func message(_ action: MaintenanceToolAction) -> String {
            Self.english(action.confirmationMessage)
        }
        #expect(message(.resetMenuBarLayoutPositions).contains("A backup is saved first"))
        #expect(message(.restartMenuBar).contains("Your layout is kept"))
        #expect(message(.resetSettings).contains("can't be undone"))
        #expect(message(.resetPermissions).contains("Accessibility and Screen Recording"))
        #expect(message(.enterReducedMode).contains(Self.english(ReducedModeOfferButton.consequence)))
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
        let titles = TroubleshootingTab.allCases.map { Self.english($0.title) }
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
        // The page localizes each label whole, ellipsis included, and some languages word it apart from the
        // confirmation, so only the English is held to the confirmation's button.
        let repairButtons: [(MaintenanceToolAction, LocalizedStringResource)] = [
            (.restartMenuBar, "Restart Menu Bar…"),
            (.resetMenuBarLayoutPositions, "Rebuild Saved Layout…"),
            (.resetPermissions, "Reset Permissions…"),
        ]
        for (action, label) in repairButtons {
            #expect(Self.english(label) == Self.english(action.confirmationButtonTitle) + "…")
        }
        func hasButton(_ label: String) -> Bool {
            !page.elements(role: .button, label: label).isEmpty
        }
        let restart = Self.shown("Restart Menu Bar…")
        let resetAll = Self.shown("Reset \(Constants.displayName)…")
        _ = await page.texts(once: Self.shown("Detailed logging"))

        appState.navigationState.requestedSettingsSection = "Repair"
        await page.settle { hasButton(restart) }
        for (_, label) in repairButtons {
            #expect(hasButton(Self.shown(label)), "Repair has \(Self.shown(label))")
        }
        #expect(hasButton(Self.shown("Restore Missing Items…")))
        #expect(!hasButton(resetAll), "Repair shows only its own tools")

        appState.navigationState.requestedSettingsSection = "Reset"
        await page.settle { hasButton(resetAll) }
        #expect(hasButton(resetAll))
        #expect(hasButton(Self.shown("Export Settings")) && hasButton(Self.shown("Import Settings")), "Export and Import sit beside the reset")
        #expect(!hasButton(restart), "Reset shows only its own tools")
    }
}
