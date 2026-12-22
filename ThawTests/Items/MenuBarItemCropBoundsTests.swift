//
//  MenuBarItemCropBoundsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Characterization for isCropWithinItemBounds and hasOpaquePerimeter: a crop
/// may exceed the item's frame only by the rounding tolerance; an opaque ring means it is not the item.
@Suite("Glyph crop bounds")
struct MenuBarItemCropBoundsTests {
    private static let itemBounds = CGRect(x: 0, y: 0, width: 20, height: 20)

    @Test("a crop that fits the item's frame is accepted")
    func cropInsideBoundsAccepted() {
        #expect(
            AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40, itemBounds: Self.itemBounds, scale: 2
            )
        )
        // The tolerance allows exactly two points of outward rounding.
        #expect(
            AXCropRules.isCropWithinItemBounds(
                imageWidth: 44, imageHeight: 44, itemBounds: Self.itemBounds, scale: 2
            )
        )
        #expect(
            AXCropRules.isCropWithinItemBounds(
                imageWidth: 22, imageHeight: 22, itemBounds: Self.itemBounds, scale: 1
            )
        )
    }

    @Test("a crop one pixel past the tolerance is rejected")
    func cropPastToleranceRejected() {
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 45, imageHeight: 40, itemBounds: Self.itemBounds, scale: 2
            )
        )
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 23, imageHeight: 22, itemBounds: Self.itemBounds, scale: 1
            )
        )
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 45, itemBounds: Self.itemBounds, scale: 2
            )
        )
    }

    @Test("a wider tolerance accepts a crop the default rejects")
    func toleranceWidensBounds() {
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 52, imageHeight: 40, itemBounds: Self.itemBounds, scale: 2
            )
        )
        #expect(
            AXCropRules.isCropWithinItemBounds(
                imageWidth: 52, imageHeight: 40, itemBounds: Self.itemBounds, scale: 2, tolerancePoints: 6
            )
        )
    }

    @Test("unusable item bounds are rejected")
    func unusableBoundsRejected() {
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40, itemBounds: .null, scale: 2
            )
        )
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40, itemBounds: .zero, scale: 2
            )
        )
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40,
                itemBounds: CGRect(x: 0, y: 0, width: 0, height: 20), scale: 2
            )
        )
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40,
                itemBounds: CGRect(x: 0, y: 0, width: 20, height: 0), scale: 2
            )
        )
    }

    @Test("an unusable scale is rejected")
    func unusableScaleRejected() {
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40, itemBounds: Self.itemBounds, scale: 0
            )
        )
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40, itemBounds: Self.itemBounds, scale: -2
            )
        )
        #expect(
            !AXCropRules.isCropWithinItemBounds(
                imageWidth: 40, imageHeight: 40, itemBounds: Self.itemBounds, scale: .infinity
            )
        )
    }
}

/// Characterization for the coverage-based overflow rejection: the chevron sits
/// mid-control, so a neighbour grazing the frame's edge is not contamination.
@Suite("Native overflow contamination")
struct NativeOverflowContaminationTests {
    private let chevron = CGRect(x: 850, y: 0, width: 24, height: 24)

    @Test("a crop spanning the chevron is contaminated")
    func cropSpanningChevronContaminated() {
        #expect(
            AXCropRules.isContaminatedByNativeOverflow(
                CGRect(x: 840, y: 0, width: 40, height: 24),
                overflowBounds: [chevron]
            )
        )
    }

    @Test("a one-point graze is not contamination")
    func grazeIsNotContamination() {
        #expect(
            !AXCropRules.isContaminatedByNativeOverflow(
                CGRect(x: 836, y: 0, width: 15, height: 24),
                overflowBounds: [chevron]
            )
        )
    }

    @Test("a disjoint frame is not contaminated")
    func disjointFrameNotContaminated() {
        #expect(
            !AXCropRules.isContaminatedByNativeOverflow(
                CGRect(x: 700, y: 0, width: 24, height: 24),
                overflowBounds: [chevron]
            )
        )
    }

    @Test("an item on another display's bar lies on a menu bar; a parked one does not")
    func otherDisplaysBarVersusParked() {
        let displays = [CGRect(x: 0, y: 0, width: 1728, height: 1117), CGRect(x: -113, y: -1080, width: 1920, height: 1080)]
        #expect(AXCropRules.liesOnAMenuBar(
            CGRect(x: 1390, y: -1076.5, width: 57, height: 24), barHeight: 40, displayBounds: displays
        ))
        #expect(!AXCropRules.liesOnAMenuBar(
            CGRect(x: 900, y: 1428, width: 24, height: 24), barHeight: 40, displayBounds: displays
        ))
    }

    @Test("the coverage threshold is honored")
    func coverageThresholdHonored() {
        // 9 of 24 points: below the default half-control coverage...
        #expect(
            !AXCropRules.isContaminatedByNativeOverflow(
                CGRect(x: 841, y: 0, width: 18, height: 24),
                overflowBounds: [chevron]
            )
        )
        // ...and above a quarter-control threshold.
        #expect(
            AXCropRules.isContaminatedByNativeOverflow(
                CGRect(x: 841, y: 0, width: 18, height: 24),
                overflowBounds: [chevron],
                minimumOverflowCoverage: 0.25
            )
        )
        // Exactly half of a 24 pt chevron (12 pt) on a normal-width item stays rejected.
        #expect(
            AXCropRules.isContaminatedByNativeOverflow(
                CGRect(x: 838, y: 0, width: 24, height: 24),
                overflowBounds: [chevron]
            )
        )
        // A narrow 8 pt item fully inside an 18 pt chevron is rejected even though 8 < 18 * 0.5.
        let narrowChevron = CGRect(x: 971, y: 1, width: 18, height: 30)
        #expect(
            AXCropRules.isContaminatedByNativeOverflow(
                CGRect(x: 980, y: 4.5, width: 8, height: 24),
                overflowBounds: [narrowChevron]
            )
        )
    }
}

