//
//  ThawBarContentViewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
@testable import ThawBar

/// The Thaw Bar's content in each layout and empty state, hosted off screen.
@MainActor
@Suite("Thaw Bar content", .serialized, .scratchDefaults)
struct ThawBarContentViewTests {
    private typealias World = LayoutEditorWorld

    @MainActor
    private final class Harness {
        let world = World()
        let focus = ThawBarKeyboardFocus()
        let screen: NSScreen
        /// Kept here, because the bar's views hold their host weakly where it matters.
        let host: ThawBarAppHost

        init() throws {
            screen = try #require(NSScreen.main)
            host = ThawBarAppHost(appState: world.appState)
        }

        func use(_ layout: ThawBarLayout, columns: Int = 2, itemScale: Double = 1, names: Bool = false) throws {
            let uuid = try #require(Bridging.getDisplayUUIDString(for: screen.displayID))
            world.appState.settings.displaySettings.updateConfiguration(forDisplayUUID: uuid) {
                $0.withThawBarLayout(layout).withGridColumns(columns).withThawBarItemScale(itemScale).withThawBarShowsItemNames(names)
            }
        }

        func view(_ section: MenuBarSection.Name, folderMembers: [String]? = nil, isOpen: Bool = true) -> ThawBarContentView {
            ThawBarContentView(
                host: host,
                source: ThawBarItemSource(appState: world.appState, section: section, folderMembers: folderMembers),
                keyboardFocus: focus,
                panel: nil,
                screen: screen,
                section: section,
                isOpen: isOpen
            )
        }

        func render(_ section: MenuBarSection.Name, folderMembers: [String]? = nil, isOpen: Bool = true) -> OffscreenRender<some View> {
            OffscreenRender(view(section, folderMembers: folderMembers, isOpen: isOpen), size: CGSize(width: 400, height: 300))
        }
    }

    /// The view's pixels once two readings a tenth of a second apart agree, so a row that fades in
    /// is read after its fade. Fails when the view is still changing at the deadline.
    private func settledPixels(of render: OffscreenRender<some View>, within timeout: Duration = .seconds(10)) async throws -> Data {
        let deadline = ContinuousClock.now + timeout
        var last = try render.pixels()
        while ContinuousClock.now < deadline {
            await render.settle(within: .milliseconds(100)) { false }
            let next = try render.pixels()
            if next == last {
                return next
            }
            last = next
        }
        Issue.record("the view was still changing at the deadline")
        return last
    }

    @Test("The keyboard highlight follows the item count and maps arrows to the layout", arguments: ThawBarLayout.allCases)
    func keyboardFollowsLayout(layout: ThawBarLayout) async throws {
        let harness = try Harness()
        try harness.use(layout, columns: 2)
        let items = ["Alpha", "Beta", "Gamma"].map(World.item)
        harness.world.seat(items, in: .hidden)
        let render = harness.render(.hidden)
        await render.settle(within: .seconds(5)) {
            harness.focus.begin()
            return harness.focus.index == 0
        }
        #expect(harness.focus.index == 0, "three items give the keyboard a first item to land on")

        // Down moves one row: one item in a column, two in a two-column grid, nothing in a row.
        harness.focus.move(dx: 0, dy: 1)
        let expected = switch layout {
        case .horizontal, .split: 0
        case .vertical, .list: 1
        case .grid: 2
        }
        #expect(harness.focus.index == expected)
        #expect(try render.pixels().contains { $0 != 0 }, "the bar draws its chrome and items")
    }

    @Test("Names make each row taller and leave the bar's corners alone, and there are none inside the menu bar", arguments: [
        ThawBarLayout.horizontal, .vertical, .grid, .split,
    ])
    func names(layout: ThawBarLayout) async throws {
        let harness = try Harness()
        harness.world.seat(["Alpha", "Beta", "Gamma"].map(World.item), in: .hidden)
        try harness.use(layout, columns: 2)
        let plain = harness.view(.hidden)
        let (plainRow, plainCorners) = (plain.itemRowHeight, plain.cornerHeight)
        let plainPixels = try await settledPixels(of: harness.render(.hidden))

        try harness.use(layout, columns: 2, names: true)
        var named = harness.view(.hidden)
        #expect(named.itemRowHeight > plainRow)
        #expect(named.barHeight >= named.itemRowHeight, "the row fits its names")
        #expect(named.cornerHeight == plainCorners)
        #expect(try await settledPixels(of: harness.render(.hidden)) != plainPixels)

        named.isInMenuBar = true
        #expect(named.itemLabel == nil)
        #expect(named.itemRowHeight == plainRow)
    }

