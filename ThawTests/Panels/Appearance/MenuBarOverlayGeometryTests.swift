//
//  MenuBarOverlayGeometryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Overlay geometry")
struct MenuBarOverlayGeometryTests {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let bar = CGRect(x: 0, y: 0, width: 1512, height: 37)

    @Test("Each subpath of a path is measured on its own")
    func componentBounds() {
        let path = CGMutablePath()
        path.addRect(CGRect(x: 0, y: 0, width: 10, height: 10))
        path.addEllipse(in: CGRect(x: 20, y: 0, width: 10, height: 10))
        path.move(to: CGPoint(x: 40, y: 0))
        path.addQuadCurve(to: CGPoint(x: 50, y: 0), control: CGPoint(x: 45, y: 10))
        path.addLine(to: CGPoint(x: 40, y: 0))
        let bounds = MenuBarLiquidGlassGeometry.componentBounds(of: path)
        #expect(bounds.count == 3)
        #expect(bounds[0] == CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(abs(bounds[1].minX - 20) < 0.01)
        #expect(abs(bounds[2].maxX - 50) < 0.01)
        #expect(MenuBarLiquidGlassGeometry.componentBounds(of: CGMutablePath()).isEmpty)
    }

    @Test("The plain glass sheet reaches past the bar further than its shaded ends, and its mask still lands on the shape")
    func glassSheet() {
        #expect(MenuBarGlassSheet.overhang > bar.height / 2)
        let shape = CGPath(roundedRect: CGRect(x: 1, y: 1, width: 300, height: 35), cornerWidth: 17.5, cornerHeight: 17.5, transform: nil)
        #expect(MenuBarGlassSheet.mask(shape).boundingBox == shape.boundingBox.offsetBy(dx: MenuBarGlassSheet.overhang, dy: 0))
    }

    @Test("The leading pill runs from the margin to the application menu, stopping short of the notch and the items")
    func leadingBounds() {
        let menu = CGRect(x: 0, y: 0, width: 300, height: 37)
        let plain = MenuBarSplitPillGeometry.leadingBounds(
            applicationMenuFrame: menu, trailingContentMinX: nil, in: bar, screenFrame: screen,
            trailingPadding: 8, leadingMargin: 4, notch: .init(frame: nil, margin: 6)
        )
        #expect(plain == CGRect(x: 4, y: 0, width: 304, height: 37))

        let notched = MenuBarSplitPillGeometry.leadingBounds(
            applicationMenuFrame: CGRect(x: 0, y: 0, width: 900, height: 37), trailingContentMinX: nil, in: bar,
            screenFrame: screen, trailingPadding: 8, leadingMargin: 4,
            notch: .init(frame: CGRect(x: 656, y: 945, width: 200, height: 37), margin: 6)
        )
        #expect(notched.maxX == 650)

        let crowded = MenuBarSplitPillGeometry.leadingBounds(
            applicationMenuFrame: menu, trailingContentMinX: 200, in: bar, screenFrame: screen,
            trailingPadding: 8, leadingMargin: 4, notch: .init(frame: nil, margin: 6)
        )
        #expect(crowded.maxX == 196)

        let noMenu = MenuBarSplitPillGeometry.leadingBounds(
            applicationMenuFrame: .zero, trailingContentMinX: nil, in: bar, screenFrame: screen,
            trailingPadding: 8, leadingMargin: 4, notch: .init(frame: nil, margin: 6)
        )
        #expect(noMenu.maxX == bar.maxX, "without a menu frame the pill reaches the bar's end")

        let collapsed = MenuBarSplitPillGeometry.leadingBounds(
            applicationMenuFrame: menu, trailingContentMinX: -100, in: bar, screenFrame: screen,
            trailingPadding: 8, leadingMargin: 4, notch: .init(frame: nil, margin: 6)
        )
        #expect(collapsed.width == 0)
    }

