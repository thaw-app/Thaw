//
//  SettingsMissingRowsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

@MainActor
@Suite("Settings that gained rows", .serialized, .scratchDefaults)
struct SettingsMissingRowsTests {
    @Test("Simple Mode names a way back that works")
    func simpleModeHelp() {
        #expect(SimpleModeHowItWorks.show(showsIcon: true, showsOnClick: true).contains("icon to show"))
        let noIcon = SimpleModeHowItWorks.show(showsIcon: false, showsOnClick: true)
        #expect(!noIcon.contains("icon to show"))
        #expect(noIcon.contains("empty part of the menu bar"))
        #expect(SimpleModeHowItWorks.show(showsIcon: false, showsOnClick: false).contains("shortcut"))
    }

    @Test("The way back follows what a click on the icon does")
    func simpleModeHelpFollowsTheClick() {
        #expect(SimpleModeHowItWorks.show(showsIcon: true, showsOnClick: true, iconClick: .swap).contains("swap"))
        #expect(SimpleModeHowItWorks.show(showsIcon: true, showsOnClick: true, iconClick: .search).contains("empty part of the menu bar"))
        #expect(SimpleModeHowItWorks.show(showsIcon: true, showsOnClick: false, iconClick: .search).contains("search"))
        #expect(SimpleModeHowItWorks.show(showsIcon: false, showsOnClick: false, iconClick: .swap).contains("shortcut"))

        let settings = AppState().settings
        settings.general.showThawIcon = true
        settings.visibility.swapOnThawIconClick = true
        #expect(SimpleModeHowItWorks.show(settings: settings).contains("swap"))
    }

    @Test("The page with the picture teaches the drag there first, and ⌘-dragging second")
    func simpleModeTeachesThePicture() throws {
        let text = SimpleModeHowItWorks.hideInPicture
        let below = try #require(text.range(of: "below"))
        let command = try #require(text.range(of: "⌘"))
        #expect(below.lowerBound < command.lowerBound)
        #expect(SimpleModeHowItWorks.hide.contains("⌘"), "the welcome has no picture to drag in")
    }

    @Test("With the Dock icon off, a window you open only activates Thaw")
    func dockIconPolicy() {
        #expect(AppState.userWindowActivationPolicy(showDockIcon: true) == .regular)
        #expect(AppState.userWindowActivationPolicy(showDockIcon: false) == nil)
    }

    @Test("Thaw 2's stored Dock icon choice is read, and on when never set")
    func dockIconStoredValue() {
        #expect(AppState.storedShowDockIconWithSettings, "on by default, as Thaw 3 has behaved")
        Defaults.store.set(false, forKey: "ShowDockIconWithSettings")
        #expect(!AppState.storedShowDockIconWithSettings)
        let general = GeneralSettings()
        general.loadInitialState()
        #expect(!general.showDockIconWithSettings)
    }

    @Test("A chosen display that is disconnected stays listed, so the picker shows it")
    func disconnectedDisplayStaysListed() {
        let gone = RecordingWatchScreen.display(uuid: "GONE-DISPLAY")
        let choices = RecordingAlertRows.screenChoices(current: gone)
        #expect(choices.first?.choice == .screenWithPointer)
        #expect(choices.contains { $0.choice == gone })
        #expect(RecordingAlertRows.screenChoices(current: .mainDisplay).filter { $0.choice == .mainDisplay }.count == 1)
    }
}
