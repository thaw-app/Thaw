//
//  MenuBarCaptureReadingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import os
import Testing
@testable import Thaw
import ThawAXCore
@testable import ThawAXProvider

@Suite("Capture geometry reads pick their owners and fall back to a full walk")
struct MenuBarCaptureReadingTests {
    /// A PID no process uses, so window and AX reads find nothing.
    private static let absentPID: pid_t = 999_998

    private static func item(_ title: String, owner: pid_t, source: pid_t? = nil) -> MenuBarItem {
        ItemsFixture.item(title, bundle: "com.example.capture", x: 500, width: 22, windowID: 12, ownerPID: owner, sourcePID: source)
    }

    // MARK: Drawn seats

    private static func entry(_ pid: pid_t, x: CGFloat, width: CGFloat) -> MenuBarAgentWindow.Entry {
        MenuBarAgentWindow.Entry(ownerPID: pid, frame: CGRect(x: x, y: 0, width: width, height: 33))
    }

    @Test("Only a candidate drawn away from its reported frame gets a seat")
    func onlyDisplacedCandidatesAreSeated() {
        let seats = LiveMenuBarCaptureReader.drawnSeats(
            for: [
                ("displaced", CGRect(x: 926, y: 4.5, width: 20, height: 24), 10, nil),
                ("in place", CGRect(x: 1000, y: 4.5, width: 24, height: 24), 20, nil),
                ("not drawn", CGRect(x: 1100, y: 4.5, width: 24, height: 24), 30, nil),
            ],
            in: [Self.entry(10, x: 908, width: 18), Self.entry(20, x: 993, width: 38)],
            itemCounts: [10: 1, 20: 1, 30: 1]
        )

        #expect(seats == DrawnSeats(moved: ["displaced": CGRect(x: 907, y: 4.5, width: 20, height: 24)]))
    }

    @Test("An app's one drawn item is not taken for a sibling the app also lists", arguments: [2, nil] as [Int?])
    func oneDrawnEntryIsNotASibling(listed: Int?) {
        // The app has one item on the bar and lists another that isn't drawn, or didn't say what it lists.
        let hiddenSibling: LiveMenuBarCaptureReader.DrawnSeatCandidate = ("hidden", CGRect(x: 926, y: 4.5, width: 20, height: 24), 10, nil)
        let bar = [Self.entry(10, x: 800, width: 24)]
        let counts = listed.map { [pid_t(10): $0] } ?? [:]

        #expect(LiveMenuBarCaptureReader.drawnSeats(for: [hiddenSibling], in: bar, itemCounts: counts) == DrawnSeats(), "Left at its reported frame")

        let neighbour = bar + [Self.entry(77, x: 926, width: 24)]
        #expect(LiveMenuBarCaptureReader.drawnSeats(for: [hiddenSibling], in: neighbour, itemCounts: counts) == DrawnSeats(occupied: ["hidden"]))
    }

    @Test("A moved crop that would take in a neighbour is refused, not moved")
    func movedCropTakingInANeighbourIsRefused() {
        // Reported 38 wide, drawn 908 to 926, another app's item from 926: the moved crop holds ten points of it.
        let seats = LiveMenuBarCaptureReader.drawnSeats(
            for: [("wide", CGRect(x: 950, y: 4.5, width: 38, height: 24), 10, nil)],
            in: [Self.entry(10, x: 908, width: 18), Self.entry(77, x: 926, width: 24)],
            itemCounts: [10: 1]
        )

        #expect(seats == DrawnSeats(occupied: ["wide"]))
    }

