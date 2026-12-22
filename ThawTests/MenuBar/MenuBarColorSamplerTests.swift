//
//  MenuBarColorSamplerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Without both windows there is no strip to sample, and nothing is captured.
@Suite("Menu bar color sampler")
struct MenuBarColorSamplerTests {
    @Test("Without the menu bar's window, or without the wallpaper behind it, there is no sample")
    func missingWindowsGiveNoSample() async throws {
        let display = CGMainDisplayID()
        let frame = CGDisplayBounds(display)
        let menuBar = WindowInfo(
            windowID: 1,
            ownerPID: 0,
            bounds: CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: 24),
            layer: Int(CGWindowLevelForKey(.mainMenuWindow)),
            title: "Menubar",
            ownerName: "Window Server"
        )
        try #require(WindowInfo.menuBarWindow(from: [menuBar], for: display) != nil)

        let withoutWindows = await MenuBarColorSampler.captureStrip(for: display, from: [])
        let withoutWallpaper = await MenuBarColorSampler.captureStrip(for: display, from: [menuBar])

        #expect(withoutWindows == nil)
        #expect(withoutWallpaper == nil)
    }
}
