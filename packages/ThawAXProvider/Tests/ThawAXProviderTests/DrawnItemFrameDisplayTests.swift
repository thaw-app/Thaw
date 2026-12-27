//
//  DrawnItemFrameDisplayTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
import ThawAXCore
@testable import ThawAXProvider

/// Pins how drawn-frame clicks and crops behave when more than one display has a bar.
@Suite("Drawn item frame across displays")
struct DrawnItemFrameDisplayTests {
    private static let agent: pid_t = 786
    private static let driveDx: pid_t = 1096
    private static let windowManager: pid_t = 964

    private static func entry(_ pid: pid_t, x: CGFloat, width: CGFloat) -> MenuBarAgentWindow.Entry {
        MenuBarAgentWindow.Entry(ownerPID: pid, frame: CGRect(x: x, y: 0, width: width, height: 33))
    }

    /// 2026-11-11, left display's bar active: DockDoor read at x=-191, but the click went to
    /// x=1722.5, where MenuBarAgent's first window, the main display's bar, draws it.
    private static let displays = [
        CGRect(x: 0, y: 0, width: 1920, height: 1080),
        CGRect(x: -2048, y: 0, width: 2048, height: 1152),
    ]
    private static let dockDoor: pid_t = 79536
    private static let onSecondDisplay = CGRect(x: -191, y: 3, width: 24, height: 24)
    private static let mainBar = [
        entry(agent, x: 1088, width: 22),
        entry(dockDoor, x: 1722.5, width: 38),
    ]

    @Test("Another display's bar neither moves the click there nor makes the frame a phantom")
    func anotherDisplaysBarIsIgnored() {
        let click = DrawnItemFrame.clickFrame(
            for: Self.onSecondDisplay, ownerPID: Self.dockDoor, sourcePID: nil, in: Self.mainBar, displays: Self.displays
        )

        #expect(click == Self.onSecondDisplay)
        #expect(DrawnItemFrame.drawnFrame(for: Self.onSecondDisplay, ownerPID: Self.dockDoor, sourcePID: nil, in: Self.mainBar, displays: Self.displays) == nil)
        #expect(!DrawnItemFrame.isPhantom(Self.onSecondDisplay, ownerPID: Self.dockDoor, sourcePID: nil, in: Self.mainBar, displays: Self.displays))
    }

    @Test("The bar of the item's own display is still used")
    func ownDisplaysBarIsUsed() {
        let drawn = DrawnItemFrame.clickFrame(
            for: CGRect(x: 1741, y: 3, width: 24, height: 24), ownerPID: Self.dockDoor, sourcePID: nil, in: Self.mainBar, displays: Self.displays
        )

        #expect(drawn?.minX == 1722.5)
        #expect(drawn?.width == 38)
    }

    @Test("With stacked displays, an item drawn at the same x on the other bar doesn't make the frame a phantom")
    func stackedDisplaysShareX() {
        let displays = [CGRect(x: 0, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: -1152, width: 2048, height: 1152)]
        let onUpperBar = CGRect(x: 926, y: -1149, width: 20, height: 24)
        let lowerBar = [Self.entry(Self.windowManager, x: 926, width: 24)]

        #expect(DrawnItemFrame.isPhantom(onUpperBar, ownerPID: Self.driveDx, sourcePID: nil, in: lowerBar), "Without displays, the x alone decides")
        #expect(!DrawnItemFrame.isPhantom(onUpperBar, ownerPID: Self.driveDx, sourcePID: nil, in: lowerBar, displays: displays))
        #expect(DrawnItemFrame.clickFrame(for: onUpperBar, ownerPID: Self.driveDx, sourcePID: nil, in: lowerBar, displays: displays) == onUpperBar)
    }

