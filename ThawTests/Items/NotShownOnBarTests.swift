//
//  NotShownOnBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Geometry identifies items assigned Visible that macOS is not drawing.
@MainActor
struct NotShownOnBarTests {
    private static let screens = [
        CGRect(x: 0, y: 0, width: 2560, height: 1440),
        CGRect(x: 2560, y: 290, width: 1710, height: 1107),
    ]

    @Test("A lower bar's own seat is shown, but shared seats and frames below it are not")
    func lowerDisplaySeats() {
        let seated = item("A", x: 3600, y: 295, windowID: 1)
        let neighbour = item("B", x: 3630, y: 295, windowID: 2)
        let phantom = item("C", x: 3600, y: 295, windowID: 3)
        let parked = item("D", x: 3600, y: 1068, windowID: 4)
        #expect(!NotShownOnBar.looksNotShown(seated, among: [seated, neighbour], screens: Self.screens))
        #expect(NotShownOnBar.looksNotShown(seated, among: [seated, phantom], screens: Self.screens))
        #expect(NotShownOnBar.looksNotShown(parked, among: [parked], screens: Self.screens))
    }

    private func item(_ title: String, x: CGFloat, y: CGFloat = 3, width: CGFloat = 24, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item(title, x: x, y: y, width: width, windowID: windowID)
    }

    @Test("an item on a seat of its own is shown")
    func ownSeatIsShown() {
        let a = item("A", x: 1600, windowID: 1)
        let b = item("B", x: 1630, windowID: 2)
        #expect(!NotShownOnBar.looksNotShown(a, among: [a, b], screens: Self.screens))
    }

    @Test("an item reporting another item's seat is not shown")
    func sharedSeatIsNotShown() {
        let under = item("Under", x: 1747, width: 25, windowID: 1)
        let over = item("Over", x: 1745, width: 27, windowID: 2)
        #expect(NotShownOnBar.looksNotShown(under, among: [under, over], screens: Self.screens))
    }

    @Test("an item folded behind the overflow arrow is not shown, even alone on its frame")
    func foldedIsNotShown() {
        let alone = item("Folded", x: 1600, windowID: 1)
        let folded = alone.replacing(tag: alone.tag, isFoldedBehindNativeOverflow: true)
        #expect(NotShownOnBar.looksNotShown(folded, among: [folded], screens: Self.screens))
    }

    @Test("an item below the bar is not shown")
    func belowTheBarIsNotShown() {
        let lost = item("Lost", x: 1600, y: 1157, windowID: 1)
        #expect(NotShownOnBar.looksNotShown(lost, among: [lost], screens: Self.screens))
    }

    @Test("an item with no size is not shown")
    func zeroSizeIsNotShown() {
        let flat = item("Flat", x: 1600, width: 0, windowID: 1)
        #expect(NotShownOnBar.looksNotShown(flat, among: [flat], screens: Self.screens))
    }

    @Test("Behind macOS's overflow arrow, a Visible item parked at x = -1 or on another item's seat is off the bar")
    func overflowedItemsAreOffTheBar() {
        let seated = item("Seated", x: 1600, windowID: 1)
        let neighbour = item("Neighbour", x: 1630, windowID: 2)
        let parked = item("Parked", x: -1, windowID: 3)
        let underSeated = item("Under", x: 1600, windowID: 4)

        #expect(!NotShownOnBar.isLeftOffTheBar(neighbour, among: [seated, neighbour], screens: Self.screens))
        #expect(NotShownOnBar.isLeftOffTheBar(parked, among: [seated, parked], screens: Self.screens))
        #expect(NotShownOnBar.isLeftOffTheBar(underSeated, among: [seated, underSeated], screens: Self.screens))
    }

