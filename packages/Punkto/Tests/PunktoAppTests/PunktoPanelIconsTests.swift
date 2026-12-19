//
//  PunktoPanelIconsTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoApp
import Testing

@MainActor
struct PunktoPanelIconsTests {
    // Visible holds 0...6 in rows of three (0 1 2 / 3 4 5 / 6), Hidden holds 7...10 (7 8 9 / 10).
    private let grid = PanelIconGrid(perRow: 3, side: 32)

    private func step(_ index: Int, down: Bool) -> Int {
        index + grid.verticalStep(from: index, down: down, counts: [7, 4])
    }

    @Test
    func `Up and Down keep the column within a list`() {
        #expect(step(1, down: true) == 4)
        #expect(step(4, down: false) == 1)
        #expect(step(8, down: true) == 10)
    }

    @Test
    func `a shorter last row takes its last icon`() {
        #expect(step(5, down: true) == 6)
    }

    @Test
    func `past a list's edge the same column continues in the other list`() {
        #expect(step(6, down: true) == 7)
        #expect(step(8, down: false) == 6)
        #expect(step(7, down: false) == 6)
    }

    @Test
    func `the panel's outer edges stay put`() {
        #expect(step(1, down: false) == 1)
        #expect(step(10, down: true) == 10)
    }

    @Test
    func `an empty Hidden list leaves Down on the last row`() {
        #expect(grid.verticalStep(from: 5, down: true, counts: [7, 0]) == 1)
        #expect(grid.verticalStep(from: 6, down: true, counts: [7, 0]) == 0)
    }

    @Test
    func `the grid fits the panel's width and counts its rows`() {
        let underIcon = PanelIconGrid.placed(.underIcon)
        #expect(underIcon.perRow == 8 && underIcon.side == 32)
        #expect(underIcon.rows(0) == 0)
        #expect(underIcon.rows(8) == 1)
        #expect(underIcon.rows(9) == 2)
        let sidebar = PanelIconGrid.placed(.sidebar)
        #expect(sidebar.perRow == 7 && sidebar.side == 43, "a wider sidebar with larger cells")
        #expect(PanelMetrics.width(for: .sidebar) == 340 && PanelMetrics.width(for: .underIcon) == PanelMetrics.width)
    }

    @Test
    func `the panel lists one app per row until the icons are chosen`() throws {
        let suite = "PunktoPanelIconsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(PunktoSettings.appListLayout(in: defaults) == .list)
        defaults.set(PanelAppListLayout.icons.rawValue, forKey: PunktoSettings.appListLayoutKey)
        #expect(PunktoSettings.appListLayout(in: defaults) == .icons)
    }
}
