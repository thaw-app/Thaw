//
//  HiddenItemsPlacementRowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

@MainActor
@Suite("Where hidden items appear on Visibility and the Thaw Bar page", .serialized, .scratchDefaults)
struct HiddenItemsPlacementRowTests {
    private typealias Display = DisplaySettingsManager.DisplayInfo

    private static let studio = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    private static let desk = "11111111-2222-3333-4444-555555555555"

    private let builtIn = Display(id: "built-in", displayID: 1, name: "Built-in", hasNotch: true, isConnected: true)
    private let external = Display(id: "external", displayID: 2, name: "External", hasNotch: false, isConnected: true)
    private let saved = Display(id: "saved", displayID: nil, name: "Saved", hasNotch: false, isConnected: false)

    @Test("The cards edit the display asked for, else the one Settings is on, else the first connected one")
    func editedDisplay() {
        let displays = [saved, builtIn, external]
        #expect(HiddenItemsPlacementRow.editedDisplay(requested: "saved", settingsDisplayID: 2, in: displays)?.id == "saved")
        #expect(HiddenItemsPlacementRow.editedDisplay(requested: nil, settingsDisplayID: 2, in: displays)?.id == "external")
        #expect(HiddenItemsPlacementRow.editedDisplay(requested: "gone", settingsDisplayID: nil, in: displays)?.id == "built-in")
        #expect(HiddenItemsPlacementRow.editedDisplay(requested: nil, settingsDisplayID: nil, in: [saved])?.id == "saved")
        #expect(HiddenItemsPlacementRow.editedDisplay(requested: nil, settingsDisplayID: 1, in: []) == nil)
    }

    @Test("The note says this display for the one Settings is on or the only one, and names any other")
    func noteTarget() {
        #expect(HiddenItemsPlacementRow.noteTarget(for: external, settingsDisplayID: 2, displayCount: 3) == .thisDisplay)
        #expect(HiddenItemsPlacementRow.noteTarget(for: saved, settingsDisplayID: 2, displayCount: 3) == .display("Saved"))
        #expect(HiddenItemsPlacementRow.noteTarget(for: saved, settingsDisplayID: nil, displayCount: 1) == .thisDisplay)
    }

    @Test("The arrow keys stop at the first and last card")
    func cardNeighbors() {
        #expect(PictureCard.neighbor(of: false, step: 1, in: [false, true]) == true)
        #expect(PictureCard.neighbor(of: false, step: -1, in: [false, true]) == false)
        #expect(PictureCard.neighbor(of: true, step: 1, in: [false, true]) == true)
    }

    @Test(
        "Opened on a display, Visibility and the Thaw Bar page set that display and name it",
        arguments: [
            (false, "When you reveal them, hidden items appear in the menu bar on Desk."),
            (true, "Desk is disconnected. You can still edit its saved configuration; it applies when this display reconnects."),
        ]
    )
    func opensOnRequestedDisplay(thawBarPage: Bool, naming: String) async throws {
        let directory = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: directory) }
        let appState = ProfileManager.$directoryOverride.withValue(directory) { AppState() }
        let settings = appState.settings.displaySettings
        settings.knownDisplays[Self.studio] = KnownDisplay(name: "Studio", hasNotch: false)
        settings.knownDisplays[Self.desk] = KnownDisplay(name: "Desk", hasNotch: false)
        appState.navigationState.requestedSettingsSelection = .display(Self.desk)

        let page = OffscreenRender(
            settingsPage: thawBarPage
                ? AnyView(ThawBarSettingsPane(displaySettings: settings))
                : AnyView(MenuBarAccessPane(settings: appState.settings.visibility)),
            appState: appState,
            size: CGSize(width: 760, height: 1600)
        )
        await page.settle { page.texts().contains(naming) }
        #expect(page.texts().contains(naming))
        #expect(appState.navigationState.requestedSettingsSelection == nil, "the page takes the display")
        // Only Visibility has a display's cards; the Thaw Bar page keeps the template's.
        guard !thawBarPage else { return }

        OffscreenAccessibility.press(try #require(page.elements(role: .radioButton, label: "In the \(Constants.displayName) Bar").first))
        await page.settle { settings.configuration(forUUID: Self.desk).useThawBar }
        #expect(settings.configuration(forUUID: Self.desk).useThawBar)
        #expect(!settings.configuration(forUUID: Self.studio).useThawBar, "Studio keeps its own setting")
    }
}