    @Test("An item folded behind the native overflow arrow returns no click frame so clicks never hit a neighbour")
    func foldedItemRefusesClickFrame() {
        let foldedPID: pid_t = 100
        let overflow = MenuBarAgentWindow.Entry(
            ownerPID: Self.agent,
            frame: CGRect(x: 971, y: 1, width: 18, height: 30),
            isOverflowIndicator: true
        )
        let foldedEntry = MenuBarAgentWindow.Entry(
            ownerPID: foldedPID,
            frame: CGRect(x: 904, y: 0, width: 84, height: 33)
        )
        let foldedBar = [foldedEntry, overflow]
        let synthesizedBounds = CGRect(x: 904, y: 4.5, width: 84, height: 24)

        #expect(DrawnItemFrame.clickFrame(
            for: synthesizedBounds,
            ownerPID: foldedPID,
            sourcePID: foldedPID,
            in: foldedBar
        ) == nil)

        // Even without a unique drawn entry (and with no overlapping neighbour to trigger phantom rejection),
        // an AX frame spanning the overflow arrow is rejected.
        #expect(DrawnItemFrame.clickFrame(
            for: synthesizedBounds,
            ownerPID: 99999,
            sourcePID: nil,
            in: foldedBar
        ) == nil)

        // A fresh, unique, unfolded drawn seat supersedes a stale folded AX frame.
        let unfoldedBounds = CGRect(x: 1101, y: 4.5, width: 84, height: 24)
        let unfoldedBar = [
            MenuBarAgentWindow.Entry(ownerPID: foldedPID, frame: CGRect(x: 1101, y: 0, width: 84, height: 33)),
            overflow,
        ]
        #expect(DrawnItemFrame.clickFrame(
            for: synthesizedBounds,
            ownerPID: foldedPID,
            sourcePID: foldedPID,
            in: unfoldedBar
        ) == unfoldedBounds)

        // When drawn verification is required (folded provenance), missing or unsettled drawn reads refuse clicking,
        // whereas a settled unique unfolded drawn seat succeeds.
        #expect(DrawnItemFrame.clickFrame(
            for: unfoldedBounds,
            ownerPID: foldedPID,
            sourcePID: foldedPID,
            in: nil,
            requireDrawnVerification: true
        ) == nil)
        #expect(DrawnItemFrame.clickFrame(
            for: unfoldedBounds,
            ownerPID: foldedPID,
            sourcePID: foldedPID,
            in: unfoldedBar,
            requireDrawnVerification: true
        ) == unfoldedBounds)
    }

    private static let appPID: pid_t = 100
    private static let peerPID: pid_t = 200
    private static let builtIn = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private static let extended = CGRect(x: 60, y: -720, width: 1280, height: 720)
    private static let bothDisplays = [builtIn, extended]
    private static let extendedAX = CGRect(x: 801, y: -717, width: 31, height: 24)
    private static let chevronFrame = CGRect(x: 979, y: 1, width: 18, height: 30)
    private static let expandedChevron = MenuBarAgentWindow.Entry(
        ownerPID: agent,
        frame: chevronFrame,
        agentIdentifier: "menu-bar-overflow-indicator-expanded"
    )
    private static let collapsedChevron = MenuBarAgentWindow.Entry(
        ownerPID: agent,
        frame: chevronFrame,
        isOverflowIndicator: true
    )

    /// Aims the cross-display click at `Self.builtIn`, the destination, for the owner `Self.appPID`.
    private static func crossDisplayClick(in bar: [MenuBarAgentWindow.Entry]) -> CGRect? {
        DrawnItemFrame.clickFrame(
            for: extendedAX,
            ownerPID: appPID,
            sourcePID: nil,
            in: bar,
            displays: bothDisplays,
            destinationDisplay: builtIn
        )
    }

    @Test("Cross-display click aims directly at the destination display's unfolded drawn seat and refuses folded or absent seats")
    func crossDisplayClickFrame() {
        let unfolded = MenuBarAgentWindow.Entry(ownerPID: Self.appPID, frame: CGRect(x: 920, y: 0, width: 31, height: 33))
        let folded = MenuBarAgentWindow.Entry(ownerPID: Self.appPID, frame: CGRect(x: 965, y: 0, width: 31, height: 33))
        #expect(Self.crossDisplayClick(in: [Self.expandedChevron, unfolded]) == unfolded.frame)
        #expect(Self.crossDisplayClick(in: [Self.expandedChevron, folded]) == nil)
        #expect(Self.crossDisplayClick(in: [Self.expandedChevron, Self.entry(Self.peerPID, x: 1050, width: 24)]) == nil)
    }

    @Test("A retained AX slot left of a collapsed chevron is hidden on both same-display and cross-display clicks")
    func retainedSlotLeftOfCollapsedChevron() {
        let retainedLeftEntry = MenuBarAgentWindow.Entry(
            ownerPID: Self.appPID,
            frame: CGRect(x: 920, y: 0, width: 31, height: 33)
        )
        let bar = [Self.collapsedChevron, retainedLeftEntry]
        #expect(Self.crossDisplayClick(in: bar) == nil)
        #expect(DrawnItemFrame.clickFrame(
            for: CGRect(x: 920, y: 4.5, width: 31, height: 24),
            ownerPID: Self.appPID,
            sourcePID: nil,
            in: bar,
            displays: Self.bothDisplays
        ) == nil)
    }

    @Test("Transient pills stay clickable left of a collapsed chevron, and are hidden when the chevron expands")
    func transientPillsAroundTheChevron() {
        let pillFrame = CGRect(x: 905, y: 4.5, width: 50, height: 24)
        let pillEntry = MenuBarAgentWindow.Entry(
            ownerPID: Self.agent,
            frame: CGRect(x: 905, y: 0, width: 50, height: 33),
            agentIdentifier: "live-activity-pill-com.example.live"
        )
        let agentClock = Self.entry(Self.agent, x: 1400, width: 40)
        #expect(DrawnItemFrame.clickFrame(
            for: pillFrame,
            ownerPID: Self.agent,
            sourcePID: nil,
            in: [Self.collapsedChevron, pillEntry, agentClock],
            displays: Self.bothDisplays,
            isTransientIndicator: true
        ) == pillFrame)
        #expect(DrawnItemFrame.clickFrame(
            for: pillFrame,
            ownerPID: Self.agent,
            sourcePID: nil,
            in: [Self.expandedChevron, pillEntry, agentClock],
            displays: Self.bothDisplays,
            isTransientIndicator: true
        ) == nil)
    }

    @Test("Disagreed per-Space windows fail closed on both same-display and cross-display clicks")
    func disagreedWindowsFailClosed() {
        #expect(DrawnItemFrame.clickFrame(
            for: Self.extendedAX,
            ownerPID: Self.appPID,
            sourcePID: nil,
            in: MenuBarAgentWindow.SettledRead.disagreed,
            displays: Self.bothDisplays,
            destinationDisplay: Self.builtIn
        ) == nil)
        #expect(DrawnItemFrame.clickFrame(
            for: CGRect(x: 1100, y: 4.5, width: 31, height: 24),
            ownerPID: Self.appPID,
            sourcePID: nil,
            in: MenuBarAgentWindow.SettledRead.disagreed,
            displays: Self.bothDisplays
        ) == nil)
    }

    @Test("Multi-item owners never snap to a sole drawn sibling and validate mirrored seats against phantoms")
    func multiItemOwnerCrossDisplayAndSameDisplaySafety() {
        let appPID: pid_t = 100
        let peerPID: pid_t = 200
        let builtIn = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let extended = CGRect(x: 60, y: -720, width: 1280, height: 720)
        let displays = [builtIn, extended]
        // extended maxX = 1340; extendedAX at x=1100 sits 240 pt from trailing edge -> mirrored on builtIn at x=1272.
        let extendedAX = CGRect(x: 1100, y: -717, width: 30, height: 24)
        let soleSiblingOnBuiltIn = MenuBarAgentWindow.Entry(ownerPID: appPID, frame: CGRect(x: 1020, y: 0, width: 30, height: 33))
        let foreignAtMirrored = MenuBarAgentWindow.Entry(ownerPID: peerPID, frame: CGRect(x: 1272, y: 0, width: 30, height: 33))

        // Cross-display multi-item owner with only 1 drawn entry does not redirect to sibling at x=1020,
        // and rejects when a foreign item occupies the mirrored coordinate (x=1272).
        #expect(DrawnItemFrame.clickFrame(
            for: extendedAX,
            ownerPID: appPID,
            sourcePID: nil,
            in: [soleSiblingOnBuiltIn, foreignAtMirrored],
            displays: displays,
            destinationDisplay: builtIn,
            isMultiItemOwner: true
        ) == nil)

        // When the mirrored seat is clear and unfolded, it preserves axFrame for mirroring rather than snapping to sibling.
        #expect(DrawnItemFrame.clickFrame(
            for: extendedAX,
            ownerPID: appPID,
            sourcePID: nil,
            in: [soleSiblingOnBuiltIn],
            displays: displays,
            destinationDisplay: builtIn,
            isMultiItemOwner: true
        ) == extendedAX)

        // Folded provenance (requireDrawnVerification) refuses multi-item fallback without unique identity.
        #expect(DrawnItemFrame.clickFrame(
            for: extendedAX,
            ownerPID: appPID,
            sourcePID: nil,
            in: [soleSiblingOnBuiltIn],
            displays: displays,
            destinationDisplay: builtIn,
            isMultiItemOwner: true,
            requireDrawnVerification: true
        ) == nil)

        // Same-display multi-item owner likewise keeps its clear axFrame instead of snapping to a sole drawn sibling.
        let clearSameBarAX = CGRect(x: 1272, y: 4.5, width: 30, height: 24)
        #expect(DrawnItemFrame.clickFrame(
            for: clearSameBarAX,
            ownerPID: appPID,
            sourcePID: nil,
            in: [soleSiblingOnBuiltIn],
            displays: displays,
            isMultiItemOwner: true
        ) == clearSameBarAX)
    }
}