    @Test("Split keeps a group together, single items beside each other whole, and a stray member with them")
    func pieces() {
        #expect(ThawBarPieces.ranges(count: 0, groups: []).isEmpty)
        #expect(ThawBarPieces.ranges(count: 3, groups: []) == [0 ..< 3])
        #expect(ThawBarPieces.ranges(count: 6, groups: [[1, 2], [3, 4]]) == [0 ..< 1, 1 ..< 3, 3 ..< 5, 5 ..< 6])
        #expect(ThawBarPieces.ranges(count: 5, groups: [[0, 1, 3]]) == [0 ..< 2, 2 ..< 5])
        #expect(ThawBarPieces.ranges(count: 2, groups: [[0, 7]]) == [0 ..< 2], "a place past the end is left out")
    }

    @Test("A split bar is wider than a row by the ends of its extra pieces and the gaps between them")
    func splitWidth() throws {
        let harness = try Harness()
        harness.world.seat([World.item("Alpha")] + World.pair() + [World.item("Beta")], in: .hidden)
        func width(_ layout: ThawBarLayout) throws -> CGFloat {
            try harness.use(layout)
            return NSHostingView(rootView: harness.view(.hidden)).fittingSize.width
        }
        let extra = try width(.split) - width(.horizontal)
        #expect(extra == 2 * (ThawBarPieces.gap + 2 * harness.view(.hidden).horizontalPadding))
    }

    @Test("The list lines up icons, names and readings, and has no reading column without one")
    func listColumns() {
        let metrics = ThawBarListMetrics(scale: 1)
        let icons = ThawBarListColumns(rows: [("Wi-Fi", 20), ("Control Center", 34)], metrics: metrics)
        #expect(icons.icon == 34)
        #expect(icons.reading == 0)
        let mixed = ThawBarListColumns(rows: [("Wi-Fi", 20), ("CPU", 90)], metrics: metrics)
        #expect(mixed.icon < 34, "a reading doesn't widen the icons")
        #expect(mixed.reading == 90)
        #expect(mixed.name < icons.name)
        #expect(metrics.rowHeight(fitting: 37) < 37, "a notched menu bar's empty rows don't space the list out")
        #expect(metrics.rowHeight(fitting: 24) == 24)
    }

    @Test("A message in a bar with several rows is as tall as a bar with one", arguments: [ThawBarLayout.vertical, .grid, .list])
    func messageHeight(layout: ThawBarLayout) throws {
        let harness = try Harness()
        harness.world.seat([World.item("Alpha")], in: .visible)
        try harness.use(layout)
        let view = harness.view(.alwaysHidden)
        #expect(NSHostingView(rootView: view).fittingSize.height >= view.barHeight)
    }

    @Test("A name grows with the item size within limits, and a long one stops at the widest a name can be")
    func labelSizes() {
        let sizes = [0.6, 1, 1.5, 2].map { ThawBarItemLabel(scale: $0).fontSize }
        #expect(sizes == [9, 10, 15, 16])
        let label = ThawBarItemLabel(scale: 1)
        #expect(label.width(of: "Wi-Fi") < label.width(of: "Control Center"))
        #expect(label.width(of: String(repeating: "Long name ", count: 9)) == label.width(of: String(repeating: "Long name ", count: 20)))
        #expect(label.itemHeight(inRow: 24) == 24 + label.height)
        #expect(label.itemHeight(inRow: 37) < 37 + label.height, "a notched menu bar's empty rows don't push the name away")
    }

    @Test("An empty hidden section says so once the loading grace period ends")
    func emptySectionExplains() async throws {
        let harness = try Harness()
        harness.world.seat([World.item("Alpha")], in: .visible)
        let render = harness.render(.alwaysHidden)
        let loading = try await settledPixels(of: render)
        #expect(loading.contains { $0 != 0 }, "the loading row is drawn")
        // The grace period is 600 ms; the empty state replaces the loading row only after it.
        let replaced = await render.settle(within: .seconds(10)) { (try? render.pixels()) != loading }
        #expect(replaced, "the loading row gives way to the empty state")
        harness.focus.begin()
        #expect(harness.focus.index == nil, "an empty bar has nothing to highlight")
    }

    @Test("A bar with no items at all shows a loading row, then the failure row")
    func noItemsAtAll() async throws {
        let harness = try Harness()
        let render = harness.render(.visible)
        let loading = try await settledPixels(of: render)
        #expect(loading.contains { $0 != 0 }, "the loading row is drawn")
        // The failure row replaces the loading row only after the grace period and the two second timeout.
        let timedOut = await render.settle(within: .seconds(15)) { (try? render.pixels()) != loading }
        #expect(timedOut, "the load times out into the failure row")
        let failed = try await settledPixels(of: render)
        #expect(failed != loading)
        await render.settle(within: .milliseconds(300)) { false }
        #expect(try render.pixels() == failed, "the failure row is final")
    }

