//
//  MenuBarPanelCardsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// The sidebar's cards as values: which are folded, how a filter holds them open, and the room they take.
@MainActor
@Suite("Menu bar panel cards")
struct MenuBarPanelCardsTests {
    private enum Card: String {
        case apps, tools, about
    }

    @Test("Folds are stored as one line of text and read back from it, skipping names no card has")
    func storedFolds() {
        var folds = PanelFolds<Card>()
        folds.toggle(.tools)
        folds.toggle(.apps)
        #expect(folds.stored == "apps,tools")
        let restored = PanelFolds<Card>(stored: "tools,gone,apps")
        #expect(restored.isFolded(.apps) && restored.isFolded(.tools) && !restored.isFolded(.about))
        #expect(restored == folds)
        folds.toggle(.apps)
        #expect(folds.stored == "tools")
    }

    @Test("A filter holds folded cards open while they have a match; one folded again meanwhile stays folded")
    func filterHoldsOpen() {
        var folds = PanelFolds<Card>(stored: "apps,tools")
        folds.filter(matches: [.apps, .tools])
        folds.filter(matches: [.apps, .about])
        #expect(!folds.isFolded(.apps) && folds.isFolded(.tools), "Tools lost its match as typing went on")
        folds.toggle(.apps)
        folds.filter(matches: [.apps])
        #expect(folds.isFolded(.apps), "folded during the filter, it stays folded as typing goes on")
        folds.filter(matches: nil)
        folds.filter(matches: [.apps])
        #expect(!folds.isFolded(.apps), "a new filter holds it open again")
        folds.filter(matches: nil)
        #expect(folds.isFolded(.apps) && folds.stored == "apps,tools", "the filter never changes what's stored")
    }

    @Test("A drag holds a folded card open until it ends, and leaves it open only when it dropped there")
    func dragHoldsOpen() {
        var folds = PanelFolds<Card>(stored: "apps,tools")
        let opened = folds.holdForDrag(.apps)
        let openedOpen = folds.holdForDrag(.about)
        #expect(opened && !openedOpen && !folds.isFolded(.apps), "an open card has nothing to open")
        folds.endDrag(landedIn: .tools)
        #expect(folds.isFolded(.apps) && folds.stored == "apps,tools")
        _ = folds.holdForDrag(.apps)
        folds.endDrag(landedIn: .apps)
        #expect(!folds.isFolded(.apps) && folds.stored == "tools")
        _ = folds.holdForDrag(.tools)
        folds.toggle(.tools)
        #expect(folds.isFolded(.tools) && folds.heldForDrag == nil, "folded by hand, it stays folded")
    }

    @Test("The cards take the room under the bar less the bar under them, and have no limit without a room")
    func cardsHeight() {
        #expect(PanelMetrics.cardsHeight(room: 800) == 800 - PanelMetrics.barHeight - PanelMetrics.cardGap)
        #expect(PanelMetrics.cardsHeight(room: 800, bar: 52) == 800 - 52 - PanelMetrics.cardGap)
        #expect(PanelMetrics.cardsHeight(room: 20) == PanelMetrics.dropTargetHeight)
        #expect(PanelMetrics.cardsHeight(room: nil) == nil)
    }

    @Test("While a fold settles the window grows at once and shrinks only at the end")
    func settle() async {
        let window = MenuBarPanelWindow(content: NSView(), drawsGlass: false)
        let visible = CGRect(x: 0, y: 40, width: 1000, height: 736)
        window.place(PanelFrame(.sidebar, under: CGRect(x: 400, y: 776, width: 24, height: 24), in: visible, width: 300), size: CGSize(width: 300, height: 400))
        window.settle(for: .milliseconds(50))
        window.fit(CGSize(width: 300, height: 200))
        #expect(window.frame.height == 400)
        window.fit(CGSize(width: 300, height: 500))
        #expect(window.frame.height == 500 && window.frame.maxY == 770)
        window.fit(CGSize(width: 300, height: 300))
        // Counted in turns, not seconds: on a stalled main actor a clock runs out while the settle is only queued.
        for _ in 0 ..< 500 where window.isSettling {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(window.frame.height == 300 && window.frame.maxY == 770, "the last size asked for, under the same top edge")
    }
}
