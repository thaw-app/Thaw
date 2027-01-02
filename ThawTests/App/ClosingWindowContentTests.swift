//
//  ClosingWindowContentTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// Settings aborted when it was closed through Accessibility: its content went while AppKit was closing it.
@MainActor
@Suite("A closing window's content")
struct ClosingWindowContentTests {
    private func released(_ content: ClosingWindowContent) async -> Bool {
        for _ in 0 ..< 200 {
            if content.windows.isEmpty { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    @Test("Content outlasts the close itself, and then goes so its memory is freed")
    func heldThenReleased() async {
        let content = ClosingWindowContent()
        content.hold(.settings)
        content.hold(.settings)
        #expect(content.windows == [.settings])
        #expect(await released(content))
    }

    @Test("A window hidden mid-close still counts as having content")
    func appStateKeepsContent() async {
        let appState = AppState()
        #expect(!appState.isWindowOpen(.settings))
        appState.closingContent.hold(.settings)
        #expect(appState.isWindowOpen(.settings))
        #expect(await released(appState.closingContent))
        #expect(!appState.isWindowOpen(.settings))
    }

    @Test("Closing a tracked window keeps its content past the close, and then lets it go")
    func closingTrackedWindow() async {
        let appState = AppState()
        let window = NSWindow(
            contentRect: CGRect(x: -4000, y: -4000, width: 40, height: 40),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        appState.windowVisibilityChanged(id: .whatsNew, window: window)
        #expect(appState.openWindows == [.whatsNew])

        window.close()
        #expect(appState.openWindows.isEmpty)
        #expect(appState.isWindowOpen(.whatsNew))
        #expect(await released(appState.closingContent))
        #expect(!appState.isWindowOpen(.whatsNew))
        appState.windowVisibilityChanged(id: .whatsNew, window: nil)
    }
}
