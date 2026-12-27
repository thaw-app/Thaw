//
//  WidgetsViewRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
import ThawModuleTestSupport
@testable import WidgetsCore

/// The icon builder draws in both reading modes, offscreen, against scratch settings.
@MainActor
@Suite("Widgets builder rendering")
struct WidgetsViewRenderTests {
    private let suites = ScratchSuites(prefix: "WidgetsViewRenderTests")

    private func draw(live: Bool) throws {
        let defaults = try #require(suites.make())
        defaults.set(live, forKey: WidgetKeys.live)
        let controller = StatusIconWidgetController(defaults: defaults, publisher: RecordingPublisher())
        let host = NSHostingView(rootView: WidgetsView(controller: controller, overview: WidgetsOverview(controller: controller), tab: .icon))
        host.frame = CGRect(x: 0, y: 0, width: 520, height: 1400)
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let bytes = try #require(bitmap.bitmapData)
        #expect(UnsafeBufferPointer(start: bytes, count: bitmap.bytesPerRow * bitmap.pixelsHigh).contains { $0 != 0 })
    }

    @Test("The builder draws with live readings and with sample readings")
    func drawsBothModes() throws {
        try draw(live: true)
        try draw(live: false)
    }
}