    @Test("Item counts come from the roots each app lists, and only displaced apps are asked")
    func itemCountsAndDisplacedApps() {
        let catalog = [
            AXGeometryCatalog.Entry(ownerPID: 10, itemIndex: 0, identityTitle: nil, frame: .zero),
            AXGeometryCatalog.Entry(ownerPID: 10, itemIndex: 0, identityTitle: "A", frame: CGRect(x: 1, y: 0, width: 24, height: 24)),
            AXGeometryCatalog.Entry(ownerPID: 10, itemIndex: 1, identityTitle: "B", frame: .zero),
            AXGeometryCatalog.Entry(ownerPID: 20, itemIndex: 0, identityTitle: "C", frame: .zero),
        ]
        #expect(LiveMenuBarCaptureReader.itemCounts(in: catalog) == [10: 2, 20: 1])

        let displaced = LiveMenuBarCaptureReader.displacedApps(
            among: [
                ("displaced", CGRect(x: 926, y: 4.5, width: 20, height: 24), 10, nil),
                ("in place", CGRect(x: 1000, y: 4.5, width: 24, height: 24), 20, nil),
            ],
            in: [Self.entry(10, x: 908, width: 18), Self.entry(20, x: 993, width: 38)]
        )
        #expect(displaced == [10])
    }

    /// Thaw's icon as a user's item dump recorded it: 35 wide at x=1350. Their screenshot showed its picture
    /// in place of two other items', probably those of iStat Menus and LaunchOS.
    @Test("An app with several items drawn, or none, is refused a seat another app's item is drawn in")
    func neighboursSeatIsOccupied() {
        let thawIcon = Self.entry(77, x: 1350, width: 35)
        let onThawIcon = CGRect(x: 1354, y: 7.5, width: 26, height: 24)

        let twoItems = LiveMenuBarCaptureReader.drawnSeats(
            for: [("stats", onThawIcon, 10, nil)],
            in: [thawIcon, Self.entry(10, x: 1290, width: 26), Self.entry(10, x: 1320, width: 26)],
            itemCounts: [10: 2]
        )
        #expect(twoItems == DrawnSeats(occupied: ["stats"]))

        let notDrawn = LiveMenuBarCaptureReader.drawnSeats(for: [("stats", onThawIcon, 10, nil)], in: [thawIcon], itemCounts: [10: 1])
        #expect(notDrawn == DrawnSeats(occupied: ["stats"]))

        let oneItem = LiveMenuBarCaptureReader.drawnSeats(
            for: [("stats", onThawIcon, 10, nil)], in: [thawIcon, Self.entry(10, x: 1320, width: 26)], itemCounts: [10: 1]
        )
        #expect(oneItem == DrawnSeats(moved: ["stats": CGRect(x: 1320, y: 7.5, width: 26, height: 24)]), "With one item drawn it is moved there instead")
    }

    @Test("Several items of one app drawn at their own seats are left alone, as is an item MenuBarAgent hosts")
    func ownSeatsAreNotOccupied() {
        let bar = [Self.entry(10, x: 1290, width: 26), Self.entry(10, x: 1320, width: 26), Self.entry(77, x: 1350, width: 35)]
        let seats = LiveMenuBarCaptureReader.drawnSeats(
            for: [
                ("left", CGRect(x: 1290, y: 7.5, width: 26, height: 24), 10, nil),
                ("right", CGRect(x: 1320, y: 7.5, width: 26, height: 24), 10, nil),
                // The agent draws this one itself, so the entry on its seat is the agent's, its owner.
                ("hosted", CGRect(x: 1350, y: 7.5, width: 35, height: 24), 77, 88),
            ],
            in: bar,
            itemCounts: [10: 2, 88: 1]
        )

        #expect(seats == DrawnSeats())
    }

