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

    /// Swap and Zen Mode with their combinations claimed. The caller gives them back with disable().
    private func registeredHotkeys(in appState: AppState) throws -> [Hotkey] {
        let settings = appState.settings.hotkeys
        settings.performSetup(with: appState)
        let hotkeys = try Self.combinations.map { action, combination in
            let hotkey = try #require(settings.hotkey(withAction: action))
            hotkey.keyCombination = combination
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

    @Test("A recording whose window closes brings the shortcuts back, but a panel closing doesn't")
    func windowClosesWhileRecording() throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer { hotkeys.forEach { $0.disable() } }

        hotkeys[0].setRecording(true)
        close(NSPanel(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true))
        let stillDown = hotkeys.allSatisfy(\.isStandingDown)
        #expect(stillDown, "an alert or panel holds no recorder")
        close(NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true))
        #expect(areWorking(hotkeys))
    }

    @Test("A shortcut one recorder just set stays released while another recorder listens")
    func setWhileAnotherListens() throws {
        let appState = AppState()
        let hotkeys = try registeredHotkeys(in: appState)
        defer { hotkeys.forEach { $0.disable() } }

        hotkeys.forEach { $0.setRecording(true) }
        hotkeys[0].keyCombination = Self.combinations[hotkeys[0].action]
        hotkeys[0].setRecording(false)
        #expect(hotkeys.allSatisfy { $0.isStandingDown && $0.isEnabled })
        hotkeys[1].setRecording(false)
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