    @Test("The trailing pill starts at the first item on this display, clear of the notch")
    func trailingBounds() {
        let items = [
            CGRect(x: 1200, y: 0, width: 30, height: 37),
            CGRect(x: 1400, y: 0, width: 30, height: 37),
            CGRect(x: 2000, y: 0, width: 30, height: 37),
        ]
        let pill = MenuBarSplitPillGeometry.statusBounds(
            itemBounds: items, in: bar, screenFrame: screen,
            leadingOutset: 6, trailingMargin: 4, notch: .init(frame: nil, margin: 6)
        ).trailing
        #expect(pill == CGRect(x: 1194, y: 0, width: 314, height: 37))

        let clearOfNotch = MenuBarSplitPillGeometry.statusBounds(
            itemBounds: [CGRect(x: 858, y: 0, width: 30, height: 37), CGRect(x: 1400, y: 0, width: 30, height: 37)],
            in: bar, screenFrame: screen, leadingOutset: 6, trailingMargin: 4,
            notch: .init(frame: CGRect(x: 656, y: 945, width: 200, height: 37), margin: 6)
        ).trailing
        #expect(clearOfNotch.minX == 856)

        #expect(MenuBarSplitPillGeometry.statusBounds(
            itemBounds: [CGRect(x: 3000, y: 0, width: 30, height: 37)], in: bar, screenFrame: screen,
            leadingOutset: 6, trailingMargin: 4, notch: .init(frame: nil, margin: 6)
        ).isEmpty)
    }

    @Test("A crowded bar gives its status items priority over the notch margin")
    func tightStatusItemsStayInsideTint() {
        let notch = CGRect(x: 656, y: 945, width: 200, height: 37)
        let overflow = CGRect(x: 617, y: 0, width: 32, height: 37)
        let sharing = CGRect(x: 863, y: 0, width: 34, height: 37)
        let pill = MenuBarSplitPillGeometry.statusBounds(
            itemBounds: [overflow, sharing], in: bar, screenFrame: screen,
            leadingOutset: 8, trailingMargin: 4, notch: .init(frame: notch, margin: 16)
        )
        #expect(pill.overflow.maxX == 653)
        #expect(pill.trailing.minX == 859)
    }

    @Test("The right margin places the trailing pill's end from the screen edge, like the left margin")
    func trailingMarginFromScreenEdge() {
        // The Clock ends 22 pt short of the edge, as on macOS 27.2.
        let items = [CGRect(x: 1200, y: 0, width: 30, height: 37), CGRect(x: 1434, y: 0, width: 56, height: 37)]
        func pill(margin: CGFloat) -> CGRect {
            MenuBarSplitPillGeometry.statusBounds(
                itemBounds: items, in: bar, screenFrame: screen,
                leadingOutset: 6, trailingMargin: margin, notch: .init(frame: nil, margin: 6)
            ).trailing
        }
        #expect(pill(margin: 0).maxX == bar.maxX)
        #expect(pill(margin: 15).maxX == bar.maxX - 15)
        #expect(pill(margin: 15).minX == 1194, "the margin moves only the outer end")
        #expect(pill(margin: 40).maxX == 1490, "never ends inside the last item")
    }

    @Test("Switching to a narrower app menu clears the old left edge while trailing items settle")
    func narrowerMenuWhileItemsSettle() {
        let lastLeading = CGRect(x: 0, y: 0, width: 100, height: 24)
        let lastTrailing = CGRect(x: 500, y: 0, width: 100, height: 24)
        let overflow = CGRect(x: 600, y: 0, width: 80, height: 24)
        let narrowerMenu = CGRect(x: 0, y: 0, width: 50, height: 24)
        let result = MenuBarSplitPillGeometry.resolveSplitPathBounds(
            .init(leading: narrowerMenu),
            stable: .init(leading: lastLeading, status: .init(trailing: lastTrailing, overflow: overflow)),
            geometryFrozen: true
        )
        #expect(result.draw.leading == narrowerMenu)
        #expect(result.draw.status.trailing == lastTrailing)
        #expect(result.draw.status.overflow == overflow)
        #expect(result.nextStable.leading == narrowerMenu)
    }

    @Test("A fresh pair is used and remembered; a lone leading half replaces the stable pair")
    func freshPairs() {
        let leading = CGRect(x: 0, y: 0, width: 100, height: 24)
        let trailing = CGRect(x: 500, y: 0, width: 100, height: 24)
        let fresh = MenuBarSplitPillGeometry.resolveSplitPathBounds(
            .init(leading: leading, status: .init(trailing: trailing)), stable: .init(), geometryFrozen: false
        )
        #expect(fresh.nextStable.leading == leading)
        #expect(fresh.nextStable.status.trailing == trailing)

        let lone = MenuBarSplitPillGeometry.resolveSplitPathBounds(
            .init(leading: leading), stable: fresh.nextStable, geometryFrozen: false
        )
        #expect(lone.draw.status.isEmpty)
        #expect(lone.nextStable.status.isEmpty)
    }

    @Test("An empty read falls back to the last stable pair, or to its lone leading half")
    func emptyReadFallsBack() {
        let leading = CGRect(x: 0, y: 0, width: 100, height: 24)
        let trailing = CGRect(x: 500, y: 0, width: 100, height: 24)
        let pair = MenuBarSplitPillGeometry.resolveSplitPathBounds(
            .init(), stable: .init(leading: leading, status: .init(trailing: trailing)), geometryFrozen: false
        )
        #expect(pair.draw.leading == leading)
        #expect(pair.draw.status.trailing == trailing)

        let half = MenuBarSplitPillGeometry.resolveSplitPathBounds(
            .init(), stable: .init(leading: leading), geometryFrozen: false
        )
        #expect(half.draw.leading == leading)
        #expect(half.draw.status.isEmpty)

        let nothing = MenuBarSplitPillGeometry.resolveSplitPathBounds(
            .init(status: .init(trailing: trailing)), stable: .init(), geometryFrozen: false
        )
        #expect(nothing.draw.leading == .zero)
        #expect(nothing.draw.status.trailing == trailing)
        #expect(nothing.nextStable.status.isEmpty, "a lone trailing half is not remembered")
    }

    @Test("Following the visible edge left of the items grows the pill to meet it")
    func edgeGrowsPill() {
        let items = [CGRect(x: 1300, y: 0, width: 30, height: 24)]
        let stable = CGRect(x: 1294, y: 0, width: 200, height: 24)
        let result = MenuBarSplitPillGeometry.followingVisibleEdge(
            MenuBarLeadingEdgeSample(x: 1200, screenFrame: screen),
            state: .init(
                itemBounds: items,
                stableTrailingBounds: stable,
                screenFrame: screen,
                revealedSection: nil
            )
        )
        #expect(result.itemBounds.count == 2)
        #expect(result.itemBounds.last == CGRect(x: 1200, y: 0, width: 100, height: 24))
        #expect(result.stableTrailingBounds.minX == 1194)

        let unchanged = MenuBarSplitPillGeometry.followingVisibleEdge(
            MenuBarLeadingEdgeSample(x: 1300.5, screenFrame: screen),
            state: .init(
                itemBounds: items,
                stableTrailingBounds: stable,
                screenFrame: screen,
                revealedSection: nil
            )
        )
        #expect(unchanged.itemBounds == items, "a sub-point drift changes nothing")
    }

    @Test("An unreadable new menu owner does not crop status icons using the old owner's width")
    @MainActor
    func missingMenuOwnerFrameInvalidatesCaptureCrop() {
        let menus = MenuBarApplicationMenuFrame()
        let previous = CGRect(x: 0, y: 0, width: 800, height: 37)
        menus.update(previous)
        let inFlight = menus.generation

        menus.invalidateCapture()
        menus.update(nil)
        #expect(menus.generation != inFlight)
        #expect(menus.frame == previous)
        #expect(menus.captureEnd == nil)

        menus.update(CGRect(x: 0, y: 0, width: 500, height: 37))
        #expect(menus.frame?.maxX == 500)
        #expect(menus.captureEnd == 500)
    }
}

