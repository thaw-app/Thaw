//
//  PunktoBarSurfaceTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import SwiftUI
import Testing

/// The Punkto Bar and the panel follow the same switch.
@MainActor
struct PunktoBarSurfaceTests {
    private func middle(of surface: some ViewModifier, usesGlass: Bool) throws -> NSColor {
        let name = "org.thaw.punkto.tests.\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        store.set(usesGlass, forKey: PunktoSettings.usesGlassKey)
        let host = NSHostingView(rootView: Color.clear
            .frame(width: 40, height: 20)
            .modifier(surface)
            .defaultAppStorage(store))
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = CGRect(x: 0, y: 0, width: 40, height: 20)
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2))
    }

    @Test
    func `the bar is solid only with the glass off`() throws {
        let bar = PunktoBarSurface(shape: Rectangle())
        #expect(try middle(of: bar, usesGlass: false).alphaComponent == 1)
        #expect(try middle(of: bar, usesGlass: true) != middle(of: bar, usesGlass: false))
    }

    @Test
    func `the panel is solid with the glass off`() throws {
        #expect(try middle(of: PanelSurfaceFromSettings(), usesGlass: false).alphaComponent == 1)
    }
}

private struct PanelSurfaceFromSettings: ViewModifier {
    func body(content: Content) -> some View {
        content.panelGlass(in: Rectangle()).modifier(PunktoGlassChoice())
    }
}
