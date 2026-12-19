//
//  MenuBarPanelAppsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawUI

/// The arithmetic Thaw's icon pane and Punkto's panel share for their app lists.
@Suite("Panel app lists")
struct MenuBarPanelAppsTests {
    @Test("Up and Down over icons skip an empty list, keep the column, and stop at the outer edges", arguments: [
        // Three icons, none, then two, two to a line.
        ([3, 0, 2], 2, true, 1),
        ([3, 0, 2], 3, false, -1),
        ([3, 0, 2], 4, false, -2),
        ([3, 0, 2], 0, true, 2),
        ([3, 0, 2], 0, false, 0),
        ([3, 0, 2], 4, true, 0),
        ([0, 0], 0, true, 0),
    ])
    func verticalStep(counts: [Int], from index: Int, down: Bool, expected: Int) {
        #expect(PanelIconGrid(perRow: 2, side: 32).verticalStep(from: index, down: down, counts: counts) == expected)
    }

    // Four cells a row: a(1) b(3) / c(2) d(1) / e(3), since e doesn't fit the one cell left after d.
    @Test("Wide apps take their cells, start a row when they don't fit, and Up and Down go by their first column")
    func spans() {
        let grid = PanelIconGrid(perRow: 4, side: 43, maxSpan: 3)
        let spans = [1, 3, 2, 1, 3]
        #expect(grid.places(spans: spans).map { [$0.row, $0.column] } == [[0, 0], [0, 1], [1, 0], [1, 2], [2, 0]])
        #expect(grid.rows(spans: spans) == 3)
        let step = { (index: Int, down: Bool) in grid.verticalStep(from: index, down: down, spans: [spans]) }
        #expect(step(1, true) == 1, "b's first column is c's")
        #expect(step(3, true) == 1 && step(3, false) == -2, "d is under b and over e")
        #expect(step(4, false) == -2 && step(4, true) == 0)
        #expect(grid.verticalStep(from: 1, down: true, spans: [[1, 3], [3]]) == 1, "into the next list, the app over the same column")
    }

    // Seven cells a row: a(1) b(3) c(1) / d(3).
    @Test("A drop aimed before an app parts its row around it, and the pointer finds the app whose cells it's over")
    func partingAndPointing() {
        let grid = PanelIconGrid(perRow: 7, side: 43, maxSpan: 3)
        let spans = [1, 3, 1, 3]
        #expect(grid.origins(spans: spans).map(\.x) == [0, 45, 180, 0])
        #expect(grid.origins(spans: spans, partingAt: 1).map(\.x) == [-8, 53, 188, 0], "the next row stays")
        #expect(grid.index(at: CGPoint(x: 100, y: 10), spans: spans) == 1)
        #expect(grid.index(at: CGPoint(x: 44, y: 10), spans: spans) == 0, "the gap after a cell is the cell's")
        #expect(grid.index(at: CGPoint(x: 300, y: 10), spans: spans) == nil)
        #expect(grid.index(at: CGPoint(x: 50, y: 50), spans: spans) == 3)
    }

    @Test("A sidebar's cells hold a menu bar picture at its own size, and a wide one takes up to three")
    func sidebarCells() {
        let grid = PanelIconGrid.sidebar()
        #expect(grid.perRow == 7 && grid.side == 43)
        #expect(grid.span(forPicture: nil) == 1)
        #expect(grid.span(forPicture: CGSize(width: 22, height: 37)) == 1, "as tall as a notched menu bar")
        #expect(grid.span(forPicture: CGSize(width: 60, height: 24)) == 2)
        #expect(grid.span(forPicture: CGSize(width: 120, height: 24)) == 3)
        #expect(grid.span(forPicture: CGSize(width: 400, height: 24)) == 3, "wider still is drawn smaller")
        #expect(grid.span(forPicture: CGSize(width: 60, height: 78)) == 1, "a tall picture is fitted to the cell first")
        #expect(PanelIconGrid.sidebar(textSize: .extraLarge).side > grid.side)
        #expect(PanelIconGrid.underIcon.span(forPicture: CGSize(width: 120, height: 24)) == 1)
    }

    @Test("A drag carries every moving app, and a drop reads them back")
    @MainActor
    func payload() {
        let actions = PanelAppActions(
            isSelected: true, isFocused: false, moving: ["a", "b"], moveTitle: "Hide", lockReason: nil,
            select: { _ in }, move: {}, reorder: { _ in true }, nudge: { _ in }
        )
        #expect(PanelAppActions.ids(in: [actions.payload, "c"]) == ["a", "b", "c"])
        #expect(actions.canMove)
    }
}
