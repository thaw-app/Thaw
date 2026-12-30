//
//  MenuBarAppearanceItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawAXCore
import ThawCapture

@MainActor
struct MenuBarAppearanceItemsTests {
    @Test("A partial on-screen snapshot cannot limit a reveal's owner read", arguments: [false, true])
    func revealReadsOwnersMissingFromOnScreenSnapshot(snapshotAfterReveal: Bool) async throws {
        let visible = [item(1, x: 300), item(2, x: 400)]
        let concealed = [item(3, x: -1, onScreen: false), item(4, x: -1, onScreen: false)]
        let physical = visible + [item(3, x: 100), item(4, x: 200)]
        let onScreen = OnScreenItemSnapshot()
        if !snapshotAfterReveal { onScreen.update(visible) }
        let revealAt = ContinuousClock.now
        if snapshotAfterReveal { onScreen.update(visible) }
        var requestedOwners = Set<pid_t>()
        let result = try #require(await MenuBarAppearanceItems.read(
            prior: .init(knownItems: visible + concealed, onScreenSnapshot: onScreen, minimumReadTime: revealAt),
            readOwners: { owners in
                requestedOwners = owners
                return physical.filter { owners.contains($0.sourcePID ?? $0.ownerPID) }
            },
            discover: { Issue.record("A reveal must not wait for discovery"); return [] }
        ))

        #expect(requestedOwners == [1, 2, 3, 4])
        let bounds = MenuBarSplitPillGeometry.trailingPillBounds(
            from: result.items,
            context: .init(revealedSection: .hidden, section: { ($0.sourcePID ?? 0) > 2 ? .hidden : .visible })
        )
        #expect(bounds.map(\.minX).min() == 100, "The first read must cover the newly revealed items")
    }

    @Test("An empty on-screen snapshot still reads known concealed owners")
    func knownInventoryDoesNotFallBackToDiscovery() async throws {
        let known = item(3, x: -1, onScreen: false)
        var requestedOwners = Set<pid_t>()
        let result = try #require(await MenuBarAppearanceItems.read(
            prior: .init(knownItems: [known], onScreenSnapshot: nil, minimumReadTime: nil),
            readOwners: { owners in requestedOwners = owners; return [item(3, x: 100)] },
            discover: { Issue.record("Known owners do not require discovery"); return [] }
        ))
        #expect(requestedOwners == [3])
        #expect(result.items.count == 1)
    }

    @Test("A recent complete snapshot avoids another AX read")
    func completeSnapshotIsReused() async throws {
        let items = [item(1, x: 300), item(2, x: 400)]
        let revealAt = ContinuousClock.now
        let onScreen = OnScreenItemSnapshot()
        onScreen.update(items)
        let result = try #require(await MenuBarAppearanceItems.read(
            prior: .init(knownItems: items, onScreenSnapshot: onScreen, minimumReadTime: revealAt),
            readOwners: { _ in Issue.record("The complete snapshot is already fresh"); return nil },
            discover: { Issue.record("Unexpected discovery"); return [] }
        ))
        #expect(result.items == items)
        #expect(result.readAt == onScreen.timestamp)
    }

    @Test("A bar that has not moved is not asked about twice")
    func unchangedBarReusesTheLastOwnerRead() async throws {
        let known = [item(1, x: 300), item(2, x: 400)]
        let bar = [MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: 300, y: 0, width: 24, height: 30))]
        let memo = MenuBarAppearanceItems.Memo()
        var ownerReads = 0
        func read(bar: [MenuBarAgentWindow.Entry]?, known: [MenuBarItem]) async -> MenuBarAppearanceItems.Snapshot? {
            await MenuBarAppearanceItems.read(
                prior: .init(knownItems: known, onScreenSnapshot: nil, minimumReadTime: nil),
                drawnBar: { bar }, memo: memo,
                readOwners: { _ in ownerReads += 1; return known },
                discover: { Issue.record("Known owners do not require discovery"); return [] }
            )
        }

        let first = try #require(await read(bar: bar, known: known))
        let second = try #require(await read(bar: bar, known: known))
        #expect(ownerReads == 1)
        #expect(second.items == first.items)
        #expect(second.readAt >= first.readAt)

        // A moved item, a different set of owners, or a bar that cannot be read each ask again.
        let moved = [MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: 310, y: 0, width: 24, height: 30))]
        _ = await read(bar: moved, known: known)
        #expect(ownerReads == 2)
        _ = await read(bar: moved, known: known + [item(3, x: 500)])
        #expect(ownerReads == 3)
        _ = await read(bar: nil, known: known + [item(3, x: 500)])
        #expect(ownerReads == 4)
        // An unreadable bar leaves nothing to compare the next read against.
        _ = await read(bar: moved, known: known + [item(3, x: 500)])
        #expect(ownerReads == 5)
    }

    @Test("A failed owner read is not remembered as the bar's geometry")
    func failedOwnerReadIsNotRemembered() async {
        let known = [item(1, x: 300)]
        let bar = [MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: 300, y: 0, width: 24, height: 30))]
        let memo = MenuBarAppearanceItems.Memo()
        var ownerReads = 0
        for answer in [nil, known] as [[MenuBarItem]?] {
            _ = await MenuBarAppearanceItems.read(
                prior: .init(knownItems: known, onScreenSnapshot: nil, minimumReadTime: nil),
                drawnBar: { bar }, memo: memo,
                readOwners: { _ in ownerReads += 1; return answer },
                discover: { [] }
            )
        }
        #expect(ownerReads == 2)
    }

    /// A user's capsule border stopped drawing until Thaw restarted. A read taken while the screen
    /// slept can answer with every frame off the bar, and kept, it emptied the shape for good.
    @Test("A read whose drawn owners have no item on a bar is not kept, so the next refresh asks again")
    func offBarReadIsNotRemembered() async throws {
        let screens = [CGRect(x: 0, y: 0, width: 1512, height: 982)]
        let bar = [MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: 300, y: 0, width: 24, height: 30))]
        let asleep = [item(1, x: 0, y: 1080)]
        let awake = [item(1, x: 300)]
        let memo = MenuBarAppearanceItems.Memo()
        var answers = [asleep, awake, awake]
        var ownerReads = 0
        func read() async -> MenuBarAppearanceItems.Snapshot? {
            await MenuBarAppearanceItems.read(
                prior: .init(knownItems: awake, onScreenSnapshot: nil, minimumReadTime: nil),
                drawnBar: { bar }, memo: memo, displayBounds: screens,
                readOwners: { _ in ownerReads += 1; return answers.removeFirst() },
                discover: { [] }
            )
        }

        #expect(try #require(await read()).items == asleep)
        #expect(try #require(await read()).items == awake)
        #expect(try #require(await read()).items == awake)
        #expect(ownerReads == 2, "the off-bar read is asked again, the on-bar one is kept")
    }

    @Test("A read lines up with the drawn bar only when every drawn owner it asked has an item on a bar")
    func drawnBarMatch() {
        let screens = [CGRect(x: 0, y: 0, width: 1512, height: 982)]
        let bar = [
            MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: 300, y: 0, width: 24, height: 30)),
            MenuBarAgentWindow.Entry(ownerPID: 5, frame: CGRect(x: 400, y: 0, width: 24, height: 30)),
        ]
        let match = { (items: [MenuBarItem]) in
            MenuBarAppearanceItems.matchesDrawnBar(items, bar: bar, asked: [1, 2], displayBounds: screens)
        }
        #expect(match([item(1, x: 300), item(2, x: 0, y: 1080)]), "an owner the bar doesn't draw may be off it")
        #expect(!match([item(1, x: 0, y: 1080)]))
        #expect(!match([]))
        #expect(match([item(1, x: 300)]), "owner 5 was never asked, so its absence says nothing")
        #expect(!MenuBarAppearanceItems.matchesDrawnBar(
            [item(1, x: 300)], bar: [], asked: [1], displayBounds: screens
        ), "an empty bar, as a sleeping screen may report, vouches for nothing")
    }

    @Test("Waking the screens or returning to the session each ask for a fresh read")
    func wakeAndUnlockFire() async {
        let center = NotificationCenter()
        let known = [item(1, x: 300)]
        let bar = [MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: 300, y: 0, width: 24, height: 30))]
        let memo = MenuBarAppearanceItems.Memo()
        var ownerReads = 0
        func read() async {
            _ = await MenuBarAppearanceItems.read(
                prior: .init(knownItems: known, onScreenSnapshot: nil, minimumReadTime: nil),
                drawnBar: { bar }, memo: memo, displayBounds: [CGRect(x: 0, y: 0, width: 1512, height: 982)],
                readOwners: { _ in ownerReads += 1; return known },
                discover: { [] }
            )
        }
        var refreshes = 0
        let subscription = MenuBarAppearanceItems.rereadOnWake(center: center, memo: memo) { refreshes += 1 }
        await read()
        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        for _ in 0 ..< 500 where refreshes < 2 {
            try? await Task.sleep(for: .milliseconds(10))
        }
        subscription.cancel()
        await read()

        #expect(refreshes == 2)
        #expect(ownerReads == 2, "the wake dropped the kept read")
    }

    @Test("Forgetting the memo makes the next read ask the owners again")
    func forgottenMemoAsksAgain() async {
        let known = [item(1, x: 300)]
        let bar = [MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: 300, y: 0, width: 24, height: 30))]
        let memo = MenuBarAppearanceItems.Memo()
        var ownerReads = 0
        for forget in [false, true] {
            if forget { memo.forget() }
            _ = await MenuBarAppearanceItems.read(
                prior: .init(knownItems: known, onScreenSnapshot: nil, minimumReadTime: nil),
                drawnBar: { bar }, memo: memo, displayBounds: [CGRect(x: 0, y: 0, width: 1512, height: 982)],
                readOwners: { _ in ownerReads += 1; return known },
                discover: { [] }
            )
        }
        #expect(ownerReads == 2)
    }

    @Test("An incomplete requested-owner read preserves the previous geometry")
    func incompleteReadDoesNotPublishPartialGeometry() async {
        let known = item(3, x: -1, onScreen: false)
        let result = await MenuBarAppearanceItems.read(
            prior: .init(knownItems: [known], onScreenSnapshot: nil, minimumReadTime: nil),
            readOwners: { _ in nil },
            discover: { Issue.record("Do not turn a failed read into discovery"); return [] }
        )
        #expect(result == nil)
    }

    @Test("The appearance pill follows mirrored status items on each display", arguments: [
        CGRect(x: 0, y: 0, width: 1920, height: 1080),
        CGRect(x: -2048, y: 0, width: 2048, height: 1152),
        CGRect(x: 1920, y: 0, width: 1280, height: 900),
        CGRect(x: 0, y: 1080, width: 1600, height: 900),
        CGRect(x: 0, y: -1200, width: 1600, height: 1200),
    ])
    func mirroredAppearanceGeometry(destination: CGRect) {
        let primary = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let source = item(1, x: 1583, namespace: .menuBarAgent)
        let snapshot = MenuBarAppearanceItems.Snapshot(items: [source], readAt: .now)
        let result = MenuBarAppearanceItems.geometry(
            from: snapshot, on: destination, displayBounds: [primary, destination],
            context: .init(revealedSection: nil, section: { _ in .visible })
        )
        let expected = CGRect(x: destination.maxX - 337, y: destination.minY + 3, width: 24, height: 24)
        #expect(result.itemBounds == [expected])
        #expect(result.readAt == snapshot.readAt)

        let pill = MenuBarSplitPillGeometry.statusBounds(
            itemBounds: result.itemBounds,
            in: CGRect(x: 0, y: 0, width: destination.width, height: 30),
            screenFrame: destination, leadingOutset: 6, trailingMargin: 6,
            notch: .none
        ).trailing
        #expect(pill.maxX == destination.width - 6)
        #expect(pill.minX == destination.width - 343)
    }

    @Test("A hidden icon the bar still draws is inside the shape")
    func drawnHiddenIconIsWrapped() {
        let display = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        // One app, pid 7: two icons in Hidden, one in Visible, so macOS hides none of them.
        let main = item(7, x: 1272), alert = item(7, x: 1310), player = item(7, x: 1369)
        let gone = item(8, x: 900)
        let bar = [1272, 1310, 1362].map {
            MenuBarAgentWindow.Entry(ownerPID: 7, frame: CGRect(x: CGFloat($0), y: 0, width: 40, height: 30))
        }
        func minX(drawnBar: [MenuBarAgentWindow.Entry]?) -> CGFloat? {
            MenuBarAppearanceItems.geometry(
                from: .init(items: [main, alert, player, gone], readAt: .now, drawnBar: drawnBar),
                on: display, displayBounds: [display],
                context: .init(revealedSection: nil, section: { $0.bounds.minX < 1360 ? .hidden : .visible })
            ).itemBounds.map(\.minX).min()
        }
        #expect(minX(drawnBar: bar) == 1272, "The split app's hidden icons are drawn, so the shape reaches them")
        #expect(minX(drawnBar: nil) == 1369, "Without a bar read the section decides, as before")
    }

    @Test("A hidden icon is drawn only where its own app has an entry")
    func drawnNeedsTheOwnersEntry() {
        let bar = [MenuBarAgentWindow.Entry(ownerPID: 7, frame: CGRect(x: 1272, y: 0, width: 40, height: 30))]
        #expect(MenuBarAppearanceItems.isDrawn(item(7, x: 1274), in: bar))
        #expect(!MenuBarAppearanceItems.isDrawn(item(8, x: 1274), in: bar), "Another app's entry over a stale frame")
        #expect(!MenuBarAppearanceItems.isDrawn(item(7, x: 900), in: bar), "The app's entry is elsewhere")
    }

    @Test("Mirroring preserves section and parked-item exclusions", arguments: [false, true])
    func mirroredGeometryKeepsExclusions(revealed: Bool) {
        let primary = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let secondary = CGRect(x: -2048, y: 0, width: 2048, height: 1152)
        let items = [
            item(1, x: 1583, namespace: .menuBarAgent),
            item(2, x: 1500),
            item(3, x: -1),
            item(4, x: 1000, y: 1000),
            item(5, x: 1100, title: "System Status Item Clone"),
            item(6, x: 1200, onScreen: false),
            item(7, x: 1300, namespace: .thaw, title: "Thaw.ControlItem.Hidden"),
            item(8, x: 1400),
        ]
        let result = MenuBarAppearanceItems.geometry(
            from: .init(items: items, readAt: .now), on: secondary,
            displayBounds: [primary, secondary],
            context: .init(revealedSection: revealed ? .hidden : nil, section: {
                switch $0.sourcePID {
                case 2: .hidden
                case 8: .alwaysHidden
                default: .visible
                }
            })
        )
        #expect(result.itemBounds.map(\.minX).sorted() == (revealed ? [-420, -337] : [-337]))
    }

    @Test("The mirrored chevron and pill margin use the destination display", arguments: [false, true], [
        CGRect(x: -2048, y: 0, width: 2048, height: 1152),
        CGRect(x: 1920, y: 0, width: 1280, height: 900),
        CGRect(x: 0, y: 1080, width: 1600, height: 900),
        CGRect(x: 0, y: -1200, width: 1600, height: 1200),
    ])
    func mirroredChevronAndMargin(revealed: Bool, secondary: CGRect) {
        let primary = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let chevron = item(1, x: 1720, namespace: .thaw, title: "Thaw.ControlItem.Visible")
        let result = MenuBarAppearanceItems.geometry(
            from: .init(items: [chevron], readAt: .now), on: secondary,
            displayBounds: [primary, secondary],
            context: .init(revealedSection: revealed ? .hidden : nil, section: { _ in .visible })
        )
        let expectedChevron = CGRect(x: secondary.maxX - 200, y: secondary.minY + 3, width: 24, height: 24)
        #expect(result.chevronFrame == (revealed ? .zero : expectedChevron))
        #expect(result.itemBounds == [expectedChevron])
        let pill = MenuBarSplitPillGeometry.statusBounds(
            itemBounds: result.itemBounds, in: CGRect(x: 0, y: 0, width: secondary.width, height: 30),
            screenFrame: secondary, leadingOutset: 6, trailingMargin: 6, notch: .none
        ).trailing
        #expect(pill.maxX == secondary.width - 6)
    }

    @Test("A mirrored pill follows Sound's post-startup leftward movement", arguments: [
        CGRect(x: 0, y: 0, width: 1920, height: 1080),
        CGRect(x: -2048, y: 0, width: 2048, height: 1152),
        CGRect(x: 0, y: 1080, width: 1600, height: 900),
    ])
    func mirroredPillFollowsSound(destination: CGRect) {
        let primary = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let snapshot = MenuBarAppearanceItems.geometry(
            from: .init(items: [
                item(1, x: 1614, namespace: .menuBarAgent, title: "com.apple.menuextra.sound"),
                item(2, x: 1835, namespace: .menuBarAgent, title: "com.apple.menuextra.clock"),
            ], readAt: .now),
            on: destination, displayBounds: [primary, destination],
            context: .init(revealedSection: nil, section: { _ in .visible })
        )
        #expect(snapshot.sourceScreenFrame == primary)
        let stable = MenuBarSplitPillGeometry.statusBounds(
            itemBounds: snapshot.itemBounds,
            in: CGRect(x: 0, y: 5, width: destination.width, height: 30),
            screenFrame: destination, leadingOutset: 7, trailingMargin: 7,
            notch: .none
        ).trailing
        let updated = MenuBarSplitPillGeometry.followingVisibleEdge(
            .init(x: 1583, screenFrame: primary),
            state: .init(
                itemBounds: snapshot.itemBounds, stableTrailingBounds: stable, screenFrame: destination,
                revealedSection: nil, sourceScreenFrame: snapshot.sourceScreenFrame
            )
        )
        #expect(updated.itemBounds.map(\.minX).min() == destination.maxX - 337)
        #expect(updated.stableTrailingBounds.minX == stable.minX - 31)
        #expect(updated.stableTrailingBounds.maxX == stable.maxX)
    }

    @Test("Mixed source displays cannot authorize another display's edge correction")
    func mixedSourcesHaveNoSharedEdge() {
        let primary = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let secondary = CGRect(x: -2048, y: 0, width: 2048, height: 1152)
        let snapshot = MenuBarAppearanceItems.geometry(
            from: .init(items: [item(1, x: 1614), item(2, x: -200)], readAt: .now),
            on: secondary, displayBounds: [primary, secondary],
            context: .init(revealedSection: nil, section: { _ in .visible })
        )
        #expect(snapshot.sourceScreenFrame == nil)
    }

    @Test("A collapsed divider does not hold the pill open, but an icon still drawn on that side does")
    func concealUsesItemsStillDrawnOnItsDisplay() throws {
        let display = CGRect(x: -1000, y: 100, width: 1000, height: 800)
        let divider = MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: -700, y: 103, width: 1, height: 24))
        let retained = MenuBarAgentWindow.Entry(ownerPID: 2, frame: CGRect(x: -250, y: 103, width: 24, height: 24))
        let clock = MenuBarAgentWindow.Entry(ownerPID: 3, frame: CGRect(x: -75, y: 103, width: 24, height: 24))
        let result = try #require(MenuBarAppearanceItems.visibleGeometry(
            from: [divider, retained, clock], on: display, ownPID: 1
        ))
        #expect(result.itemBounds.map(\.minX).min() == retained.frame.minX)
    }

    @Test("An empty departing child does not delay the shorter pill")
    func departingChildDoesNotHoldPillOpen() throws {
        let display = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let placeholder = MenuBarAgentWindow.Entry(ownerPID: 4, frame: .zero, isDepartingPlaceholder: true)
        let clock = MenuBarAgentWindow.Entry(ownerPID: 4, frame: CGRect(x: 900, y: 3, width: 24, height: 24))
        let result = try #require(MenuBarAppearanceItems.visibleGeometry(
            from: [placeholder, clock], on: display, ownPID: 1
        ))
        #expect(result.itemBounds == [clock.frame])
    }

    @Test("Unreadable items and other displays cannot shrink this pill")
    func incompleteDrawnBarKeepsPillInPlace() {
        let display = CGRect(x: 0, y: 800, width: 1000, height: 800)
        let other = MenuBarAgentWindow.Entry(ownerPID: 2, frame: CGRect(x: 900, y: 3, width: 24, height: 24))
        #expect(MenuBarAppearanceItems.visibleGeometry(
            from: [other], on: display, ownPID: 1
        ) == nil)
        let clock = MenuBarAgentWindow.Entry(ownerPID: 4, frame: CGRect(x: 900, y: 803, width: 24, height: 24))
        for unreadable in [
            MenuBarAgentWindow.Entry(ownerPID: 2, frame: .zero),
            MenuBarAgentWindow.Entry(ownerPID: 4, frame: .zero),
            MenuBarAgentWindow.Entry(ownerPID: 4, frame: .zero, isOverflowIndicator: true),
        ] {
            #expect(MenuBarAppearanceItems.visibleGeometry(
                from: [unreadable, clock], on: display, ownPID: 1
            ) == nil)
        }
    }

    @Test("The placed right edge includes unowned system items and ignores anything beyond the notch")
    func physicalTrailingSlotFollowsSystemItems() {
        let screen = CGRect(x: -1000, y: 800, width: 1000, height: 800)
        let notch = CGRect(x: -550, y: 800, width: 100, height: 30)
        let clock = MenuBarAgentWindow.Entry(ownerPID: 2, frame: CGRect(x: -40, y: 803, width: 24, height: 24))
        let sharing = MenuBarAgentWindow.Entry(ownerPID: 3, frame: CGRect(x: -390, y: 803, width: 24, height: 24))
        let arrow = MenuBarAgentWindow.Entry(
            ownerPID: 4, frame: CGRect(x: -420, y: 803, width: 18, height: 24), isOverflowIndicator: true
        )
        let overflow = MenuBarAgentWindow.Entry(ownerPID: 5, frame: CGRect(x: -600, y: 803, width: 24, height: 24))
        let divider = MenuBarAgentWindow.Entry(ownerPID: 1, frame: CGRect(x: -440, y: 803, width: 1, height: 24))
        let otherDisplay = MenuBarAgentWindow.Entry(ownerPID: 3, frame: CGRect(x: -430, y: 3, width: 24, height: 24))
        let base = [clock, overflow, divider, otherDisplay]
        func edge(_ entries: [MenuBarAgentWindow.Entry]) -> CGRect? {
            MenuBarPlacedStatusEdge.leadingSlot(in: entries, on: screen, ownPID: 1, notch: notch)
        }
        #expect(edge(base + [arrow, sharing]) == arrow.frame)
        #expect(edge(base + [sharing]) == sharing.frame)
        #expect(edge(base + [.init(ownerPID: 3, frame: .zero, isDepartingPlaceholder: true)]) == clock.frame)
        #expect(edge(base + [.init(ownerPID: 3, frame: .zero)]) == nil)
        #expect(edge(base + [.init(ownerPID: 4, frame: .zero, isOverflowIndicator: true)]) == nil)
        let sharingAtNotch = MenuBarAgentWindow.Entry(ownerPID: 3, frame: CGRect(x: -452, y: 803, width: 24, height: 24))
        #expect(edge(base + [sharingAtNotch]) == sharingAtNotch.frame)
        let parkedUnderNotch = MenuBarAgentWindow.Entry(ownerPID: 3, frame: CGRect(x: -480, y: 803, width: 24, height: 24))
        #expect(edge(base + [parkedUnderNotch]) == clock.frame)
    }

    @Test("A missing bar read does not start a screen capture")
    func missingBarSkipsCapture() async {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let result = await MenuBarAppearanceItems.readVisibleGeometry(from: nil, on: screen) {
            Issue.record("A failed bar read should not take a capture ticket")
            return [screen]
        }
        #expect(result == nil)
    }

    @Test("A bar with an indicator needs capture only when placement is incomplete", arguments: [
        "menu-bar-overflow-indicator", "av-module-pill-recording",
    ])
    func indicatorCaptureFallback(identifier: String) async throws {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let slot = CGRect(x: 800, y: 1, width: 24, height: 28)
        let indicator = MenuBarAgentWindow.Entry(ownerPID: 2, frame: slot, agentIdentifier: identifier)
        let placed = try #require(await MenuBarAppearanceItems.readVisibleGeometry(from: [indicator], on: screen) {
            Issue.record("Capturing a placed indicator can move it")
            return nil
        })
        #expect(placed.itemBounds == [slot])

        let unplaced = MenuBarAgentWindow.Entry(ownerPID: 3, frame: .zero)
        let ink = CGRect(x: 805, y: 5, width: 180, height: 20)
        let drawn = try #require(await MenuBarAppearanceItems.readVisibleGeometry(from: [indicator, unplaced], on: screen) { [ink] })
        #expect(drawn.itemBounds == [ink])
        #expect(drawn.hasInkBounds)
        #expect(await MenuBarAppearanceItems.readVisibleGeometry(from: [indicator, unplaced], on: screen) { nil } == nil)

        let item = MenuBarAgentWindow.Entry(ownerPID: 3, frame: slot.offsetBy(dx: 32, dy: 0))
        let recovered = try #require(await MenuBarAppearanceItems.readVisibleGeometry(
            from: [indicator, unplaced], on: screen, barAfterCapture: { [indicator, item] }
        ) { nil })
        #expect(recovered.itemBounds == [slot, item.frame])
        #expect(!recovered.hasInkBounds)
        #expect(await MenuBarAppearanceItems.readVisibleGeometry(
            from: [indicator, unplaced], on: screen, barAfterCapture: { [indicator, unplaced] }
        ) { nil } == nil)
    }

    @Test("A failed capture is followed by a fresh read of the bar, not the one from before it")
    func failedCaptureReadsTheBarAgain() async throws {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let before = MenuBarAgentWindow.Entry(ownerPID: 2, frame: CGRect(x: 800, y: 1, width: 24, height: 28))
        let after = MenuBarAgentWindow.Entry(ownerPID: 2, frame: CGRect(x: 760, y: 1, width: 24, height: 28))
        let moved = try #require(await MenuBarAppearanceItems.readVisibleGeometry(from: [before], on: screen, barAfterCapture: { [after] }) { nil })
        #expect(moved.itemBounds == [after.frame])
        #expect(await MenuBarAppearanceItems.readVisibleGeometry(from: [before], on: screen, barAfterCapture: { nil }) { nil } == nil)
        let uncaptured = try #require(await MenuBarAppearanceItems.readVisibleGeometry(from: [before], on: screen) { nil })
        #expect(uncaptured.itemBounds == [before.frame])
    }

    @Test("Activity controls and expanded icons share slots without leaving an empty pill or a gap")
    func nativeOverflowUsesVisibleSlots() throws {
        let screen = CGRect(x: 0, y: 0, width: 2992, height: 1934)
        let notch = CGRect(x: 1336, y: 0, width: 320, height: 56)
        func slot(_ x: CGFloat, _ width: CGFloat, _ identifier: String? = nil) -> MenuBarAgentWindow.Entry {
            .init(ownerPID: 2, frame: CGRect(x: x, y: 1, width: width, height: 53), agentIdentifier: identifier)
        }
        let icons = [slot(1272, 44), slot(1715, 34), slot(1781, 38)]
        let activity = slot(1703, 46, "live-activity-pill-com.apple.accessibility.AXVisualSupportAgent")
        let recording = slot(1765, 46, "av-module-pill-recording")
        let folded = slot(1826, 18, "menu-bar-overflow-indicator")
        let expanded = slot(1826, 18, "menu-bar-overflow-indicator-expanded")
        let clock = slot(2949, 18)
        for (controls, visible) in [
            ([activity, recording, folded], [activity, recording, folded, clock]),
            ([recording, folded], [recording, folded, clock]),
            ([folded], [folded, clock]),
            ([activity, recording, expanded], icons + [expanded, clock]),
        ] {
            let bar = icons + controls + [clock]
            let snapshot = try #require(MenuBarAppearanceItems.visibleGeometry(from: bar, on: screen, ownPID: 1))
            #expect(snapshot.itemBounds == visible.map(\.frame))
            let leading = MenuBarPlacedStatusEdge.leadingSlot(in: bar, on: screen, ownPID: 1, notch: notch)
            #expect(leading == visible.first(where: { $0.frame.minX > notch.maxX })?.frame)
        }

        // Once everything fits, activity controls and app icons can be visible together.
        let settled = [activity, slot(1757, 44), slot(1801, 34), clock]
        let snapshot = try #require(MenuBarAppearanceItems.visibleGeometry(from: settled, on: screen, ownPID: 1))
        #expect(snapshot.itemBounds == settled.map(\.frame))
    }

    @Test("A captured bar excludes the app menus and keeps the two sides of the notch separate",
          arguments: [false, true], [false, true])
    func renderedBarExcludesApplicationMenus(revealed: Bool, notched: Bool) throws {
        let display = CGRect(x: -100, y: 800, width: 100, height: 60)
        let window = CGRect(x: -100, y: 800, width: 100, height: 10)
        let context = try #require(CGContext(
            data: nil, width: 200, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 6, y: 5, width: 54, height: 10))
        context.fill(CGRect(x: 164, y: 5, width: 24, height: 10))
        if revealed { context.fill(CGRect(x: 80, y: 5, width: 18, height: 10)) }
        context.setFillColor(gray: 1, alpha: 0.4)
        context.fill(CGRect(x: 66, y: 5, width: 6, height: 10))
        context.fill(CGRect(x: 145, y: 5, width: 8, height: 10))
        let notch = notched ? CGRect(x: -50, y: 850, width: 20, height: 10) : nil
        if notched { context.fill(CGRect(x: 100, y: 0, width: 40, height: 20)) }
        let capture = ScreenCapture.MenuBarHostingCapture(
            image: try #require(context.makeImage()), windowFrame: window, scale: 2
        )
        let bounds = try #require(capture.visibleItemBounds(on: display, menuEnd: -70, notch: notch))
        let drawn = MenuBarGeometryRefresh.Snapshot(itemBounds: bounds, chevronFrame: .zero, sourceScreenFrame: display, hasInkBounds: true)
        let right = CGRect(x: -18, y: 800, width: 12, height: 10)
        let left = CGRect(x: -60, y: 800, width: 9, height: 10)
        #expect(drawn.itemBounds == (revealed ? (notched ? [left, right] : [left.union(right)]) : [right]))
        let leftSlot = CGRect(x: -64, y: 800, width: 14, height: 10)
        let rightSlot = CGRect(x: -22, y: 800, width: 20, height: 10)
        let expanded = MenuBarGeometryRefresh.Snapshot(itemBounds: [leftSlot, rightSlot], chevronFrame: .zero)
        let collapsed = MenuBarGeometryRefresh.Snapshot(itemBounds: [rightSlot], chevronFrame: .zero)
        #expect(drawn.agreesWithOwner(expanded, notch: notch) == revealed)
        #expect(drawn.agreesWithOwner(collapsed, notch: notch) == !revealed)
        if notched {
            let paddedRight = CGRect(x: -30, y: 800, width: 28, height: 10)
            #expect(drawn.paddedToSlots(expanded.itemBounds, notch: notch).itemBounds
                == (revealed ? [leftSlot, paddedRight] : [paddedRight]))
        }
    }

    @Test("A former status slot cannot stretch the tint over the gap before a new glyph")
    func staleWideSlotDoesNotDefineTint() {
        let screen = CGRect(x: 0, y: 0, width: 250, height: 100)
        let ink = CGRect(x: 173, y: 0, width: 62, height: 30)
        let oldSlot = CGRect(x: 140, y: 0, width: 42, height: 30)
        let clock = CGRect(x: 218, y: 0, width: 27, height: 30)
        let drawn = MenuBarGeometryRefresh.Snapshot(
            itemBounds: [ink], chevronFrame: .zero, sourceScreenFrame: screen, hasInkBounds: true
        )
        let old = MenuBarGeometryRefresh.Snapshot(itemBounds: [oldSlot, clock], chevronFrame: .zero)
        #expect(!drawn.agreesWithOwner(old, notch: nil))
        #expect(drawn.paddedToSlots(old.itemBounds, notch: nil).itemBounds == [
            CGRect(x: 161, y: 0, width: 84, height: 30),
        ])
    }

    @Test("An empty or opaque hosting capture cannot move the pill", arguments: [false, true])
    func unreadableCaptureKeepsPillInPlace(opaque: Bool) throws {
        let display = CGRect(x: 0, y: 0, width: 100, height: 60)
        let window = CGRect(x: 0, y: 0, width: 100, height: 10)
        let context = try #require(CGContext(
            data: nil, width: 100, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if opaque {
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(window)
        }
        let capture = ScreenCapture.MenuBarHostingCapture(
            image: try #require(context.makeImage()), windowFrame: window, scale: 1
        )
        #expect(capture.visibleItemBounds(on: display, menuEnd: 25, notch: nil) == nil)
    }

    private func item(
        _ sourcePID: pid_t,
        x: CGFloat,
        y: CGFloat = 3,
        onScreen: Bool = true,
        namespace: MenuBarItemTag.Namespace? = nil,
        title: String = "Status"
    ) -> MenuBarItem {
        ItemsFixture.item(
            title, tag: .init(namespace: namespace ?? .string("com.example.owner\(sourcePID)"), title: title, instanceIndex: 0),
            x: x, y: y, windowID: UInt32(sourcePID), ownerPID: 99, sourcePID: sourcePID, isOnScreen: onScreen
        )
    }
}