@Suite("Trailing pill membership")
@MainActor
struct TrailingPillMembershipTests {
    private static func item(_ title: String, x: CGFloat, isOnScreen: Bool = true) -> MenuBarItem {
        ItemsFixture.item(title, bundle: "com.example", x: x, windowID: CGWindowID(x), ownerPID: 1, sourcePID: 1, isOnScreen: isOnScreen)
    }

    private let display = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test("While Hidden is revealed, Always Hidden items stay out unless it is the one revealed")
    func revealingKeepsAlwaysHiddenOut() {
        let visible = Self.item("V", x: 1400)
        let hidden = Self.item("H", x: 1300)
        let always = Self.item("A", x: 1200)
        let items = [always, hidden, visible]
        func sections(_ item: MenuBarItem) -> MenuBarSection.Name {
            switch item.tag.title {
            case "V": .visible
            case "H": .hidden
            default: .alwaysHidden
            }
        }
        let revealingHidden = MenuBarSplitPillGeometry.trailingPillBounds(
            from: items,
            context: .init(revealedSection: .hidden, section: sections, displayBounds: [display])
        )
        #expect(revealingHidden == [hidden.bounds, visible.bounds])

        let revealingAlways = MenuBarSplitPillGeometry.trailingPillBounds(
            from: items,
            context: .init(revealedSection: .alwaysHidden, section: sections, displayBounds: [display])
        )
        #expect(revealingAlways.count == 3)

        let atRest = MenuBarSplitPillGeometry.trailingPillBounds(
            from: items,
            context: .init(revealedSection: nil, section: sections, displayBounds: [display])
        )
        #expect(atRest == [visible.bounds])
    }

    @Test("An item folded behind the overflow arrow stays out of the pill")
    func foldedItemsExcluded() {
        let seated = Self.item("S", x: 1400)
        let unfolded = Self.item("F", x: 1100)
        let folded = unfolded.replacing(tag: unfolded.tag, isFoldedBehindNativeOverflow: true)
        let bounds = MenuBarSplitPillGeometry.trailingPillBounds(
            from: [folded, seated],
            context: .init(revealedSection: nil, section: { _ in .visible }, displayBounds: [display])
        )
        #expect(bounds == [seated.bounds])
    }

    @Test("Off-screen and empty items never join the pill")
    func offScreenItemsExcluded() {
        let offScreen = Self.item("O", x: 1300, isOnScreen: false)
        let empty = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example"), title: "E", instanceIndex: 0),
            windowID: 77,
            ownerPID: 1,
            sourcePID: 1,
            bounds: .zero,
            title: "E",
            isOnScreen: true
        )
        let bounds = MenuBarSplitPillGeometry.trailingPillBounds(
            from: [offScreen, empty],
            context: .init(revealedSection: .hidden, section: { _ in .visible }, displayBounds: [display])
        )
        #expect(bounds.isEmpty)
    }
}
