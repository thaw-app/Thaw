//
//  TroubleshootingSymptomsRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import Testing
@testable import Thaw

/// Troubleshooting's symptom list, drawn off screen in the app against an AppState that is never started,
/// so the checks read a menu bar Thaw hasn't seen yet and nothing on screen changes.
@MainActor
@Suite("Troubleshooting symptoms rendering", .serialized, .scratchDefaults)
struct TroubleshootingSymptomsRenderTests {
    @Test("The symptoms lead the page, and one opens its checks in place and goes back", arguments: [false, true])
    func symptoms(simpleMode: Bool) async throws {
        let appState = AppState()
        let page = OffscreenRender(
            settingsPage: ToolsSettingsPane(settings: appState.settings.tools, remote: nil).environment(\.settingsSimpleMode, simpleMode),
            appState: appState,
            size: CGSize(width: 760, height: 2000)
        )
        let texts = await page.texts(once: "Detailed logging")
        let symptoms = TroubleshootingSymptom.allCases.map { String(localized: $0.title) }
        #expect(symptoms.allSatisfy(texts.contains))
        let heading = try #require(texts.firstIndex(of: "What's happening?"))
        let logging = try #require(texts.firstIndex { $0.contains("Detailed logging") })
        #expect(heading < logging, "the symptoms come before Diagnostics")

        try page.press(symptoms[0])
        // No item has been read yet, which the checks say rather than passing.
        #expect(await page.settle { page.shows("doesn't see any menu bar items yet") })
        #expect(!page.texts().contains(symptoms[1]), "the checks show in place of the list")
        #expect(!page.elements(role: .button, label: String(localized: TroubleshootingAction.layout.title)).isEmpty)

        try page.press("All Symptoms")
        #expect(await page.settle { page.texts().contains(symptoms[1]) })
    }
}