/// Characterization for the parked/phantom skip: a frame another item occupies,
/// or one parked off the band, is not capture geometry.
@Suite("Unusable capture geometry")
struct UnusableCaptureGeometryTests {
    private static let screens = [CGRect(x: 0, y: 0, width: 1920, height: 1080)]

    private func item(
        _ title: String,
        x: CGFloat,
        windowID: UInt32,
        y: CGFloat = 4,
        width: CGFloat = 24
    ) -> MenuBarItem {
        ItemsFixture.item(title, x: x, y: y, width: width, windowID: windowID)
    }

    /// The observed macOS 27 stack: a row of concealed items parked at one
    /// x. Every stacked frame is unusable.
    @Test("a parked stack at one x is unusable")
    func parkedStackIsUnusable() {
        let a = item("Alfred", x: 852, windowID: 1)
        let b = item("DockDoor", x: 852, windowID: 2)
        let c = item("LinkLiar", x: 852.2, windowID: 3)
        let peers = [a, b, c]

        #expect(AXCropRules.hasUnusableCaptureGeometry(a, among: peers, screens: Self.screens))
        #expect(AXCropRules.hasUnusableCaptureGeometry(b, among: peers, screens: Self.screens))
        #expect(AXCropRules.hasUnusableCaptureGeometry(c, among: peers, screens: Self.screens))
    }

    @Test("an item half-covering a neighbour is unusable")
    func halfCoveredNeighbourUnusable() {
        // 15 of the narrow item's 20 points: past the half-frame threshold
        // hasPhantomFrame requires (strictly more than half, not equal).
        let narrow = item("narrow", x: 850, windowID: 1, width: 20)
        let wide = item("wide", x: 855, windowID: 2, width: 40)
        let peers = [narrow, wide]

        #expect(AXCropRules.hasUnusableCaptureGeometry(narrow, among: peers, screens: Self.screens))
        #expect(AXCropRules.hasUnusableCaptureGeometry(wide, among: peers, screens: Self.screens))
    }

    @Test("healthy distinct frames are usable")
    func healthyFramesUsable() {
        let a = item("Alfred", x: 800, windowID: 1)
        let b = item("DockDoor", x: 830, windowID: 2, width: 36)
        let peers = [a, b]

        #expect(!AXCropRules.hasUnusableCaptureGeometry(a, among: peers, screens: Self.screens))
        #expect(!AXCropRules.hasUnusableCaptureGeometry(b, among: peers, screens: Self.screens))
    }

    /// Assertion-reflow collateral parks at y≈1400 while the bar reshuffles;
    /// its frame is not on the bar band.
    @Test("a frame parked off the bar band is unusable")
    func offBandFrameUnusable() {
        let onBar = item("Alfred", x: 800, windowID: 1)
        let parked = item("DockDoor", x: 830, windowID: 2, y: 1400)
        let peers = [onBar, parked]

        #expect(AXCropRules.hasUnusableCaptureGeometry(parked, among: peers, screens: Self.screens))
        #expect(!AXCropRules.hasUnusableCaptureGeometry(onBar, among: peers, screens: Self.screens))
    }

    @Test("a degenerate frame is unusable")
    func degenerateFrameUnusable() {
        let healthy = item("Alfred", x: 800, windowID: 1)
        let sliver = item("ghost", x: 830, windowID: 2, width: 0)
        let peers = [healthy, sliver]

        #expect(AXCropRules.hasUnusableCaptureGeometry(sliver, among: peers, screens: Self.screens))
    }

    @Test("a seated frame on a display the caller listed is usable")
    func seatedOnListedDisplayUsable() {
        let display = CGRect(x: 40000, y: 0, width: 1920, height: 1080)
        let control = ItemsFixture.item("Visible", tag: .visibleControlItem, x: 41000, y: 4, windowID: 9)
        let seated = item("Alfred", x: 40800, windowID: 1)
        let peers = [control, seated]

        #expect(!AXCropRules.hasUnusableCaptureGeometry(seated, among: peers, screens: [display]))
    }

