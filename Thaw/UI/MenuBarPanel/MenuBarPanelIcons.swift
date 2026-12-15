//
//  MenuBarPanelIcons.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

// The icon layout's grid and the arrow keys' steps through it, which Thaw's icon pane and Punkto's panel share.
// Punkto compiles this file through a link in packages/Punkto/Sources/PunktoApp/Shared.

/// The icon layout's grid: rows of square cells, filled left to right. An app takes as many cells as its picture
/// needs, up to maxSpan, and starts the next row when the last one has too few left.
nonisolated struct PanelIconGrid: Equatable {
    static let gap = ThawSpacing.hairline
    /// Between a picture and its cell's sides. Above and below it, only the gap, so a picture as tall as a notched
    /// menu bar still fits a sidebar's cell at its own size.
    static let pictureInset = ThawSpacing.tight
    /// How far the apps on either side of a drop move apart.
    static let part = ThawSpacing.base

    let perRow: Int
    /// A cell's width and height.
    let side: CGFloat
    /// The most cells one app takes.
    let maxSpan: Int

    init(perRow: Int, side: CGFloat, maxSpan: Int = 1) {
        self.perRow = max(perRow, 1)
        self.side = side
        self.maxSpan = min(max(maxSpan, 1), self.perRow)
    }

    /// Under the icon: an app a cell, as many 32-point cells as fit.
    static let underIcon: PanelIconGrid = {
        let cell: CGFloat = 32
        return PanelIconGrid(perRow: Int((PanelMetrics.width - 2 * ThawSpacing.inset + gap) / (cell + gap)), side: cell)
    }()

    /// A sidebar: as many cells as fit at least 42 points at the default text size, sharing out what's left so
    /// the rows end nearly flush, and a clock or a readout with its words takes up to three.
    static func sidebar(textSize: ThawTextSize = .default) -> PanelIconGrid {
        let room = PanelMetrics.sidebarWidth - 2 * ThawSpacing.inset
        let perRow = max(Int((room + gap) / (textSize.scaled(42) + gap)), 1)
        // Whole points, so a picture drawn at its own size lands on the pixel grid.
        let side = ((room - CGFloat(perRow - 1) * gap) / CGFloat(perRow)).rounded(.down)
        return PanelIconGrid(perRow: perRow, side: side, maxSpan: 3)
    }

    static func placed(_ placement: PanelPlacement, textSize: ThawTextSize = .default) -> PanelIconGrid {
        placement == .sidebar ? sidebar(textSize: textSize) : underIcon
    }

    /// Where an app sits: its row, its first column and how many cells it takes.
    struct Place: Equatable {
        let row: Int
        let column: Int
        let span: Int
    }

    /// The width of an app span cells wide.
    func width(of span: Int) -> CGFloat {
        CGFloat(span) * side + CGFloat(span - 1) * Self.gap
    }

    /// The room a picture has in an app span cells wide.
    func pictureBox(span: Int) -> CGSize {
        CGSize(width: width(of: span) - 2 * Self.pictureInset, height: side - 2 * Self.gap)
    }

    /// The cells an app takes for a picture of size: as few as hold it, once a picture taller than a cell is scaled
    /// down to fit. A picture wider than maxSpan holds is drawn smaller. One for an unknown size.
    func span(forPicture size: CGSize?) -> Int {
        guard let size, size.width > 0, size.height > 0 else { return 1 }
        let width = size.width * min(1, pictureBox(span: 1).height / size.height)
        return (1 ... maxSpan).first { pictureBox(span: $0).width >= width } ?? maxSpan
    }

    /// Where each app goes, in order.
    func places(spans: [Int]) -> [Place] {
        var row = 0
        var column = 0
        return spans.map { wanted in
            let span = min(max(wanted, 1), perRow)
            if column + span > perRow {
                row += 1
                column = 0
            }
            defer { column += span }
            return Place(row: row, column: column, span: span)
        }
    }

    func rows(spans: [Int]) -> Int {
        places(spans: spans).last.map { $0.row + 1 } ?? 0
    }

    /// Where each app's top left goes, from the grid's top left. With a drop aimed before the app at target, the apps
    /// on either side of it in its row move apart to make room.
    func origins(spans: [Int], partingAt target: Int? = nil) -> [CGPoint] {
        let places = places(spans: spans)
        let step = side + Self.gap
        return places.indices.map { index in
            var x = CGFloat(places[index].column) * step
            if let target, places.indices.contains(target), places[target].row == places[index].row {
                x += index < target ? -Self.part : Self.part
            }
            return CGPoint(x: x, y: CGFloat(places[index].row) * step)
        }
    }

    /// The app under point, from the grid's top left. The gap after a cell counts as the cell's, so a pointer
    /// crossing it stays on an app.
    func index(at point: CGPoint, spans: [Int]) -> Int? {
        guard point.x >= 0, point.y >= 0 else { return nil }
        let step = side + Self.gap
        let row = Int(point.y / step)
        let column = Int(point.x / step)
        return places(spans: spans).firstIndex { $0.row == row && $0.column <= column && column < $0.column + $0.span }
    }

    /// Rows for count apps a cell each.
    func rows(_ count: Int) -> Int {
        rows(spans: Array(repeating: 1, count: count))
    }

    /// Up or Down from the app at index, counting through lists of spans top to bottom: the app a row away that
    /// covers the same first column, or that row's last app when the row ends sooner, and past a list's edge the
    /// next list with apps. Zero at the outer edges.
    func verticalStep(from index: Int, down: Bool, spans lists: [[Int]]) -> Int {
        let counts = lists.map(\.count)
        let starts = counts.indices.map { counts[..<$0].reduce(0, +) }
        guard let list = counts.indices.last(where: { starts[$0] <= index && counts[$0] > 0 }),
              index < starts[list] + counts[list]
        else { return 0 }
        let here = places(spans: lists[list])
        let place = here[index - starts[list]]
        if let found = Self.app(in: here, row: place.row + (down ? 1 : -1), column: place.column) {
            return starts[list] + found - index
        }
        let neighbours = down ? counts.indices.filter { $0 > list } : counts.indices.filter { $0 < list }.reversed()
        guard let next = neighbours.first(where: { counts[$0] > 0 }) else { return 0 }
        let there = places(spans: lists[next])
        let row = down ? 0 : there[there.count - 1].row
        return Self.app(in: there, row: row, column: place.column).map { starts[next] + $0 - index } ?? 0
    }

    /// The same for lists of counts apps a cell each.
    func verticalStep(from index: Int, down: Bool, counts: [Int]) -> Int {
        verticalStep(from: index, down: down, spans: counts.map { Array(repeating: 1, count: $0) })
    }

    /// The app in row whose cells reach column, or the row's last app when the row ends before it. Nil for no row.
    private static func app(in places: [Place], row: Int, column: Int) -> Int? {
        let inRow = places.indices.filter { places[$0].row == row }
        return inRow.first { places[$0].column + places[$0].span > column } ?? inRow.last
    }
}

