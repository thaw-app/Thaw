//
//  HotkeyStandDownTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// Thaw's shortcuts in the app while one of its recorders listens, against an AppState whose shortcuts alone are
/// set up. These claim real combinations that no other test uses.
@MainActor
@Suite("Shortcuts stand down while a recorder listens", .serialized, .scratchDefaults)
struct HotkeyStandDownTests {
    private static let combinations: [HotkeyAction: KeyCombination] = [
        .toggleSwap: KeyCombination(key: .f18, modifiers: [.command, .option, .control, .shift]),
        .toggleZenMode: KeyCombination(key: .f19, modifiers: [.command, .option, .control, .shift]),
    ]

    /// Swap, then Zen Mode, with their combinations claimed. The caller gives them back with disable().
    private func registeredHotkeys(in appState: AppState) throws -> [Hotkey] {
        let settings = appState.settings.hotkeys
        settings.performSetup(with: appState)
        let hotkeys = try [HotkeyAction.toggleSwap, .toggleZenMode].map { action in
            let hotkey = try #require(settings.hotkey(withAction: action))
            hotkey.keyCombination = Self.combinations[action]
            return hotkey
        }
        let claimed = hotkeys.allSatisfy(\.isEnabled)
        try #require(claimed, "macOS gave Thaw both combinations")
        return hotkeys
    }

    private func areWorking(_ hotkeys: [Hotkey]) -> Bool {
        hotkeys.allSatisfy { $0.isEnabled && !$0.isStandingDown }
    }

    private func close(_ window: NSWindow) {
        window.isReleasedWhenClosed = false
        window.close()
    }

    @Test("While a recorder listens every shortcut stands down, still reading as set, and Cancel brings them back")
    func cancelledRecorder() async throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer { hotkeys.forEach { $0.disable() } }
        let layoutWindow = try #require(appState.settings.hotkeys.hotkey(withAction: .toggleLayoutWindow))
        let recorder = OffscreenRender(HotkeyRecorder(hotkey: layoutWindow) { Text(verbatim: "Layout window") }, size: CGSize(width: 400, height: 60))
        await recorder.settle { !recorder.elements(role: .button, label: "Record Shortcut").isEmpty }

        try recorder.press("Record Shortcut")
        #expect(hotkeys.allSatisfy { $0.isStandingDown && $0.isEnabled })
        await recorder.settle { !recorder.elements(role: .button, label: "Cancel").isEmpty }
        try recorder.press("Cancel")
        #expect(areWorking(hotkeys))
    }

    private func window() -> NSWindow {
        NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
    }

    @Test("A recording whose window closes brings the shortcuts back, but another window or a panel closing doesn't")
    func windowClosesWhileRecording() throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer { hotkeys.forEach { $0.disable() } }

        let recorderWindow = window()
        hotkeys[0].setRecording(true, in: recorderWindow)
        close(window())
        let leftAlone = hotkeys.allSatisfy(\.isStandingDown)
        #expect(leftAlone, "the recorder's window is still open")
        close(recorderWindow)
        #expect(areWorking(hotkeys))

        hotkeys[0].setRecording(true, in: nil)
        close(NSPanel(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true))
        let stillDown = hotkeys.allSatisfy(\.isStandingDown)
        #expect(stillDown, "an alert or panel holds no recorder")
        close(window())
        #expect(areWorking(hotkeys), "with no window known, any titled one closing ends it")
    }

    @Test("A shortcut that is set or registered while a recorder listens stays released until the last one stops")
    func registeredWhileListening() throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer { hotkeys.forEach { $0.disable() } }
        let allReleased = { hotkeys.allSatisfy { $0.isStandingDown && $0.isEnabled } }

        hotkeys.forEach { $0.setRecording(true) }
        hotkeys[0].keyCombination = Self.combinations[hotkeys[0].action]
        #expect(allReleased(), "the recorder's own new combination")
        hotkeys[1].enable()
        #expect(allReleased(), "one registered by something else")
        hotkeys[0].setRecording(false)
        #expect(allReleased(), "another recorder still listens")
        hotkeys[1].setRecording(false)
        #expect(areWorking(hotkeys))
    }

    @Test("A shortcut switched off while a recorder listens stays off when the recorder stops")
    func disabledWhileListening() throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer { hotkeys.forEach { $0.disable() } }

        hotkeys[0].setRecording(true)
        hotkeys[1].disable()
        hotkeys[0].setRecording(false)
        #expect(areWorking([hotkeys[0]]))
        #expect(!hotkeys[1].isEnabled)
    }

    @Test("Recorders in the app and in the settings process keep the shortcuts released until both have stopped")
    func recordersInBothProcesses() throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer { hotkeys.forEach { $0.disable() } }
        let allReleased = { hotkeys.allSatisfy { $0.isStandingDown && $0.isEnabled } }
        let relay = SettingsHotkeysRelay(app: .live(appState), standDown: appState.settings.hotkeys.standDown)
        let inSettings = { (isRecording: Bool) in
            let target = HotkeysSettingsLink.Target(kind: .action, id: HotkeyAction.toggleZenMode.rawValue)
            relay.setRecording(HotkeysSettingsLink.Recording(target: target, isRecording: isRecording))
        }

        hotkeys[0].setRecording(true)
        inSettings(true)
        hotkeys[0].setRecording(false)
        #expect(allReleased(), "the one in Settings still listens")
        inSettings(false)
        #expect(areWorking(hotkeys))

        inSettings(true)
        hotkeys[0].setRecording(true)
        relay.processEnded()
        #expect(allReleased(), "the app's own recorder outlives the settings process")
        hotkeys[0].setRecording(false)
        #expect(areWorking(hotkeys))
    }

    @Test("Standing down saves nothing, so after quitting mid-recording a relaunch claims every shortcut again")
    func relaunchAfterQuittingMidRecording() throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer {
            hotkeys[0].setRecording(false)
            hotkeys.forEach { $0.disable() }
        }
        let saved = HotkeyBindingStore.actions.rawBindings()
        hotkeys[0].setRecording(true)
        let released = hotkeys.allSatisfy(\.isStandingDown)
        #expect(released)
        #expect(HotkeyBindingStore.actions.rawBindings() == saved)

        let relaunched = AppState()
        relaunched.settings.hotkeys.performSetup(with: relaunched)
        let again = Self.combinations.keys.compactMap(relaunched.settings.hotkeys.hotkey(withAction:))
        defer { again.forEach { $0.disable() } }
        #expect(again.allSatisfy { $0.keyCombination == Self.combinations[$0.action] })
        #expect(areWorking(again))
    }
}