    @Test("parkingEvidence separates definite parking from ambiguous symmetric overlap")
    func parkingEvidenceDistinguishesDefiniteFromOverlap() {
        let seated = item("Seated", x: 1600, width: 50, windowID: 1)
        let overlapping = item("Overlap", x: 1612, width: 68, windowID: 2)
        let sentinel = item("Sentinel", x: -1, width: 40, windowID: 3)
        let behindArrow = item("BehindArrow", x: 905, width: 159, windowID: 4)
        let arrowBounds = [CGRect(x: 1047, y: 1, width: 18, height: 30)]

        #expect(NotShownOnBar.parkingEvidence(
            sentinel,
            among: [seated, sentinel],
            screens: Self.screens,
            overflowControlBounds: arrowBounds
        ) == .definite)
        #expect(NotShownOnBar.parkingEvidence(
            behindArrow,
            among: [seated, behindArrow],
            screens: Self.screens,
            overflowControlBounds: arrowBounds
        ) == .definite)
        #expect(NotShownOnBar.parkingEvidence(
            overlapping,
            among: [seated, overlapping],
            screens: Self.screens
        ) == .overlap)
        #expect(NotShownOnBar.parkingEvidence(
            seated,
            among: [seated],
            screens: Self.screens
        ) == .none)
        let markedFolded = seated.replacing(tag: seated.tag, isFoldedBehindNativeOverflow: true)
        #expect(NotShownOnBar.parkingEvidence(markedFolded, among: [markedFolded], screens: Self.screens) == .definite)
    }

    @Test("visibleOnBarPeers keeps only visible unconcealed on-bar items on the active display")
    func visibleOnBarPeersFiltersHiddenAndOffDisplayItems() {
        let primaryDisplay = Self.screens[0]
        let visible = item("Visible", x: 1200, width: 30, windowID: 1)
        let concealed = item("Concealed", x: 1200, width: 30, windowID: 2)
        let otherDisplay = item("Other", x: 3600, y: 295, width: 30, windowID: 3)
        let sentinel = item("Sentinel", x: -1, width: 30, windowID: 4)

        let peers = NotShownOnBar.visibleOnBarPeers(
            in: [visible, concealed, otherDisplay, sentinel],
            on: primaryDisplay
        ) { candidate in
            candidate.windowID != concealed.windowID
        }
        #expect(peers.map(\.windowID) == [visible.windowID])
    }

    @Test("partitionVisibleLane separates seated, definite-parked, ambiguous-overlap, and concealed items")
    func partitionVisibleLaneSeparatesBuckets() {
        let primaryDisplay = Self.screens[0]
        let seated = item("Medium", x: 1109, width: 68, windowID: 1)
        let wifi = item("WiFi", x: 1237, width: 22, windowID: 2)
        let parked = item("Wide", x: 905, width: 159, windowID: 3)
        let concealed = item("HiddenPeer", x: 1109, width: 30, windowID: 4)
        let overlapA = item("OverlapA", x: 1400, width: 40, windowID: 5)
        let overlapB = item("OverlapB", x: 1405, width: 40, windowID: 6)
        let arrowBounds = [CGRect(x: 1047, y: 1, width: 18, height: 30)]
        let allItems = [seated, wifi, parked, concealed, overlapA, overlapB]
        let uidWidths = Dictionary(uniqueKeysWithValues: allItems.map { ($0.uniqueIdentifier, $0.bounds.width) })

        let partition = NotShownOnBar.partitionVisibleLane(
            .init(
                visibleLive: allItems,
                allItems: allItems,
                visibleControlWidth: 31,
                uidWidths: uidWidths,
                displayBounds: primaryDisplay,
                screens: Self.screens,
                overflowControlBounds: arrowBounds,
                isBarSettled: true
            ),
            isAuthoredVisible: { _ in true },
            isConcealed: { $0.windowID == concealed.windowID }
        )
        #expect(partition.concealedCount == 1)
        #expect(partition.parkedItems.count == 1)
        #expect(partition.parkedItems.first?.measuredWidth == 159)
        // Only Medium (68) + WiFi (22) + Thaw control (31) = 121 count as confirmed seated;
        // ambiguous symmetric overlaps (OverlapA, OverlapB) are neither seated nor definite-parked.
        #expect(partition.seatedWidth == 121)
        #expect(partition.seatedCanonicalUIDs.count == 2)
    }

    /// Field 19:00: two timers folded Thaw's icon and three iStat Menus readouts, 392 points were
    /// wanted, 286 drawn, and the pass learned nothing because the folded ones were in no fresh read.
    @Test("Items missing from a read that every owner answered count as folded while the arrow is up", arguments: [true, false])
    func missingItemsCountAsFolded(arrowUp: Bool) {
        let seated = item("Weather", x: 1200, width: 60, windowID: 1)
        let folded = item("Memory", x: 1088, width: 29, windowID: 2)
        let items = [seated, folded]
        let partition = NotShownOnBar.partitionVisibleLane(
            .init(
                visibleLive: items,
                allItems: items,
                visibleControlWidth: 21,
                uidWidths: Dictionary(uniqueKeysWithValues: items.map { ($0.uniqueIdentifier, $0.bounds.width) }),
                displayBounds: Self.screens[0],
                screens: Self.screens,
                overflowControlBounds: [],
                isBarSettled: true,
                includeVisibleControlPeer: false,
                freshCanonicalUIDs: [MenuBarItemTag.canonicalPersistentIdentifier(seated.uniqueIdentifier)],
                countsMissingAsFolded: arrowUp
            ),
            isAuthoredVisible: { _ in true },
            isConcealed: { _ in false }
        )
        #expect(partition.parkedItems.map(\.measuredWidth) == (arrowUp ? [29] : []))
        #expect(partition.seatedWidth == 81)
    }

    @Test("Recovered control geometry does not make a fresh seated item look overlapped when excluded from peers")
    func recoveredControlExcludedFromPeersKeepsSeatedItem() {
        let primaryDisplay = Self.screens[0]
        let staleControl = ItemsFixture.item(
            MenuBarItemTag.visibleControlItem.title,
            tag: .visibleControlItem,
            x: 1109,
            y: 4.5,
            width: 31,
            windowID: 10
        )
        let freshMedium = item("Medium", x: 1109, width: 68, windowID: 11)
        let freshWiFi = item("WiFi", x: 1237, width: 22, windowID: 12)
        let allItems = [staleControl, freshMedium, freshWiFi]
        let visibleLive = [freshMedium, freshWiFi]
        let uidWidths = [freshMedium.uniqueIdentifier: CGFloat(68), freshWiFi.uniqueIdentifier: CGFloat(22)]

        let partition = NotShownOnBar.partitionVisibleLane(
            .init(
                visibleLive: visibleLive,
                allItems: allItems,
                visibleControlWidth: 31,
                uidWidths: uidWidths,
                displayBounds: primaryDisplay,
                screens: Self.screens,
                overflowControlBounds: [],
                isBarSettled: true,
                includeVisibleControlPeer: false
            ),
            isAuthoredVisible: { _ in true },
            isConcealed: { _ in false }
        )
        #expect(partition.seatedWidth == 121)
        #expect(partition.seatedCanonicalUIDs.count == 2)
        #expect(partition.parkedItems.isEmpty)
    }

    @Test("Items seated on another display do not count toward the active display's seated width")
    func otherDisplayItemsAreIgnoredForActiveDisplayPartition() {
        let primaryDisplay = Self.screens[0]
        let onPrimary = item("Medium", x: 1109, width: 68, windowID: 1)
        let onSecondary = item("External", x: 3600, y: 295, width: 90, windowID: 2)
        let allItems = [onPrimary, onSecondary]
        let uidWidths = [onPrimary.uniqueIdentifier: CGFloat(68), onSecondary.uniqueIdentifier: CGFloat(90)]

        #expect(NotShownOnBar.parkingEvidence(
            onSecondary,
            among: [onPrimary],
            screens: Self.screens,
            activeDisplayBounds: primaryDisplay
        ) == .otherDisplay)

        let partition = NotShownOnBar.partitionVisibleLane(
            .init(
                visibleLive: allItems,
                allItems: allItems,
                visibleControlWidth: 31,
                uidWidths: uidWidths,
                displayBounds: primaryDisplay,
                screens: Self.screens,
                overflowControlBounds: [],
                isBarSettled: true
            ),
            isAuthoredVisible: { _ in true },
            isConcealed: { _ in false }
        )
        #expect(partition.seatedWidth == 99)
        #expect(partition.seatedCanonicalUIDs.count == 1)
        #expect(partition.parkedItems.isEmpty)
    }

    @Test("Both wide and narrow items folded behind the native overflow arrow look not shown and classify as definite parked")
    func foldedItemsMatchAcrossNotShownAndPartition() {
        let overflow = [CGRect(x: 971, y: 1, width: 18, height: 30)]
        let foldedMedium = ItemsFixture.item("Medium", bundle: "com.example.medium", x: 904, width: 84, windowID: 1)
        let narrowFolded = ItemsFixture.item("Narrow", bundle: "com.example.narrow", x: 980, width: 8, windowID: 2)
        let seatedWide = ItemsFixture.item("Wide", bundle: "com.example.wide", x: 1033, width: 145, windowID: 3)
        let items = [foldedMedium, narrowFolded, seatedWide]

        #expect(NotShownOnBar.looksNotShown(foldedMedium, among: items, screens: Self.screens, overflowControlBounds: overflow))
        #expect(NotShownOnBar.looksNotShown(narrowFolded, among: items, screens: Self.screens, overflowControlBounds: overflow))
        #expect(!NotShownOnBar.looksNotShown(seatedWide, among: items, screens: Self.screens, overflowControlBounds: overflow))

        let uidWidths = Dictionary(uniqueKeysWithValues: items.map { ($0.uniqueIdentifier, $0.bounds.width) })
        let partition = NotShownOnBar.partitionVisibleLane(
            .init(
                visibleLive: items,
                allItems: items,
                visibleControlWidth: 31,
                uidWidths: uidWidths,
                displayBounds: Self.screens[0],
                screens: Self.screens,
                overflowControlBounds: overflow,
                isBarSettled: true
            ),
            isAuthoredVisible: { _ in true },
            isConcealed: { _ in false }
        )
        #expect(Set(partition.parkedItems.map(\.canonicalUID)) == [
            MenuBarItemTag.canonicalPersistentIdentifier(foldedMedium.uniqueIdentifier),
            MenuBarItemTag.canonicalPersistentIdentifier(narrowFolded.uniqueIdentifier),
        ])
        #expect(partition.seatedCanonicalUIDs == [
            MenuBarItemTag.canonicalPersistentIdentifier(seatedWide.uniqueIdentifier),
        ])
        #expect(partition.seatedWidth == 176)
    }

    @Test("Merged partial reads ignore stale non-fresh items for parked and peer classification")
    func mergedReadIgnoresStaleNonFreshItems() {
        let overflow = [CGRect(x: 971, y: 1, width: 18, height: 30)]
        let freshFolded = ItemsFixture.item("Medium", bundle: "com.example.medium", x: 904, width: 84, windowID: 1)
        let freshSeated = ItemsFixture.item("Seated", bundle: "com.example.seated", x: 1109, width: 40, windowID: 2)
        let staleMergedParked = ItemsFixture.item("Stale", bundle: "com.example.stale", x: -1, width: 60, windowID: 3)
        let items = [freshFolded, freshSeated, staleMergedParked]
        let freshUIDs: Set<String> = [
            MenuBarItemTag.canonicalPersistentIdentifier(freshFolded.uniqueIdentifier),
            MenuBarItemTag.canonicalPersistentIdentifier(freshSeated.uniqueIdentifier),
        ]
        let uidWidths = Dictionary(uniqueKeysWithValues: items.map { ($0.uniqueIdentifier, $0.bounds.width) })
        let partition = NotShownOnBar.partitionVisibleLane(
            .init(
                visibleLive: items,
                allItems: items,
                visibleControlWidth: 31,
                uidWidths: uidWidths,
                displayBounds: Self.screens[0],
                screens: Self.screens,
                overflowControlBounds: overflow,
                isBarSettled: true,
                includeVisibleControlPeer: false,
                freshCanonicalUIDs: freshUIDs
            ),
            isAuthoredVisible: { _ in true },
            isConcealed: { _ in false }
        )
        #expect(partition.parkedItems.map(\.canonicalUID) == [
            MenuBarItemTag.canonicalPersistentIdentifier(freshFolded.uniqueIdentifier),
        ])
        #expect(partition.seatedCanonicalUIDs == [
            MenuBarItemTag.canonicalPersistentIdentifier(freshSeated.uniqueIdentifier),
        ])
    }

    @Test("Retained non-fresh observations do not advance not-shown streaks or mark fresh seated items as overlapped")
    func retainedPartialReadsDoNotAdvanceStreaksOrPoisonFreshPeers() {
        let parked = ItemsFixture.item("Parked", bundle: "com.example.parked", x: -1, width: 40, windowID: 1)
        let seated = ItemsFixture.item("Seated", bundle: "com.example.seated", x: 1100, width: 40, windowID: 2)
        let staleOverlapper = ItemsFixture.item("Stale", bundle: "com.example.stale", x: 1100, width: 40, windowID: 3)
        let visible = [parked, seated, staleOverlapper]
        let parkedUID = MenuBarItemTag.canonicalPersistentIdentifier(parked.uniqueIdentifier)
        let seatedUID = MenuBarItemTag.canonicalPersistentIdentifier(seated.uniqueIdentifier)

        // Pass 1: fresh read observes parked off-bar once (streak = 1) and seated on its own frame.
        let pass1 = NotShownOnBar.updatedNotShownStreaks(
            previous: [:],
            visible: visible,
            screens: Self.screens,
            overflowControlBounds: [],
            freshCanonicalUIDs: [parkedUID, seatedUID]
        )
        #expect(pass1[parked.tag] == 1)
        #expect(pass1[seated.tag] == nil)

        // Passes 2 & 3: retained partial reads omit parked and staleOverlapper from freshCanonicalUIDs.
        // Parked keeps streak 1 (never reaches threshold 3), and staleOverlapper cannot mark seated as not shown.
        let pass2 = NotShownOnBar.updatedNotShownStreaks(
            previous: pass1,
            visible: visible,
            screens: Self.screens,
            overflowControlBounds: [],
            freshCanonicalUIDs: [seatedUID]
        )
        let pass3 = NotShownOnBar.updatedNotShownStreaks(
            previous: pass2,
            visible: visible,
            screens: Self.screens,
            overflowControlBounds: [],
            freshCanonicalUIDs: [seatedUID]
        )
        #expect(pass3[parked.tag] == 1)
        #expect(pass3[seated.tag] == nil)
        #expect(pass3[staleOverlapper.tag] == nil)

        // Two more fresh observations for parked reach the threshold cleanly.
        let pass4 = NotShownOnBar.updatedNotShownStreaks(
            previous: pass3,
            visible: [parked, seated],
            screens: Self.screens,
            overflowControlBounds: [],
            freshCanonicalUIDs: nil
        )
        let pass5 = NotShownOnBar.updatedNotShownStreaks(
            previous: pass4,
            visible: [parked, seated],
            screens: Self.screens,
            overflowControlBounds: [],
            freshCanonicalUIDs: nil
        )
        #expect(pass5[parked.tag] == NotShownOnBar.notShownStreakThreshold)
    }

    @Test("A drawn group member may leave the bar with its folded ones; an unrelated drawn item may not")
    func groupLeavesWhole() {
        let groups = MenuBarItemGroupPolicy.GroupSet(groups: [["com.x:cpu", "com.x:network", "com.x:weather"]])
        let overflow = ["com.x:cpu", "com.x:network", "com.x:weather", "com.y:item"]
        let ejected = { (parked: Set<String>) in
            MenuBarItemManager.seatedItemsEjectedAlone(overflow, seated: ["com.x:network", "com.x:weather", "com.y:item"], parked: parked, groups: groups)
        }
        #expect(ejected(["com.x:cpu"]) == ["com.y:item"])
        #expect(ejected(["com.z:other"]) == ["com.x:network", "com.x:weather", "com.y:item"])
    }
}
