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
            .rightAligned
        }

        var opensAtPointerFromShortcut: Bool {
            false
        }

        var showsAnchorIcon: Bool {
            false
        }

        var isPositionLocked: Bool {
            false
        }

        func isPointerInEmptyMenuBarSpace(on _: NSScreen) -> Bool {
            false
        }

        var anchorIcon: ThawBarAnchorIcon? {
            nil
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
        // A click anywhere on the machine running the suite would otherwise close the panel first.
        panel.dismissesOnOutsideClick = false
        panel.show(section: .hidden, on: screen)
        #expect(panel.currentSection == .hidden)

        panel.hide()

        #expect(host.hiddenSections == [.hidden])
        #expect(panel.currentSection == nil)
        #expect(!panel.isVisible)
    }

    @Test("A closed bar gives up its content once the display it was shown on is gone")
    func closedBarReleasesTheContentOfADisconnectedDisplay() throws {
        let screen = try #require(NSScreen.main)
        let spaceOrDisplayChanges = PassthroughSubject<Void, Never>()
        let panel = ThawBarPanel(pointerLocation: { nil }, pointerInEmptyMenuBarSpace: { _ in false })
        defer { panel.close() }
        panel.performSetup(host: MinimalHost(), spaceOrDisplayChanges: spaceOrDisplayChanges)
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
}