    @Test("The drawn bar is asked for by the display being captured, and an app only when its item is displaced")
    func drawnBarIsReadForTheCapturedDisplay() async {
        let askedDisplays = OSAllocatedUnfairLock<[CGRect]>(initialState: [])
        let askedApps = OSAllocatedUnfairLock<[[pid_t]]>(initialState: [])
        let pid = ProcessInfo.processInfo.processIdentifier
        let own = Self.item("Own", owner: pid)
        var reader = LiveMenuBarCaptureReader()
        reader.itemCatalog = { apps in
            askedApps.withLock { $0.append(apps) }
            return [AXGeometryCatalog.Entry(ownerPID: pid, itemIndex: 0, identityTitle: nil, frame: .zero)]
        }

        reader.drawnBarOnDisplay = { display in
            askedDisplays.withLock { $0.append(display) }
            return nil
        }
        #expect(await reader.drawnSeats(for: [(own, own.bounds)], displayID: CGMainDisplayID()) == DrawnSeats(), "A bar that can't be read seats nothing")
        #expect(askedDisplays.withLock { $0 } == [CGDisplayBounds(CGMainDisplayID())])

        reader.drawnBarOnDisplay = { _ in [Self.entry(pid, x: own.bounds.minX - 3, width: 28)] }
        #expect(await reader.drawnSeats(for: [(own, own.bounds)], displayID: CGMainDisplayID()) == DrawnSeats())
        #expect(askedApps.withLock { $0 }.isEmpty, "An item drawn where it reports costs no read of its app")

        reader.drawnBarOnDisplay = { _ in [Self.entry(pid, x: own.bounds.minX - 19, width: 22)] }
        let seats = await reader.drawnSeats(for: [(own, own.bounds)], displayID: CGMainDisplayID())
        #expect(seats == DrawnSeats(moved: [own.uniqueIdentifier: own.bounds.offsetBy(dx: -19, dy: 0)]))
        #expect(askedApps.withLock { $0 } == [[pid]])
    }

    @Test("No targets means no owners to refresh")
    func noTargetsNoOwners() {
        let owners = MenuBarItemImageCache.captureGeometryOwners(
            for: [],
            knownItems: [Self.item("Known", owner: 5)],
            recentItems: []
        )
        #expect(owners.isEmpty)
    }

    @Test("Owners cover the targets, the known items and the recent items, preferring the source PID")
    func ownersCoverEveryKnownItem() {
        let owners = MenuBarItemImageCache.captureGeometryOwners(
            for: [Self.item("Target", owner: 1, source: 11)],
            knownItems: [Self.item("Known", owner: 2)],
            recentItems: [Self.item("Recent", owner: 3, source: 33), Self.item("Again", owner: 2)]
        )
        #expect(owners == [11, 2, 33])
    }

    @Test("Without owners the geometry read walks every app")
    func emptyOwnersDiscover() async {
        var ownerReads = 0
        let items = await MenuBarItemImageCache.freshCaptureGeometry(
            owners: [],
            readOwners: { _ in
                ownerReads += 1
                return []
            },
            discover: { [Self.item("Walked", owner: 4)] }
        )
        #expect(ownerReads == 0)
        #expect(items.map(\.title) == ["Walked"])
    }

    @Test("A complete owner read is used as is")
    func ownerReadUsed() async {
        var askedFor: Set<pid_t> = []
        var discovered = false
        let items = await MenuBarItemImageCache.freshCaptureGeometry(
            owners: [7, 8],
            readOwners: { owners in
                askedFor = owners
                return [Self.item("Fresh", owner: 7)]
            },
            discover: {
                discovered = true
                return []
            }
        )
        #expect(askedFor == [7, 8])
        #expect(!discovered)
        #expect(items.map(\.title) == ["Fresh"])
    }

    @Test("An incomplete owner read falls back to the full walk")
    func incompleteOwnerReadFallsBack() async {
        let items = await MenuBarItemImageCache.freshCaptureGeometry(
            owners: [7],
            readOwners: { _ in nil },
            discover: { [Self.item("Walked", owner: 9)] }
        )
        #expect(items.map(\.title) == ["Walked"])
    }

    @Test("A process with no windows has no bar window and no bar capture")
    func absentOwnerHasNoBarWindow() async {
        let display = CGDisplayBounds(CGMainDisplayID())
        #expect(MenuBarItemImageCache.barWindow(for: Self.absentPID, displayBounds: display) == nil)
        #expect(MenuBarItemImageCache.barWindow(for: Self.absentPID, displayBounds: .zero) == nil)
        let capture = await MenuBarItemImageCache.barWindowCapture(for: Self.absentPID, displayBounds: display)
        #expect(capture == nil)
    }

