//
//  TrailingPillMarginTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

struct TrailingPillMarginTests {
    private static let screenFrame = CGRect(x: 0, y: 0, width: 2177, height: 1407)
    private let screenFrame = Self.screenFrame

    /// The fixtures' display, so the result never depends on the Mac running the tests.
    private let context = MenuBarSplitPillGeometry.TrailingPillContext(
        revealedSection: nil,
        section: { _ in .visible },
        displayBounds: [Self.screenFrame]
    )

    private func thirdPartyItem(_ title: String, x: CGFloat) -> MenuBarItem {
        ItemsFixture.item(title, x: x, y: 4.5, windowID: UInt32(x) + 1)
    }

    private func systemItem(title: String, x: CGFloat) -> MenuBarItem {
        ItemsFixture.item(
            title, tag: MenuBarItemTag(namespace: .menuBarAgent, title: title, instanceIndex: 0),
            x: x, windowID: UInt32(x) + 100, ownerPID: 655, sourcePID: 655
        )
    }

    @Test("An item is judged against the context's displays, not the Mac's")
    func itemsAreJudgedAgainstTheContextDisplays() {
        let clock = systemItem(title: "com.apple.menuextra.clock", x: 2050)
        let items = [thirdPartyItem("Stats", x: 1800), clock]
        let narrow = MenuBarSplitPillGeometry.TrailingPillContext(
            revealedSection: nil,
            section: { _ in .visible },
            displayBounds: [CGRect(x: 0, y: 0, width: 1920, height: 1080)]
        )

        let onWide = MenuBarSplitPillGeometry.trailingPillBounds(from: items, context: context)
        let onNarrow = MenuBarSplitPillGeometry.trailingPillBounds(from: items, context: narrow)

        #expect(onWide.contains(clock.bounds))
        #expect(!onNarrow.contains(clock.bounds))
    }

    @Test("No visible items leave the pill empty")
    func emptyPillGetsNothing() {
        let items = [thirdPartyItem("Alfred", x: 800)]
        let hiddenContext = MenuBarSplitPillGeometry.TrailingPillContext(
            revealedSection: nil,
            section: { _ in .hidden },
            displayBounds: [screenFrame]
        )

        let bounds = MenuBarSplitPillGeometry.trailingPillBounds(from: items, context: hiddenContext)

        #expect(bounds.isEmpty)
    }

    @Test("The pill reaches the display margin even when macOS omits system items", arguments: [false, true], [CGFloat(0), 6])
    func trailingMargin(includesClock: Bool, margin: CGFloat) {
        var items = [thirdPartyItem("Stats", x: 1800)]
        if includesClock {
            items.append(systemItem(title: "com.apple.menuextra.clock", x: 2050))
        }
        let bounds = MenuBarSplitPillGeometry.trailingPillBounds(from: items, context: context)
        let pill = MenuBarSplitPillGeometry.statusBounds(
            itemBounds: bounds,
            in: CGRect(x: 0, y: 0, width: 2177, height: 38),
            screenFrame: screenFrame,
            leadingOutset: 6,
            trailingMargin: margin,
            notch: .none
        ).trailing

        #expect(pill.minX == 1794)
        #expect(pill.maxX == screenFrame.maxX - margin)
    }
}