    @Test("a wide item with folded provenance is treated as unusable capture geometry")
    func foldedProvenanceUnusableGeometry() {
        let folded = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.folded"), title: "Status"),
            windowID: 55,
            ownerPID: 500,
            sourcePID: 500,
            bounds: CGRect(x: 904, y: 4.5, width: 84, height: 24),
            title: "Status",
            isOnScreen: true,
            isFoldedBehindNativeOverflow: true
        )
        #expect(AXCropRules.hasUnusableCaptureGeometry(folded, among: [folded], screens: Self.screens))

        // A folded item overlapping an ordinary seated item must not make the ordinary item look phantom.
        let ordinary = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.seated"), title: "Pill"),
            windowID: 56,
            ownerPID: 501,
            sourcePID: 501,
            bounds: CGRect(x: 904, y: 4.5, width: 60, height: 24),
            title: "Pill",
            isOnScreen: true,
            isFoldedBehindNativeOverflow: false
        )
        #expect(!AXCropRules.hasUnusableCaptureGeometry(ordinary, among: [ordinary, folded], screens: Self.screens))

        // Overlapping an unfolded peer still flags the ordinary item as phantom.
        let unfoldedPeer = folded.replacing(tag: folded.tag, isFoldedBehindNativeOverflow: false)
        #expect(AXCropRules.hasUnusableCaptureGeometry(ordinary, among: [ordinary, unfoldedPeer], screens: Self.screens))
    }

    /// An implausible item loses its picture; a parked one only misses this capture.
    @Test("Only seated status items are captured, and a parked one isn't held against its picture")
    func eligibleCandidatesAreSorted() {
        let items = [
            item("AppMenu", x: 300, windowID: 1),
            item("Seated", x: 800, windowID: 2),
            item("Parked", x: 830, windowID: 3, y: 1400),
            item("OnOverflow", x: 900, windowID: 4),
            item("TooWide", x: 1000, windowID: 5, width: 250),
        ]

        let sorted = AXCropRules.eligibleCandidates(
            items.map { (item: $0, bounds: $0.bounds) },
            band: (frame: Self.screens[0], menuMaxX: 500),
            overflowBounds: [CGRect(x: 905, y: 0, width: 24, height: 24)],
            screens: Self.screens
        )

        #expect(sorted.eligible.map(\.item.title) == ["Seated"])
        #expect(sorted.implausible.map(\.title) == ["AppMenu", "OnOverflow", "TooWide"])
    }
}

@Suite("Plausible capture geometry")
struct PlausibleCaptureGeometryTests {
    @Test("a menu bar picture must measure its window's size at its scale")
    func hostingCaptureMatchesItsWindow() {
        func isPlausible(width: Int = 80, height: Int = 48, frame: CGRect = CGRect(x: 0, y: 0, width: 40, height: 24), scale: CGFloat = 2) -> Bool {
            AXCropRules.isPlausibleHostingCapture(imageWidth: width, imageHeight: height, windowFrame: frame, scale: scale)
        }

        #expect(isPlausible())
        #expect(isPlausible(width: 82), "two pixels of rounding are allowed")
        #expect(!isPlausible(width: 83))
        #expect(!isPlausible(scale: 1))
        #expect(!isPlausible(scale: 0))
        #expect(!isPlausible(frame: .zero))
    }

    @Test("a frame wider than a status item, or without a size, is not an item's")
    func itemBounds() {
        #expect(AXCropRules.isPlausibleItemCaptureBounds(CGRect(x: 0, y: 0, width: 200, height: 24)))
        #expect(!AXCropRules.isPlausibleItemCaptureBounds(CGRect(x: 0, y: 0, width: 201, height: 24)))
        #expect(!AXCropRules.isPlausibleItemCaptureBounds(.zero))
        #expect(!AXCropRules.isPlausibleItemCaptureBounds(.null))
    }

    @Test("nothing is a status item's frame while the end of the application menu is unknown")
    func captureBandNeedsTheMenuEdge() {
        let bounds = CGRect(x: 800, y: 0, width: 24, height: 24)
        #expect(AXCropRules.isInStatusItemCaptureBand(bounds: bounds, applicationMenuMaxX: 802))
        #expect(!AXCropRules.isInStatusItemCaptureBand(bounds: bounds, applicationMenuMaxX: 803))
        #expect(!AXCropRules.isInStatusItemCaptureBand(bounds: bounds, applicationMenuMaxX: nil))
    }

    @Test("only the scales a display can have are accepted", arguments: [
        (1.0, true), (2.01, true), (3.0, true), (1.5, false), (0.0, false), (.infinity, false),
    ] as [(CGFloat, Bool)])
    func captureScale(scale: CGFloat, isPlausible: Bool) {
        #expect(AXCropRules.isPlausibleCaptureScale(scale) == isPlausible)
    }
}

/// Characterization for the opaque-border rejection: the bar window a crop falls
/// back to is a solid slab, so an opaque ring means the crop is bar chrome.
@Suite("Opaque perimeter")
struct MenuBarItemOpaquePerimeterTests {
    @Test("a half-opaque bitmap has no opaque perimeter")
    func halfOpaquePerimeter() throws {
        let image = try ItemsFixture.image(width: 4, height: 4, ink: CGRect(x: 0, y: 0, width: 2, height: 4))
        #expect(!image.hasOpaquePerimeter())
    }
}
