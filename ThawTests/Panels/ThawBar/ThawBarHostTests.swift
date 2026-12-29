//
//  ThawBarHostTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
@testable import ThawBar

/// What the bar does for any host, beside Thaw's own: grid limits, the defaults a host can keep, and hiding.
@MainActor
@Suite("Thaw Bar host", .serialized)
struct ThawBarHostTests {
    /// A host that answers only what has no default, and hides its section the way a second app might.
    private final class MinimalHost: ThawBarHost {
        let source = FakeThawBarSource()
        private(set) var hiddenSections = [MenuBarSectionName]()
        private(set) var hideSectionCallCount = 0
        private(set) var barDidCloseCallCount = 0
        /// Calls panel.hide() from hideSection, as the requirement's doc allows.
        var hidesPanelFromHideSection = true
        var placement = ThawBarLocation.rightAligned
        var showsAnchorIcon = false
        var anchorIcon: ThawBarAnchorIcon?
        var freshIcon: ThawBarAnchorIcon?
        var duringFreshRead: () -> Void = {}

        var outline: ThawBarOutline {
            ThawBarOutline(cornerRoundness: 0, hasRoundedShape: false, notchInset: 0, border: nil, castsShadow: true)
        }

        func arrangement(on _: CGDirectDisplayID) -> ThawBarArrangement {
            ThawBarArrangement(layout: .horizontal, gridColumns: 4, itemSpacing: 0, itemScale: 1, trimsItemMargins: false)
        }

        var tooltipDelay: TimeInterval {
            0.5
        }

        func location(on _: CGDirectDisplayID) -> ThawBarLocation {
            placement
        }

        var opensAtPointerFromShortcut: Bool {
            false
        }

        var isPositionLocked: Bool {
            false
        }

        func isPointerInEmptyMenuBarSpace(on _: NSScreen) -> Bool {
            false
        }

        func freshAnchorIcon() async -> ThawBarAnchorIcon? {
            duringFreshRead()
            return freshIcon
        }

        var anchorIconWindow: NSWindow? {
            nil
        }

        func isPointerOnFolderIcon() -> Bool {
            false
        }

        func makeSource(for _: MenuBarSectionName, folderMembers _: [String]?) -> (any ThawBarSource)? {
            source
        }

        func barWillOpen(section _: MenuBarSectionName) {}

        func barPresentedDidChange(_: Bool) {}

        func barWillAppear(_: ThawBarPanel, on _: NSScreen) {}

        func refreshAfterOpening() async {}

        func hideSection(_ section: MenuBarSectionName, closing panel: ThawBarPanel?) {
            hiddenSections.append(section)
            hideSectionCallCount += 1
            if hidesPanelFromHideSection {
                panel?.hide()
            }
        }

        func dismissBar(_ panel: ThawBarPanel, onOutsidePress _: NSEvent) {
            panel.hide()
        }

        func barDidClose(owningSection _: MenuBarSectionName?) {
            barDidCloseCallCount += 1
        }
    }

    @Test("Grid columns stay within the range the bar can lay out", arguments: [
        (0, 2), (-3, 2), (2, 2), (6, 6), (10, 10), (99, 10),
    ])
    func gridColumnsAreClamped(given: Int, expected: Int) {
        var arrangement = ThawBarArrangement(layout: .grid, gridColumns: given, itemSpacing: 0, itemScale: 1, trimsItemMargins: false)
        #expect(arrangement.gridColumns == expected)
        arrangement.gridColumns = given
        #expect(arrangement.gridColumns == expected)
        #expect(ThawBarArrangement.gridColumnRange.contains(arrangement.gridColumns))
    }

    @Test("A host that keeps the defaults gets the screen's notch and a menu bar height")
    func menuBarDefaults() throws {
        let screen = try #require(NSScreen.main)
        let host = MinimalHost()
        #expect(host.hasNotch(screen) == (screen.auxiliaryTopLeftArea != nil))
        #expect(host.menuBarHeight(on: screen) > 0)
        let shape = ThawBarBorderShape.thawBarClip(height: 24, roundness: 0)
        _ = host.chrome(Text(verbatim: "Bar"), shape: shape, on: screen)
    }

