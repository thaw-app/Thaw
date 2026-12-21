//
//  ClickSafetyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw
import ThawAXCore
import ThawAXProvider

@Suite(.scratchDefaults)
struct ClickSafetyTests {
    private static let screens = [
        CGRect(x: 0, y: 0, width: 2560, height: 1440),
        CGRect(x: 2560, y: 290, width: 1710, height: 1107),
    ]

    @Test("Synthetic clicks follow the pointer only in its display's top bar")
    func clickUsesTopBar() {
        let bounds = CGRect(x: 2400, y: 5, width: 24, height: 24)
        let lower = Self.screens[1]
        for y: CGFloat in [290, 307, 324] {
            #expect(ClickTargetCheck.clickPoint(
                for: bounds, pointer: CGPoint(x: 4100, y: y), display: lower,
                menuBarHeight: 34, displays: Self.screens
            ) == CGPoint(x: 4122, y: 307))
        }
        for point in [CGPoint(x: 4100, y: 325), CGPoint(x: 4100, y: 1390), CGPoint(x: 2000, y: 307)] {
            #expect(ClickTargetCheck.clickPoint(
                for: bounds, pointer: point, display: lower,
                menuBarHeight: 34, displays: Self.screens
            ) == CGPoint(x: 2412, y: 17))
        }
    }

    @Test("A click meant for another display's bar lands there, and aims by the pointer once that display is gone")
    func clickAimsAtChosenBar() {
        let bounds = CGRect(x: 2400, y: 5, width: 24, height: 24)
        #expect(ClickTargetCheck.clickPoint(for: bounds, onBarOf: Self.screens[1], displays: Self.screens) == CGPoint(x: 4122, y: 307))
        #expect(ClickTargetCheck.clickPoint(for: bounds, onBarOf: Self.screens[0], displays: Self.screens) == CGPoint(x: 2412, y: 17))
        let unplugged = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        #expect(ClickTargetCheck.clickPoint(for: bounds, onBarOf: unplugged, displays: Self.screens) == nil)
    }

    @Test("A lower bar is safe to click, while frames below it and host windows are refused")
    func lowerDisplayClickSafety() {
        let seated = CGRect(x: 3600, y: 295, width: 24, height: 24)
        let parked = CGRect(x: 3600, y: 1068, width: 24, height: 24)
        let host = CGRect(x: 2560, y: 295, width: 1000, height: 24)
        #expect(ClickTargetCheck.rejection(for: seated, barWidth: 1710, displays: Self.screens) == nil)
        #expect(ClickTargetCheck.rejection(for: parked, barWidth: 1710, displays: Self.screens) == .offBar)
        #expect(ClickTargetCheck.rejection(for: host, barWidth: 1710, displays: Self.screens) == .tooWide)
    }

    @Test
    func `a seated item frame is clicked`() {
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 1400, y: 0, width: 24, height: 30), barWidth: 1512, displays: Self.screens) == nil)
    }

    @Test("A frame folded behind the native overflow arrow is refused")
    func foldedBehindOverflowIsRefused() {
        let overflow = [CGRect(x: 971, y: 1, width: 18, height: 30)]
        #expect(ClickTargetCheck.rejection(
            for: CGRect(x: 904, y: 4.5, width: 84, height: 24),
            barWidth: 1512,
            displays: Self.screens,
            overflowBounds: overflow
        ) == .foldedBehindOverflow)
        #expect(ClickTargetCheck.rejection(
            for: CGRect(x: 1101, y: 4.5, width: 68, height: 24),
            barWidth: 1512,
            displays: Self.screens,
            overflowBounds: overflow
        ) == nil)
    }

    @Test("Destination verification checks explicit display, mirrored drawable lane and overflow availability")
    func verifiedClickPointChecksDestinationAndOverflow() {
        let external = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        let builtIn = CGRect(x: 2560, y: 290, width: 1512, height: 982)
        let displays = [external, builtIn]
        let externalFrame = CGRect(x: 1800, y: 5, width: 80, height: 24)
        // Rebased onto builtIn: x = 4072 - 760 = 3312; chevron sits at x = 3531, so destination is left of chevron.
        let builtInChevron = CGRect(x: 3531, y: 291, width: 18, height: 30)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: externalFrame,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .present([builtInChevron])
        ) == nil)
        // Even with confirmed .absent overflow, a frame rebased left of the destination notch is refused.
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: externalFrame,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .absent,
            destinationNotchMaxX: 3416
        ) == nil)
        // A frame within the destination drawable lane succeeds with explicit coordinates.
        let seatedExternal = CGRect(x: 2200, y: 5, width: 80, height: 24)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: seatedExternal,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .present([builtInChevron]),
            destinationNotchMaxX: 3416
        ) == CGPoint(x: 3752, y: 307))
        // A mirrored frame starting at the chevron's leading edge and running past it still has its click
        // centre inside the chevron (3531...3555 -> centre 3543 inside 3531...3549) and must be refused.
        let straddlingExternal = CGRect(x: 2019, y: 5, width: 24, height: 24)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: straddlingExternal,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .present([builtInChevron])
        ) == nil)
        // Same-display item seated left of the chevron (not intersecting it) stays clickable.
        let sameBarLeft = CGRect(x: 3465.5, y: 294.5, width: 50.5, height: 24)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: sameBarLeft,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .present([builtInChevron])
        ) == sameBarLeft.center)
        // A seated item that only grazes the chevron keeps its click: the centre decides, not the overlap.
        let grazing = CGRect(x: 3547.5, y: 294.5, width: 24, height: 24)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: grazing,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .present([builtInChevron])
        ) == grazing.center)
        // Previously folded provenance refuses .unavailable overflow, but allows confirmed .absent.
        let unfolded = CGRect(x: 3661, y: 294.5, width: 84, height: 24)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: unfolded,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .unavailable,
            requireOverflowConfirmation: true
        ) == nil)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: unfolded,
            destinationDisplay: builtIn,
            displays: displays,
            overflow: .absent,
            requireOverflowConfirmation: true
        ) == unfolded.center)
        // An unlisted destination display is refused instead of silently dropping mirroring.
        let unplugged = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: seatedExternal,
            destinationDisplay: unplugged,
            displays: displays,
            overflow: .absent
        ) == nil)
        // Farther from the trailing edge than a narrower destination is wide, a frame rebases onto the neighbour's bar.
        let narrow = CGRect(x: 2560, y: 0, width: 1280, height: 800)
        #expect(ClickTargetCheck.verifiedClickPoint(
            for: CGRect(x: 1000, y: 5, width: 24, height: 24),
            destinationDisplay: narrow,
            displays: [external, narrow],
            overflow: .absent
        ) == nil)
    }

    @Test("Live click verification rejects the click if destination display changes during the overflow await")
    func resolvedLiveClickPointRefusesStaleDisplayAfterAwait() async {
        let external = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        let builtIn = CGRect(x: 2560, y: 290, width: 1512, height: 982)
        let displays = [external, builtIn]
        let frame = CGRect(x: 2200, y: 5, width: 80, height: 24)
        var reads = 0
        let shifted = await ClickTargetCheck.resolvedLiveClickPoint(
            for: frame,
            readDestination: {
                reads += 1
                if reads == 1 {
                    return (1, builtIn, 3416, displays)
                }
                return (2, external, nil, displays)
            },
            readOverflow: { _ in .absent }
        )
        #expect(shifted == nil)

        let stable = await ClickTargetCheck.resolvedLiveClickPoint(
            for: frame,
            readDestination: { (1, builtIn, 3416, displays) },
            readOverflow: { _ in .absent }
        )
        #expect(stable == CGPoint(x: 3752, y: 307))

        // Even when destination display stays unchanged, a source display resize during the await rejects.
        let resizedExternal = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        var resizeReads = 0
        let sourceResized = await ClickTargetCheck.resolvedLiveClickPoint(
            for: frame,
            readDestination: {
                resizeReads += 1
                if resizeReads == 1 {
                    return (1, builtIn, 3416, [external, builtIn])
                }
                return (1, builtIn, 3416, [resizedExternal, builtIn])
            },
            readOverflow: { _ in .absent }
        )
        #expect(sourceResized == nil)
    }

    @Test("Unified live click verification resolves cross-display expanded seats and fails closed on disagreement or display drift")
    func resolvedLiveClickPointWithDrawnBarAndDisagreement() async {
        let builtIn = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let extended = CGRect(x: 60, y: -720, width: 1280, height: 720)
        let displays = [builtIn, extended]
        let extendedAX = CGRect(x: 801, y: -717, width: 31, height: 24)
        let chevronFrame = CGRect(x: 979, y: 1, width: 18, height: 30)
        let expandedChevron = MenuBarAgentWindow.Entry(
            ownerPID: 678,
            frame: chevronFrame,
            agentIdentifier: "menu-bar-overflow-indicator-expanded"
        )
        let collapsedChevron = MenuBarAgentWindow.Entry(
            ownerPID: 678,
            frame: chevronFrame,
            isOverflowIndicator: true
        )
        let seatOnBuiltIn = MenuBarAgentWindow.Entry(
            ownerPID: 500,
            frame: CGRect(x: 920, y: 0, width: 31, height: 33)
        )

        // Cross-display single-item unfolded seat on an expanded overflow bar clicks the drawn seat directly,
        // and reads overflow before the drawn bar so a fresh overflow walk cannot outlive the drawn snapshot.
        var readOrder: [String] = []
        let expandedClick = await ClickTargetCheck.resolvedLiveClickPoint(
            for: extendedAX,
            ownerPID: 500,
            sourcePID: 500,
            readDestination: { (1, builtIn, 856, displays) },
            readDrawnBar: { _ in
                readOrder.append("drawn")
                return .settled([expandedChevron, seatOnBuiltIn])
            },
            readOverflow: { _ in
                readOrder.append("overflow")
                return .present([chevronFrame])
            }
        )
        #expect(expandedClick == seatOnBuiltIn.frame.center)
        #expect(readOrder == ["overflow", "drawn"])

        // Same coordinate left of a collapsed chevron is refused.
        let collapsedClick = await ClickTargetCheck.resolvedLiveClickPoint(
            for: extendedAX,
            ownerPID: 500,
            sourcePID: 500,
            readDestination: { (1, builtIn, 856, displays) },
            readDrawnBar: { _ in .settled([collapsedChevron, seatOnBuiltIn]) },
            readOverflow: { _ in .present([chevronFrame]) }
        )
        #expect(collapsedClick == nil)

        // Disagreed per-Space windows refuse the click.
        let disagreedClick = await ClickTargetCheck.resolvedLiveClickPoint(
            for: extendedAX,
            ownerPID: 500,
            sourcePID: 500,
            readDestination: { (1, builtIn, 856, displays) },
            readDrawnBar: { _ in .disagreed },
            readOverflow: { _ in .present([chevronFrame]) }
        )
        #expect(disagreedClick == nil)

        // Destination change during the drawn-bar await aborts instead of using a stale bar snapshot.
        var reads = 0
        let shiftedDuringDrawnRead = await ClickTargetCheck.resolvedLiveClickPoint(
            for: extendedAX,
            ownerPID: 500,
            sourcePID: 500,
            readDestination: {
                reads += 1
                return reads == 1 ? (1, builtIn, 856, displays) : (2, extended, nil, displays)
            },
            readDrawnBar: { _ in .settled([expandedChevron, seatOnBuiltIn]) },
            readOverflow: { _ in .present([chevronFrame]) }
        )
        #expect(shiftedDuringDrawnRead == nil)

        // Direct presser also fails closed when per-Space windows disagree.
        let item = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.disagreed"), title: "Status"),
            windowID: 12,
            ownerPID: 500,
            sourcePID: 500,
            bounds: CGRect(x: 1100, y: 4.5, width: 31, height: 24),
            title: "Status",
            isOnScreen: true
        )
        let disagreedPress = await MenuBarItemDirectPresser.pressPoint(
            for: item,
            displays: displays,
            drawnRead: { .disagreed },
            overflowOnDisplay: { _ in .absent },
            displayForFrame: { _ in 1 }
        )
        #expect(disagreedPress == nil)

        // Direct presser respects isMultiItemOwner, reads overflow before drawn bar, and never redirects onto a sole drawn sibling.
        let siblingEntry = MenuBarAgentWindow.Entry(ownerPID: 500, frame: CGRect(x: 1020, y: 0, width: 31, height: 33))
        var pressReadOrder: [String] = []
        let multiItemPress = await MenuBarItemDirectPresser.pressPoint(
            for: item,
            displays: displays,
            isMultiItemOwner: true,
            drawnRead: {
                pressReadOrder.append("drawn")
                return .settled([siblingEntry])
            },
            overflowOnDisplay: { _ in
                pressReadOrder.append("overflow")
                return .absent
            },
            displayForFrame: { _ in 1 }
        )
        #expect(multiItemPress == item.bounds.center)
        #expect(pressReadOrder == ["overflow", "drawn"])

        // Multi-item final bounds re-read rejects same-title sibling shift when one of two twins disappears.
        let twin0 = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.twins"), title: "Status", instanceIndex: 0),
            windowID: 20,
            ownerPID: 500,
            sourcePID: 500,
            bounds: CGRect(x: 1110, y: 4.5, width: 31, height: 24),
            title: "Status",
            isOnScreen: true
        )
        let twin1 = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.twins"), title: "Status", instanceIndex: 1),
            windowID: 21,
            ownerPID: 500,
            sourcePID: 500,
            bounds: CGRect(x: 1150, y: 4.5, width: 31, height: 24),
            title: "Status",
            isOnScreen: true
        )
        let shiftedSibling = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.twins"), title: "Status", instanceIndex: 0),
            windowID: 20,
            ownerPID: 500,
            sourcePID: 500,
            bounds: CGRect(x: 1150, y: 4.5, width: 31, height: 24),
            title: "Status",
            isOnScreen: true
        )
        let rejectedShift = try? await ClickBoundsRead.resolvedItem(
            for: twin0,
            exactMatchingAmong: [twin0, twin1],
            ownApp: { _ in [shiftedSibling] },
            everyApp: { [shiftedSibling] }
        )
        #expect(rejectedShift == nil)
        let matchedTwin = try? await ClickBoundsRead.resolvedItem(
            for: twin0,
            exactMatchingAmong: [twin0, twin1],
            ownApp: { _ in [twin0, twin1] },
            everyApp: { [twin0, twin1] }
        )
        #expect(matchedTwin?.windowID == 20)
    }

    @Test("Direct presser refuses folded provenance without settled drawn and overflow confirmation, while preserving ordinary fallback")
    func directPresserFoldedProvenanceAndStaleCorrection() async {
        let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let overflow = CGRect(x: 971, y: 1, width: 18, height: 30)
        let foldedBounds = CGRect(x: 904, y: 4.5, width: 84, height: 24)
        let foldedItem = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.folded"), title: "Status"),
            windowID: 10,
            ownerPID: 500,
            sourcePID: 500,
            bounds: foldedBounds,
            title: "Status",
            isOnScreen: true,
            isFoldedBehindNativeOverflow: true
        )
        // Folded provenance + unavailable overflow + failed drawn read must refuse.
        let blocked = await MenuBarItemDirectPresser.pressPoint(
            for: foldedItem,
            displays: [display],
            drawnEntries: { nil },
            overflowOnDisplay: { _ in .unavailable },
            displayForFrame: { _ in 1 }
        )
        #expect(blocked == nil)

        // Fresh unique unfolded drawn seat + confirmed overflow observation succeeds, even when item had stale folded bounds.
        let unfoldedSeat = CGRect(x: 1101, y: 4.5, width: 84, height: 24)
        let unfoldedEntries = [
            MenuBarAgentWindow.Entry(ownerPID: 500, frame: CGRect(x: 1101, y: 0, width: 84, height: 33)),
            MenuBarAgentWindow.Entry(ownerPID: 678, frame: overflow, isOverflowIndicator: true),
        ]
        let recovered = await MenuBarItemDirectPresser.pressPoint(
            for: foldedItem,
            displays: [display],
            drawnEntries: { unfoldedEntries },
            overflowOnDisplay: { _ in .present([overflow]) },
            displayForFrame: { _ in 1 }
        )
        #expect(recovered == unfoldedSeat.center)

        // Ordinary item without folded provenance keeps AX fallback when drawn read and overflow walk are unavailable.
        let ordinaryItem = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.ordinary"), title: "Status"),
            windowID: 11,
            ownerPID: 501,
            sourcePID: 501,
            bounds: unfoldedSeat,
            title: "Status",
            isOnScreen: true,
            isFoldedBehindNativeOverflow: false
        )
        let fallback = await MenuBarItemDirectPresser.pressPoint(
            for: ordinaryItem,
            displays: [display],
            drawnEntries: { nil },
            overflowOnDisplay: { _ in .unavailable },
            displayForFrame: { _ in 1 }
        )
        #expect(fallback == unfoldedSeat.center)

        // pressTarget preserves folded provenance from the original item across reveal resolution.
        let freshUnfoldedTarget = MenuBarItem(
            tag: foldedItem.tag,
            windowID: foldedItem.windowID,
            ownerPID: foldedItem.ownerPID,
            sourcePID: foldedItem.sourcePID,
            bounds: unfoldedSeat,
            title: foldedItem.title,
            isOnScreen: true,
            isFoldedBehindNativeOverflow: false
        )
        let resolvedTarget = ClickBoundsRead.pressTarget(for: foldedItem, among: [freshUnfoldedTarget])
        #expect(resolvedTarget?.isFoldedBehindNativeOverflow == true)
    }

    @Test
    func `parked, off-bar, empty and too-wide frames are refused`() {
        #expect(ClickTargetCheck.rejection(for: CGRect(x: -1, y: 0, width: 24, height: 30), barWidth: 1512, displays: Self.screens) == .parked)
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 7, y: 1068, width: 24, height: 30), barWidth: 1512, displays: Self.screens) == .offBar)
        #expect(ClickTargetCheck.rejection(for: .zero, barWidth: 1512, displays: Self.screens) == .empty)
        #expect(ClickTargetCheck.rejection(for: .null, barWidth: 1512, displays: Self.screens) == .empty)
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 0, y: 0, width: 1512, height: 30), barWidth: 1512, displays: Self.screens) == .tooWide)
    }

    @Test
    func `a wide status item with text is clicked, and the width check needs a bar`() {
        let textItem = CGRect(x: 900, y: 0, width: 320, height: 30)
        #expect(ClickTargetCheck.rejection(for: textItem, barWidth: 1512, displays: Self.screens) == nil)
        #expect(ClickTargetCheck.rejection(for: CGRect(x: 0, y: 0, width: 3000, height: 30), barWidth: 0, displays: Self.screens) == nil)
    }

    @Test
    func `the width check uses the bar the frame sits on`() {
        let displays = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 1512, y: 0, width: 800, height: 600)]
        let textItem = CGRect(x: 900, y: 0, width: 450, height: 30)
        #expect(ClickTargetCheck.barWidth(for: textItem, displays: displays) == 1512)
        #expect(ClickTargetCheck.rejection(for: textItem, barWidth: ClickTargetCheck.barWidth(for: textItem, displays: displays), displays: displays) == nil)
        #expect(ClickTargetCheck.barWidth(for: CGRect(x: 1700, y: 0, width: 24, height: 30), displays: displays) == 800)
        #expect(ClickTargetCheck.barWidth(for: CGRect(x: -400, y: 0, width: 24, height: 30), displays: displays) == 1512)
        #expect(ClickTargetCheck.barWidth(for: textItem, displays: []) == 0)
    }

    @Test
    func `the budget allows a burst of clicks, then refuses until the window passes`() {
        var budget = SyntheticClickBudget()
        let start = ContinuousClock.now
        for offset in 0 ..< SyntheticClickBudget.limit {
            let taken = budget.take(now: start + .milliseconds(offset))
            #expect(taken)
        }
        let overBudget = budget.take(now: start + .seconds(1))
        #expect(!overBudget)
        let afterWindow = budget.take(now: start + SyntheticClickBudget.window + .milliseconds(1))
        #expect(afterWindow)
    }

    /// The click warps the pointer and waits before it can restore it, so that
    /// wait must not end early when the click is cancelled.
    @MainActor
    @Test("The event wait runs to its end when the click is cancelled")
    func eventSleepOutlastsCancellation() async {
        let manager = AppState().itemManager
        let wait = Duration.milliseconds(50)
        let task = Task { @MainActor in
            let start = ContinuousClock.now
            await manager.eventSleep(for: wait)
            return start.duration(to: .now)
        }
        task.cancel()
        let elapsed = await task.value
        #expect(elapsed >= wait)
    }
}