    @Test("A bar whose appearance has a border draws it around the items")
    func borderIsDrawn() async throws {
        let harness = try Harness()
        harness.world.seat(["Alpha", "Beta"].map(World.item), in: .visible)
        var configuration = harness.world.appState.appearanceManager.configuration
        configuration.thawBarAppearance.overridesMenuBar = true
        configuration.thawBarAppearance.hasBorder = false
        configuration.thawBarAppearance.borderWidth = 4
        configuration.thawBarAppearance.borderColor = NSColor.systemRed.cgColor
        harness.world.appState.appearanceManager.configuration = configuration
        let render = harness.render(.visible)
        let plain = try await settledPixels(of: render)

        configuration.thawBarAppearance.hasBorder = true
        harness.world.appState.appearanceManager.configuration = configuration
        await render.settle(within: .seconds(5)) { (try? render.pixels()) != plain }
        #expect(try render.pixels() != plain, "the border stroke changes the drawing")
    }

    @Test("A look with a beam runs it around the open bar, glow and edge, and a closed bar runs none")
    func beamRunsOnlyWhileOpen() async throws {
        let harness = try Harness()
        harness.world.seat(["Alpha", "Beta"].map(World.item), in: .visible)
        var configuration = harness.world.appState.appearanceManager.configuration
        configuration.shapeKind = .full
        configuration.isDynamic = false
        configuration.staticConfiguration.beam = .sunset
        harness.world.appState.appearanceManager.configuration = configuration
        #expect(harness.host.outline.beam == .sunset)

        func beams(in view: NSView) -> Int {
            view.subviews.reduce(String(describing: type(of: view)) == "BeamLayerView" ? 1 : 0) { $0 + beams(in: $1) }
        }
        let open = harness.render(.visible)
        #expect(await open.settle(within: .seconds(5)) { beams(in: open.host) == 2 })
        let closed = harness.render(.visible, isOpen: false)
        await closed.settle(within: .seconds(1)) { false }
        #expect(beams(in: closed.host) == 0)
    }

    @Test("A grid with fewer items than columns lays out as one row as wide as its items")
    func singleRowGrid() async throws {
        let harness = try Harness()
        try harness.use(.grid, columns: 4)
        harness.world.seat(["Alpha", "Beta", "Gamma"].map(World.item), in: .visible)
        let render = harness.render(.visible)
        await render.settle(within: .seconds(5)) {
            harness.focus.begin()
            return harness.focus.index == 0
        }
        let threeWide = render.host.fittingSize.width
        harness.world.seat([World.item("Delta")], in: .visible)
        await render.settle(within: .seconds(5)) { render.host.fittingSize.width < threeWide }
        #expect(render.host.fittingSize.width < threeWide, "the row is as wide as the items in it")
    }

    @Test("A horizontal bar keeps the menu bar's height until its items are drawn larger, then grows with them")
    func horizontalBarGrowsWithItems() throws {
        let harness = try Harness()
        harness.world.seat(["Alpha", "Beta"].map(World.item), in: .hidden)
        try harness.use(.horizontal, itemScale: 0.6)
        let small = harness.render(.hidden).host.fittingSize.height
        try harness.use(.horizontal)
        let regular = harness.render(.hidden).host.fittingSize.height
        try harness.use(.horizontal, itemScale: 2)
        let large = harness.view(.hidden)
        #expect(large.barHeight > large.contentHeight)
        #expect(small == regular)
        #expect(OffscreenRender(large, size: CGSize(width: 400, height: 300)).host.fittingSize.height - regular == large.barHeight - large.contentHeight)
    }

    @Test("A folder lists only its members, in folder order")
    func folderListsMembers() async throws {
        let harness = try Harness()
        let items = ["Alpha", "Beta", "Gamma"].map(World.item)
        harness.world.seat(items, in: .visible)
        let members = [items[2], items[0]].map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }
        let render = harness.render(.visible, folderMembers: members)
        await render.settle(within: .seconds(5)) {
            harness.focus.begin()
            harness.focus.move(dx: 1, dy: 0)
            harness.focus.move(dx: 1, dy: 0)
            return harness.focus.index == 1
        }
        #expect(harness.focus.index == 1, "two folder members leave the highlight on the second")
    }
}