    @Test("A host that hides the bar from hideSection closes it once, without calling back")
    func hideFromHideSectionDoesNotRecurse() throws {
        let screen = try #require(NSScreen.main)
        let host = MinimalHost()
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        defer { panel.close() }
        panel.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
        panel.morph = PanelMorphAnimator(window: panel, schedule: { _, step in step() })
        // A click anywhere on the machine running the suite would otherwise close the panel first.
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen)
        #expect(panel.currentSection == .hidden)

        panel.hide()

        #expect(host.hiddenSections == [.hidden])
        #expect(panel.currentSection == nil)
        #expect(!panel.isVisible)
    }

    @Test("Opening an item notes where its icon was on screen", arguments: [0, 1])
    func clickNotesItemFrame(index: Int) async throws {
        let screen = try #require(NSScreen.main)
        let host = MinimalHost()
        host.source.listed = ["Alpha", "Beta"].map { ThawBarEntry(item: LayoutEditorWorld.item($0)) }
        for entry in host.source.listed {
            host.source.pictures[entry.id] = .icon(NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in true })
        }
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        defer { panel.close() }
        panel.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen, triggeredByHotkey: true)
        // The items measure themselves once SwiftUI has laid the bar out.
        try await Task.sleep(for: .milliseconds(300))
        let bar = panel.frame
        for keyCode: UInt16 in Array(repeating: 124, count: index) + [36] {
            try panel.keyDown(with: #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: keyCode
            )))
        }
        for _ in 0 ..< 100 where panel.clickedItemFrame == nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        let icon = try #require(panel.clickedItemFrame)
        #expect(icon.width > 0 && bar.contains(icon), "\(icon) should be on the bar at \(bar)")
        #expect((icon.midX < bar.midX) == (index == 0), "each item notes its own place")
    }

    /// The answer can take an Accessibility read, so the layout passes after show() must not ask again.
    @Test("A bar opened at the pointer or at an icon asks once whether the pointer is on empty menu bar space", arguments: [false, true])
    func openingAsksAboutEmptySpaceOnce(fromIcon: Bool) throws {
        let screen = try #require(NSScreen.main)
        let host = MinimalHost()
        host.placement = .dynamic
        host.source.listed = [ThawBarEntry(item: LayoutEditorWorld.item("Alpha"))]
        var asks = 0
        let pointerInEmptySpace: @MainActor (NSScreen) -> Bool = { _ in
            asks += 1
            return true
        }
        let pointer = CGPoint(x: screen.frame.midX, y: screen.frame.maxY - 4)
        let panel = ThawBarPanel(pointerLocation: { pointer }, pointerInEmptyMenuBarSpace: pointerInEmptySpace)
        defer { panel.close() }
        panel.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
        panel.dismissesOnOutsideClick = false
        let icon = CGRect(x: screen.frame.midX - 10, y: 0, width: 20, height: 24)
        panel.show(section: .hidden, on: screen, openedFrom: fromIcon ? icon : nil)

        #expect(panel.isVisible)
        #expect(abs(panel.frame.midX - screen.frame.midX) < 1)
        #expect(asks == 1)
    }

    private func icon(at x: CGFloat, on bounds: CGRect) -> ThawBarAnchorIcon {
        ThawBarAnchorIcon(windowID: .max - 7, cachedBounds: CGRect(x: x, y: bounds.minY, width: 24, height: 24))
    }

    @Test("A frame the host reports while the icon is being read wins over the one read")
    func keepsFrameReportedDuringRead() async {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let host = MinimalHost()
        host.anchorIcon = icon(at: 700, on: bounds)
        host.freshIcon = icon(at: 400, on: bounds)
        let newer = icon(at: 500, on: bounds)
        host.duringFreshRead = { host.anchorIcon = newer }
        let anchor = ThawBarFreshAnchor()
        var placed = 0
        anchor.follow(host, accepts: { _ in true }, place: { placed += 1 })
        await anchor.waitUntilFinished()
        #expect(anchor.bounds(replacing: newer) == nil)
        #expect(placed == 0)
    }

    @Test("A bar opened at the icon's old place moves under it once its new place is read, but not to a parked frame", arguments: [false, true])
    func followsMovedIcon(parked: Bool) async throws {
        let screen = try #require(NSScreen.main)
        let bounds = CGDisplayBounds(screen.thawBarDisplayID)
        func icon(at x: CGFloat) -> ThawBarAnchorIcon {
            self.icon(at: x, on: bounds)
        }
        let host = MinimalHost()
        host.placement = .thawIcon
        host.showsAnchorIcon = true
        host.source.listed = [ThawBarEntry(item: LayoutEditorWorld.item("Alpha"))]
        let old = icon(at: bounds.minX + bounds.width * 0.7)
        let new = icon(at: bounds.minX + bounds.width * 0.4)
        host.anchorIcon = old
        host.freshIcon = parked ? icon(at: bounds.minX - 1) : new
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        defer { panel.close() }
        panel.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen)
        #expect(abs(panel.frame.midX - old.cachedBounds.midX) < 1)

        await panel.freshAnchor.waitUntilFinished()
        #expect(abs(panel.frame.midX - (parked ? old : new).cachedBounds.midX) < 1)

        let later = icon(at: bounds.minX + bounds.width * 0.5)
        host.anchorIcon = later
        panel.updateOrigin(for: screen)
        #expect(abs(panel.frame.midX - later.cachedBounds.midX) < 1, "a frame the host reports later is newer")

        host.anchorIcon = old
        panel.updateOrigin(for: screen)
        #expect(abs(panel.frame.midX - old.cachedBounds.midX) < 1, "the icon can be moved back")
    }

    @Test("A folder bar that is replaced no longer hangs from the bar")
    func replacedFolderBarLetsGo() {
        let bar = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        let first = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        let second = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        bar.folderBar = first
        #expect(first.parentBar === bar)
        bar.folderBar = second
        #expect(first.parentBar == nil)
        #expect(second.parentBar === bar)
        bar.folderBar = nil
        #expect(second.parentBar == nil)
    }

    @Test("A closed bar gives up its content once the display it was shown on is gone")
    func closedBarReleasesTheContentOfADisconnectedDisplay() throws {
        let screen = try #require(NSScreen.main)
        let spaceOrDisplayChanges = PassthroughSubject<Void, Never>()
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        defer { panel.close() }
        panel.performSetup(host: MinimalHost(), spaceOrDisplayChanges: spaceOrDisplayChanges)
        panel.morph = PanelMorphAnimator(window: panel, schedule: { _, step in step() })
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen)
        panel.close()

        spaceOrDisplayChanges.send()
        #expect(panel.contentView is ThawBarHostingView, "its display is still connected")

        panel.connectedDisplays = { [] }
        spaceOrDisplayChanges.send()
        #expect(panel.contentView == nil)

        panel.show(section: .hidden, on: screen)
        spaceOrDisplayChanges.send()
        #expect(panel.isVisible && panel.contentView is ThawBarHostingView, "an open bar keeps drawing")
        panel.close()
        #expect(panel.contentView == nil, "closing after the display went has the same effect")
    }

    @Test("Space and display changes close a shown bar only once")
    func spaceOrDisplayChangesDoNotCloseAnAlreadyClosedBarAgain() async throws {
        let screen = try #require(NSScreen.main)
        let host = MinimalHost()
        host.hidesPanelFromHideSection = false
        let spaceOrDisplayChanges = PassthroughSubject<Void, Never>()
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        defer { panel.close() }
        panel.performSetup(host: host, spaceOrDisplayChanges: spaceOrDisplayChanges)
        panel.morph = PanelMorphAnimator(window: panel, schedule: { _, step in step() })
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen)
        try #require(panel.isVisible)

        // The display-change sink only closes a bar that was shown at least one second ago.
        try await Task.sleep(for: .milliseconds(1100))
        spaceOrDisplayChanges.send()

        #expect(!panel.isVisible)
        #expect(host.hideSectionCallCount == 1)
        #expect(host.barDidCloseCallCount == 1)

        spaceOrDisplayChanges.send()
        spaceOrDisplayChanges.send()

        #expect(host.hideSectionCallCount == 1)
        #expect(host.barDidCloseCallCount == 1)
    }

    @Test("Option with an arrow key moves the highlighted item, says so, and keeps the highlight on it")
    func optionArrowArranges() throws {
        let screen = try #require(NSScreen.main)
        let host = MinimalHost()
        let items = ["Alpha", "Beta", "Gamma"].map(LayoutEditorWorld.item)
        host.source.listed = items.map(ThawBarEntry.init)
        host.source.canReorder = true
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        var spoken = [String]()
        panel.voiceOver = ThawBarVoiceOver(isRunning: { true }, announce: { spoken.append($0) })
        defer { panel.close() }
        panel.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen, triggeredByHotkey: true)
        spoken = []
        func press(_ keyCode: UInt16, _ flags: NSEvent.ModifierFlags = []) throws {
            try panel.keyDown(with: #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: keyCode
            )))
        }

        try press(124, .option)
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Alpha", "Gamma"])
        #expect(panel.keyboardFocus.index == 1)
        try press(124, .option)
        try press(124, .option)
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Gamma", "Alpha"], "the last press has nowhere to go")
        try press(123, .option)
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Alpha", "Gamma"])
        let right = String(localized: "Moved \("Alpha") right")
        #expect(spoken == [right, right, String(localized: "Moved \("Alpha") left")])

        try press(124, [.command, .option])
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Gamma", "Alpha"], "for when another app has Option-arrow")
        try press(123, [.command, .option])
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Alpha", "Gamma"])
        spoken.removeLast(2)

        host.source.canReorder = false
        try press(123, .option)
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Alpha", "Gamma"])
        #expect(panel.keyboardFocus.index == 0, "where nothing can be moved, the arrow keys move the highlight")
        #expect(spoken.dropFirst(3) == ["Beta"])
    }

    @Test("A VoiceOver move takes its own item, also when the bar's items changed since it was offered")
    func voiceOverMovesItsOwnItem() throws {
        let screen = try #require(NSScreen.main)
        let host = MinimalHost()
        let items = ["Alpha", "Beta", "Gamma"].map(LayoutEditorWorld.item)
        host.source.listed = items.map(ThawBarEntry.init)
        host.source.canReorder = true
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        defer { panel.close() }
        panel.performSetup(host: host, spaceOrDisplayChanges: Empty<Void, Never>(completeImmediately: false))
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen)
        let content = ThawBarContentView(host: host, source: host.source, keyboardFocus: panel.keyboardFocus, panel: panel, screen: screen, section: .hidden)
        let alpha = content.itemView(for: items[0], image: nil, at: 0)

        host.source.listed = [items[1], items[0], items[2]].map(ThawBarEntry.init)
        alpha.onMove(.right)
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Gamma", "Alpha"])

        host.source.listed = [items[1], items[2]].map(ThawBarEntry.init)
        alpha.onMove(.right)
        #expect(host.source.listed.map(\.item.title) == ["Beta", "Gamma"], "it left the bar")
    }

    @Test("The highlight waits on a moved item until the bar lists it in its new place")
    func highlightFollowsMovedItem() {
        let focus = ThawBarKeyboardFocus()
        focus.update(itemCount: 3, arrangement: .row)
        focus.begin()
        focus.follow("a", among: ["a", "b", "c"])
        #expect(focus.index == 0)
        focus.itemsDidChange(["b", "a", "c"])
        #expect(focus.index == 1)
        focus.move(dx: 1, dy: 0)
        focus.itemsDidChange(["a", "b", "c"])
        #expect(focus.index == 2, "the arrow keys let go of it")
        focus.end()
        focus.follow("a", among: ["a", "b", "c"])
        #expect(focus.index == nil)
    }

    @Test("Moves go along a row or a column, and an arrow key names its own", arguments: [
        (ThawBarLayout.horizontal, [ThawBarMove.left, .right]), (.grid, [.left, .right]), (.vertical, [.up, .down]),
        (.split, [.left, .right]), (.list, [.up, .down]),
    ])
    func movesFollowTheLayout(layout: ThawBarLayout, moves: [ThawBarMove]) {
        #expect(ThawBarMove.actions(in: layout) == moves)
        #expect([123, 124, 126, 125].map(ThawBarMove.init(keyCode:)) == ThawBarMove.allCases)
        #expect(ThawBarMove(keyCode: 36) == nil)
    }
}