/// How many cells an app in a PanelIconGridLayout takes.
nonisolated struct PanelIconSpan: LayoutValueKey {
    static let defaultValue = 1
}

/// Whether a drag of apps is over an app in a PanelIconGridLayout, to land before it.
nonisolated struct PanelIconDropTarget: LayoutValueKey {
    static let defaultValue = false
}

/// Apps on a PanelIconGrid, each as wide as its PanelIconSpan and a cell tall.
struct PanelIconGridLayout: Layout {
    let grid: PanelIconGrid
    /// Whether the apps on either side of a PanelIconDropTarget move apart.
    var parts = false

    func sizeThatFits(proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let rows = grid.rows(spans: subviews.map { $0[PanelIconSpan.self] })
        let height = rows > 0 ? CGFloat(rows) * grid.side + CGFloat(rows - 1) * PanelIconGrid.gap : 0
        return CGSize(width: grid.width(of: grid.perRow), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let spans = subviews.map { $0[PanelIconSpan.self] }
        let target = parts ? subviews.firstIndex { $0[PanelIconDropTarget.self] } : nil
        for (index, origin) in grid.origins(spans: spans, partingAt: target).enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: grid.width(of: spans[index]), height: grid.side)
            )
        }
    }
}

/// Apps on a grid, as PanelAppIcons, under one hover highlight that slides from app to app. While a drag of apps
/// is over one, the apps on either side move apart. Under Reduce Motion nothing slides or moves apart. As with
/// PointerHover, an app the keys or a new list slide under a resting pointer isn't highlighted.
struct PanelIconGridView<Content: View>: View {
    let grid: PanelIconGrid
    /// Each app's cells, in the order content lists the apps.
    let spans: [Int]
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pointerRest) private var rest
    /// The app under the pointer, or the last one while the highlight fades.
    @State private var hovered: Int?
    @State private var isHovering = false
    /// Whether the highlight moves to the next app, rather than appearing there as the pointer comes in.
    @State private var slides = false

    var body: some View {
        PanelIconGridLayout(grid: grid, parts: !reduceMotion) {
            content
        }
        .background(alignment: .topLeading) {
            highlight
        }
        .onContinuousHover { phase in
            switch phase {
            case let .active(point) where rest?.hasMoved() ?? true: hover(grid.index(at: point, spans: spans))
            case .active, .ended: hover(nil)
            }
        }
    }

    @ViewBuilder
    private var highlight: some View {
        if let hovered, spans.indices.contains(hovered) {
            let origin = grid.origins(spans: spans)[hovered]
            RowHighlight(isHovered: true, horizontalInset: 0)
                .frame(width: grid.width(of: grid.places(spans: spans)[hovered].span), height: grid.side)
                .offset(x: origin.x, y: origin.y)
                .animation(slides && !reduceMotion ? ThawMotion.quick : nil, value: hovered)
                .opacity(isHovering ? 1 : 0)
                .thawAnimation(ThawMotion.quick, value: isHovering, reduced: .fade)
                .allowsHitTesting(false)
        }
    }

    private func hover(_ index: Int?) {
        guard index != (isHovering ? hovered : nil) else { return }
        slides = isHovering && index != nil
        if let index {
            hovered = index
        }
        isHovering = index != nil
    }
}

nonisolated extension PanelMetrics {
    /// An empty list stays tall enough to drop onto.
    static let dropTargetHeight: CGFloat = 52
}