    @Test("The live reader has no live bounds for items whose owner is not running")
    func liveBoundsWithoutHosts() async {
        let reader = LiveMenuBarCaptureReader()
        let empty = await reader.liveBounds(for: [])
        #expect(empty.bounds.isEmpty)
        #expect(empty.ambiguous.isEmpty)

        let orphan = Self.item("Orphan", owner: Self.absentPID, source: Self.absentPID)
        let read = await reader.liveBounds(for: [(orphan, orphan.bounds)])
        #expect(read.bounds.isEmpty)
        #expect(read.ambiguous.isEmpty)
    }

    @Test("The live reader's band is the display's frame, and an unknown display has none")
    func captureBand() async {
        let reader = LiveMenuBarCaptureReader()
        let unknown = await reader.captureBand(displayID: 0xDEAD_BEEF)
        #expect(unknown.frame == .zero)
        #expect(unknown.menuMaxX == nil)

        let mainID = CGMainDisplayID()
        let expected = await MainActor.run { NSScreen.screen(for: mainID)?.frame }
        let band = await reader.captureBand(displayID: mainID)
        #expect(band.frame == expected ?? .zero)
        #expect(!reader.displayBounds().isEmpty)
    }

    @Test("The menu bar host's bar window, when it runs, is the widest strip on the display")
    func hostBarWindow() {
        let host = NSRunningApplication.runningApplications(withBundleIdentifier: SharedConstants.menuBarHostingBundleID).first
        guard let pid = host?.processIdentifier else { return }
        let display = CGDisplayBounds(CGMainDisplayID())

        guard let window = MenuBarItemImageCache.barWindow(for: pid, displayBounds: display) else { return }

        #expect(window.windowID != 0)
        #expect(window.frame.width > 0)
        #expect(window.frame.width <= display.width + 1)
    }

    /// f.lux and Floe refuse AX for their extras bar, so the catalog never placed them and they never got a picture.
    @Test("An item whose app answers no AX takes its frame from MenuBarAgent's drawn bar")
    func drawnBarVouchesForAnAppWithoutAX() async {
        let own = ProcessInfo.processInfo.processIdentifier
        let item = Self.item("Item-0", owner: own)
        let bounds = CGRect(x: 1600, y: 3, width: 38, height: 24)
        var reader = LiveMenuBarCaptureReader()
        reader.drawnBar = { [MenuBarAgentWindow.Entry(ownerPID: own, frame: CGRect(x: 1600, y: 0, width: 38, height: 30))] }

        let read = await reader.liveBounds(for: [(item, bounds)])

        #expect(read.bounds[item.uniqueIdentifier] == bounds)

        // The same read without a drawn bar places nothing, so the frame above came from it.
        reader.drawnBar = { nil }
        #expect(await reader.liveBounds(for: [(item, bounds)]).bounds.isEmpty)
    }

    @Test("An item of a running app that no live frame places gets no bounds")
    func runningOwnerWithoutLiveFrame() async {
        let own = ProcessInfo.processInfo.processIdentifier
        let item = Self.item("Nowhere", owner: own)
        let read = await LiveMenuBarCaptureReader().liveBounds(for: [(item, CGRect(x: -90000, y: -90000, width: 22, height: 24))])
        #expect(read.bounds.isEmpty)
        #expect(read.ambiguous.isEmpty)
    }

    @Test("An item with a same-width sibling from its app is not placed from the drawn bar")
    func sameWidthSiblings() {
        let bounds = CGRect(x: 1600, y: 3, width: 38, height: 24)
        #expect(LiveMenuBarCaptureReader.drawnBarDistinguishes(bounds, from: []))
        #expect(LiveMenuBarCaptureReader.drawnBarDistinguishes(bounds, from: [CGRect(x: 1500, y: 3, width: 60, height: 24)]))
        #expect(!LiveMenuBarCaptureReader.drawnBarDistinguishes(bounds, from: [CGRect(x: 1500, y: 3, width: 38.5, height: 24)]))
    }
}
