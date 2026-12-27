//
//  MenuBarPanelGlassTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw

/// The surface behind Thaw's icon pane and Punkto's panel: glass, or solid once Punkto's setting turns the glass off.
@MainActor
@Suite("Menu bar panel glass")
struct MenuBarPanelGlassTests {
    @Test("A panel is glass unless its app says otherwise, so Thaw's icon pane stays glass")
    func glassByDefault() {
        #expect(EnvironmentValues().panelUsesGlass)
    }

    @Test("Without glass the surface is solid, whatever macOS and the accessibility settings are", arguments: [false, true], [false, true])
    func solid(hasControlCenterGlass: Bool, accessibility: Bool) {
        #expect(PanelSurface.choose(
            usesGlass: false,
            hasControlCenterGlass: hasControlCenterGlass,
            reduceTransparency: accessibility,
            increasedContrast: accessibility
        ) == .solid)
    }

    @Test("Glass is Control Center's where macOS has it, and the standard one under Reduce Transparency or Increase Contrast", arguments: [
        // has it, Reduce Transparency, Increase Contrast, surface
        (true, false, false, PanelSurface.controlCenter),
        (false, false, false, .standard),
        (true, true, false, .standard),
        (true, false, true, .standard),
    ])
    func glass(hasControlCenterGlass: Bool, reduceTransparency: Bool, increasedContrast: Bool, surface: PanelSurface) {
        #expect(PanelSurface.choose(
            usesGlass: true,
            hasControlCenterGlass: hasControlCenterGlass,
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        ) == surface)
    }

    @Test("A solid panel lays out at the same size as a glass one")
    func sameSize() {
        func size(usesGlass: Bool) -> CGSize {
            NSHostingView(rootView: Color.clear
                .frame(width: 120, height: 80)
                .panelGlass(in: PanelMetrics.cardShape)
                .environment(\.panelUsesGlass, usesGlass)).fittingSize
        }
        #expect(size(usesGlass: false) == CGSize(width: 120, height: 80))
        #expect(size(usesGlass: true) == size(usesGlass: false))
    }

    @Test("A window's backdrop is glass or an opaque material, holds the content and grows with the window", arguments: [false, true])
    func backdrop(usesGlass: Bool) throws {
        let content = NSView()
        let shape = MenuBarPanelWindow.backdrop(around: content, cornerRadius: 16, usesGlass: usesGlass)
        let backdrop = try #require(shape.subviews.first)
        #expect((backdrop is NSGlassEffectView) == usesGlass)
        #expect((backdrop as? NSVisualEffectView)?.material == (usesGlass ? nil : .windowBackground))
        #expect(content.isDescendant(of: backdrop))
        #expect(shape.layer?.cornerRadius == 16)
        shape.setFrameSize(NSSize(width: 300, height: 100))
        #expect(backdrop.frame.size == NSSize(width: 300, height: 100))
    }
}
