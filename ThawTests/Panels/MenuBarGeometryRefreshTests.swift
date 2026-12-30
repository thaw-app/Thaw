//
//  MenuBarGeometryRefreshTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import Testing
@testable import Thaw

@MainActor
@Suite("Menu bar geometry refresh")
struct MenuBarGeometryRefreshTests {
    enum Layout: CaseIterable {
        case flat, overflow, persistentOverflow
    }

    @Test("The first redraw and settled pill have the same extent on reveal and hide", arguments: [false, true], Layout.allCases)
    func pillFollowsVisibleTransition(revealing: Bool, layout: Layout) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let display = CGRect(x: 0, y: 0, width: 250, height: 100)
        let notch = layout == .flat ? nil : CGRect(x: 90, y: 70, width: 40, height: 30)
        harness.notchFrame = notch
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let revealed = CGRect(x: layout == .flat ? 46 : 160, y: 0, width: 24, height: 30)
        let retained = CGRect(x: 192, y: 0, width: 24, height: 30)
        let clock = CGRect(x: 220, y: 0, width: 28, height: 30)
        func drawn(expanded: Bool) -> MenuBarGeometryRefresh.Snapshot {
            let x = (expanded ? revealed.minX : retained.minX) + 4
            let trailingInk = CGRect(x: x, y: 0, width: 240 - x, height: 30)
            let overflowInk = CGRect(x: overflow.minX + 4, y: 0, width: overflow.width - 8, height: 30)
            let showsOverflow = layout == .persistentOverflow || (layout == .overflow && expanded)
            return .init(
                itemBounds: showsOverflow ? [overflowInk, trailingInk] : [trailingInk],
                chevronFrame: .zero, sourceScreenFrame: display, hasInkBounds: true
            )
        }
        func pill(_ snapshot: MenuBarGeometryRefresh.Snapshot) -> MenuBarSplitPillGeometry.StatusBounds {
            MenuBarSplitPillGeometry.statusBounds(
                itemBounds: snapshot.itemBounds, in: CGRect(x: 0, y: 0, width: 250, height: 30),
                screenFrame: display, leadingOutset: 7, trailingMargin: 7, notch: .init(frame: notch, margin: 6)
            )
        }
        let wide = (layout == .flat ? [] : [overflow]) + [revealed, retained, clock]
        let narrow = (layout == .persistentOverflow ? [overflow] : []) + [retained, clock]
        harness.value = .init(itemBounds: revealing ? narrow : wide, chevronFrame: .zero)
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()
        var completions = harness.completions.makeAsyncIterator()
        harness.refresh.schedule(.immediate)
        _ = try #require(await sleeps.next())
        _ = try #require(await publications.next())
        _ = try #require(await completions.next())
        if layout == .persistentOverflow || (layout == .overflow && !revealing) {
            try #require(await sleeps.next() == .milliseconds(125))
        }

        let ownerBounds = revealing ? wide : narrow
        let chevron = revealing ? CGRect.zero : CGRect(x: 205, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: ownerBounds, chevronFrame: chevron)
        var visible = drawn(expanded: !revealing)
        harness.readVisible = { visible }
        harness.isRevealed = revealing

        harness.refresh.schedule(.visibilityChanged)
        let delays = [try #require(await sleeps.next()), try #require(await sleeps.next())]
        #expect(delays.sorted() == [.milliseconds(16), .milliseconds(750)])
        #expect(harness.publishedSnapshots.count == 1, "A section request alone must not move the pill")
        #expect(harness.readCount == 1, "Owner geometry must not get ahead of what is drawn")

        visible = drawn(expanded: revealing)
        harness.clock.advance(by: .milliseconds(16))
        let firstRedraw = try #require(await publications.next())
        let firstPill = pill(firstRedraw)
        #expect(firstPill.trailing.minX == (revealing ? revealed.minX - 15 : 177))
        #expect(firstPill.trailing.maxX == 248)
        let expectedOverflow = layout == .persistentOverflow || (layout == .overflow && revealing)
        #expect(firstPill.overflow == (expectedOverflow ? overflow.insetBy(dx: -7, dy: 0) : .zero))
        #expect(harness.readCount == 1, "No owner debounce may delay a drawn change")

        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(734))
        let ownerSnapshot = try #require(await publications.next())
        #expect(ownerSnapshot.chevronFrame == chevron)
        #expect(pill(ownerSnapshot).trailing == firstPill.trailing)
        #expect(pill(ownerSnapshot).overflow == firstPill.overflow)
    }

    enum RevealSlotRead: CaseIterable {
        case immediate, oneFrameLate, unavailable
    }

    @Test("A blank-bar reveal uses the drawn right slot, not a temporary padded edge", arguments: RevealSlotRead.allCases)
    func revealUsesDrawnTrailingSlot(placement: RevealSlotRead) async throws {
        let display = CGRect(x: 0, y: 0, width: 250, height: 100)
        let notch = CGRect(x: 90, y: 70, width: 40, height: 30)
        let revealed = CGRect(x: 154, y: 0, width: 24, height: 30)
        let retained = CGRect(x: 200, y: 0, width: 24, height: 30)
        let clock = CGRect(x: 224, y: 0, width: 24, height: 30)
        var placedFrame: CGRect? = retained
        let harness = GeometryRefreshHarness(readPlacedFrame: { placedFrame })
        defer { harness.close() }
        func drawn(at x: CGFloat) -> MenuBarGeometryRefresh.Snapshot {
            .init(itemBounds: [CGRect(x: x, y: 0, width: 248 - x, height: 30)], chevronFrame: .zero,
                  sourceScreenFrame: display, hasInkBounds: true)
        }
        harness.notchFrame = notch
        harness.initialSnapshot = .init(itemBounds: [retained, clock], chevronFrame: .zero)
        harness.value = .init(itemBounds: [revealed, retained, clock], chevronFrame: .zero)
        harness.isRevealed = true
        var visible = drawn(at: 206)
        harness.readVisible = { visible }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        #expect(harness.publishedSnapshots.isEmpty)

        visible = drawn(at: 159)
        if placement == .immediate { placedFrame = revealed }
        harness.clock.advance(by: .milliseconds(16))
        _ = try #require(await sleeps.next())
        switch placement {
        case .immediate:
            break
        case .oneFrameLate:
            #expect(harness.publishedSnapshots.isEmpty, "A stale AX slot must not cause a provisional redraw")
            placedFrame = revealed
            harness.clock.advance(by: .milliseconds(16))
            _ = try #require(await sleeps.next())
        case .unavailable:
            #expect(harness.publishedSnapshots.isEmpty)
            placedFrame = nil
            harness.clock.advance(by: .milliseconds(64))
            _ = try #require(await sleeps.next())
        }
        let first = try #require(await publications.next())
        let firstEdge = placement == .unavailable ? 147.0 : revealed.minX
        #expect(first.itemBounds.first?.minX == firstEdge)

        if placement != .unavailable {
            visible = drawn(at: 165)
            harness.clock.advance(by: .milliseconds(16))
            _ = try #require(await sleeps.next())
            #expect(harness.publishedSnapshots.count == 1, "The same status slot must not move as its pixels change")
            harness.clock.advance(by: .milliseconds(750))
            let settled = try #require(await publications.next())
            #expect(settled.itemBounds.first?.minX == revealed.minX)
        }
    }

    @Test("While the drawn bar is followed, the placed edge is read only beside a notch", arguments: [false, true])
    func followedBarReadsPlacedEdgeForNotchOnly(hasNotch: Bool) async throws {
        var reads = 0
        let harness = GeometryRefreshHarness(readPlacedFrame: {
            if Self.controlsPlacementRead { reads += 1 }
            return nil
        })
        defer { harness.close() }
        if hasNotch { harness.notchFrame = CGRect(x: 90, y: 70, width: 40, height: 30) }
        harness.initialSnapshot = harness.snapshot(at: 180)
        harness.value = harness.snapshot(at: 180)

        await Self.$controlsPlacementRead.withValue(true) { await harness.refresh.refreshPlacedTrailingFrame() }
        #expect(reads == 1)
        harness.refresh.schedule(.visibilityChanged)
        try #require(harness.refresh.isFollowingVisibility)
        reads = 0
        await Self.$controlsPlacementRead.withValue(true) { await harness.refresh.refreshPlacedTrailingFrame() }
        #expect(reads == (hasNotch ? 1 : 0))
    }

    // Keep the gated reads separate from the real idle timer.
    @TaskLocal private static var controlsPlacementRead = false

    @Test("A pending reveal placement cannot widen the pill after a newer owner confirmation", arguments: [false, true])
    func revealPlacementOvertakenByOwnerConfirmation(useInkConfirmation: Bool) async throws {
        let placement = GeometryValueGate<CGRect>()
        let harness = GeometryRefreshHarness(readPlacedFrame: {
            guard Self.controlsPlacementRead else { return nil }
            return await placement.read()
        })
        defer {
            harness.close()
            placement.resume(nil)
        }
        let revealed = CGRect(x: 154, y: 0, width: 24, height: 30)
        harness.notchFrame = CGRect(x: 90, y: 70, width: 40, height: 30)
        harness.isRevealed = true
        let initial = harness.snapshot(at: 180)
        let settled = harness.snapshot(at: 200)
        harness.initialSnapshot = initial
        harness.value = settled
        func ink(at x: CGFloat) -> MenuBarGeometryRefresh.Snapshot {
            var snapshot = harness.snapshot(at: x)
            snapshot.sourceScreenFrame = CGRect(x: 0, y: 0, width: 250, height: 100)
            snapshot.hasInkBounds = true
            return snapshot
        }
        var visible = initial
        harness.readVisible = { visible }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var placementStarted = placement.started.makeAsyncIterator()

        let refresh = Self.$controlsPlacementRead.withValue(true) {
            harness.refresh.schedule(.visibilityChanged)
        }
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())

        visible = ink(at: 159)
        harness.clock.advance(by: .milliseconds(16))
        _ = try #require(await placementStarted.next())

        visible = useInkConfirmation ? ink(at: 212) : settled
        harness.clock.advance(by: .milliseconds(734))
        await refresh.value
        try #require(harness.drawnSnapshot?.itemBounds == settled.itemBounds)

        placement.resume(revealed)
        try #require(await sleeps.next() == .zero)
        try #require(await sleeps.next() == .milliseconds(250))
        #expect(!harness.refresh.hasPlacedTrailingFrame)
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [settled.itemBounds])

        harness.nativeOverflowBounds = [revealed]
        visible = ink(at: 159)
        harness.clock.advance(by: .milliseconds(250))
        try #require(await sleeps.next() == .milliseconds(250))
        #expect(harness.drawnSnapshot?.itemBounds.first?.minX == revealed.minX)
    }

    @Test("An idle slot read cannot widen the pill after a newer owner confirmation")
    func idlePlacementOvertakenByOwnerConfirmation() async throws {
        let placement = GeometryValueGate<CGRect>()
        let harness = GeometryRefreshHarness(readPlacedFrame: {
            guard Self.controlsPlacementRead else { return nil }
            return await placement.read()
        })
        defer {
            harness.close()
            placement.resume(nil)
        }
        let initial = harness.snapshot(at: 180)
        let settled = harness.snapshot(at: 200)
        harness.initialSnapshot = initial
        harness.value = initial
        var visible = initial
        harness.readVisible = { visible }
        var completions = harness.completions.makeAsyncIterator()
        var placementStarted = placement.started.makeAsyncIterator()
        harness.refresh.resume()
        _ = try #require(await completions.next())
        _ = try #require(await completions.next())

        let pendingPlacement = Task {
            await Self.$controlsPlacementRead.withValue(true) {
                await harness.refresh.refreshPlacedTrailingFrame()
            }
        }
        _ = try #require(await placementStarted.next())
        harness.clock.advance(by: .milliseconds(10))
        visible = settled
        harness.value = settled
        await harness.refresh.schedule(.immediate).value

        placement.resume(CGRect(x: 148, y: 0, width: 24, height: 30))
        await pendingPlacement.value
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [initial.itemBounds, settled.itemBounds])
    }

    @Test("Late overflow preserves the right edge unless a native chevron is drawn there", arguments: [false, true])
    func lateOverflowFollowsDrawnBar(hasNativeChevron: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let notch = CGRect(x: 90, y: 70, width: 40, height: 30)
        harness.notchFrame = notch
        harness.isRevealed = true
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let movedTrailing = trailing.offsetBy(dx: 4, dy: 0)
        let chevron = CGRect(x: 189, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: [trailing], chevronFrame: chevron)
        harness.initialSnapshot = harness.value
        var drawn = harness.value
        drawn.chevronFrame = .zero
        harness.readVisible = { drawn }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(750))
        let settled = try #require(await publications.next())
        #expect(settled.itemBounds == [trailing])
        _ = try #require(await sleeps.next())

        drawn.itemBounds = [overflow, movedTrailing]
        let nativeSlot = CGRect(x: 145, y: 70, width: 18, height: 30)
        if hasNativeChevron {
            drawn.hasInkBounds = true
            drawn.sourceScreenFrame = CGRect(x: 0, y: 0, width: 252, height: 100)
            harness.nativeOverflowBounds = [nativeSlot]
        }
        harness.clock.advance(by: .seconds(2))
        let redrawn = try #require(await publications.next())
        let spans = MenuBarSplitPillGeometry.ItemSpans(redrawn.itemBounds, notch: notch)
        let expectedOverflow = hasNativeChevron ? (overflow.minX - 4) ... (overflow.maxX + 4) : overflow.minX ... overflow.maxX
        #expect(spans.overflow == expectedOverflow)
        #expect(spans.trailing == (hasNativeChevron ? nativeSlot.minX ... movedTrailing.maxX : trailing.minX ... trailing.maxX))
        #expect(redrawn.chevronFrame == (hasNativeChevron ? .zero : chevron))

        drawn.itemBounds = [movedTrailing]
        if hasNativeChevron {
            harness.nativeOverflowBounds = []
            drawn.itemBounds = [trailing.offsetBy(dx: 20, dy: 0)]
        }
        harness.clock.advance(by: .seconds(6))
        let removed = try #require(await publications.next())
        if hasNativeChevron {
            #expect(removed.itemBounds.first?.minX == trailing.minX)
        } else {
            #expect(removed.itemBounds == [trailing])
        }
    }

    @Test("A quick second click discards geometry from the earlier transition", arguments: [false, true])
    func rapidToggleRejectsSupersededSample(revealing: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let gate = GeometryReadGate()
        defer { gate.resume(nil) }
        let old = harness.snapshot(at: revealing ? 50 : 200)
        let new = harness.snapshot(at: revealing ? 200 : 50)
        harness.initialSnapshot = old
        var reads = 0
        var visible = old
        harness.readVisible = {
            reads += 1
            return reads == 1 ? await gate.read() : visible
        }
        var entered = gate.started.makeAsyncIterator()
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await entered.next())
        #expect(await sleeps.next() == .milliseconds(750))
        harness.clock.advance(by: .milliseconds(5))
        harness.refresh.schedule(.visibilityChanged)
        let delays = [try #require(await sleeps.next()), try #require(await sleeps.next())]
        #expect(delays.sorted() == [.milliseconds(16), .milliseconds(750)])

        gate.resume(harness.snapshot(at: 110))
        visible = new
        harness.clock.advance(by: .milliseconds(16))
        #expect(await publications.next()?.itemBounds == new.itemBounds)
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [new.itemBounds])
    }

    @Test("A capture cropped for the previous app cannot move the pill")
    func appSwitchDiscardsInFlightCrop() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let gate = GeometryReadGate()
        defer { gate.resume(nil) }
        harness.initialSnapshot = harness.snapshot(at: 100)
        var reads = 0
        harness.readVisible = {
            reads += 1
            return reads == 1 ? await gate.read() : harness.snapshot(at: 150)
        }
        var entered = gate.started.makeAsyncIterator()
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()
        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await entered.next())
        #expect(await sleeps.next() == .milliseconds(750))
        harness.menuGeneration += 1
        gate.resume(harness.snapshot(at: 220))
        #expect(await sleeps.next() == .milliseconds(16))
        #expect(harness.publishedSnapshots.isEmpty)
        harness.clock.advance(by: .milliseconds(16))
        #expect(await publications.next()?.itemBounds.first?.minX == 150)
    }

    @Test("A later owner answer cannot widen or shrink the pill ahead of the drawn bar", arguments: [false, true])
    func ownerHasToAgreeWithDrawnBar(revealing: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let old = harness.snapshot(at: revealing ? 200 : 50)
        let new = harness.snapshot(at: revealing ? 50 : 200)
        harness.initialSnapshot = old
        harness.value = new
        var visible: MenuBarGeometryRefresh.Snapshot?
        harness.readVisible = { visible }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var completions = harness.completions.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        visible = old
        harness.clock.advance(by: .milliseconds(500))
        _ = try #require(await completions.next())
        #expect(await sleeps.next() == .milliseconds(16))
        harness.clock.advance(by: .milliseconds(250))
        try await requireOwnerRetry(&sleeps)
        harness.clock.advance(by: .milliseconds(50))
        _ = try #require(await completions.next())
        #expect(harness.publishedSnapshots.isEmpty)

        visible = new
        harness.refresh.schedule(.immediate)
        _ = try #require(await completions.next())
        #expect(harness.drawnSnapshot?.itemBounds == new.itemBounds)
    }

    @Test("An unavailable owner read retries once and paints the settled geometry")
    func unavailableOwnerReadRetries() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.value = harness.snapshot(at: 200)
        harness.readOperation = { harness.readCount == 1 ? nil : harness.value }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        let refresh = harness.refresh.schedule(.immediate)
        try #require(await sleeps.next() == .zero)
        try #require(await sleeps.next() == .milliseconds(50))
        #expect(harness.publishedSnapshots.isEmpty)
        harness.clock.advance(by: .milliseconds(50))
        await refresh.value
        #expect(harness.readsForceFresh == [false, true])
        #expect(harness.drawnSnapshot?.itemBounds == harness.value.itemBounds)
    }

    @Test("Unchanged or unavailable confirmation retries owners without resizing the drawn pill", arguments: [false, true])
    func unresolvedOwnerRetries(confirmationUnavailable: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let wide = harness.snapshot(at: 50)
        let narrow = harness.snapshot(at: 200)
        harness.initialSnapshot = wide
        harness.value = wide
        var visible: MenuBarGeometryRefresh.Snapshot? = wide
        harness.readVisible = { visible }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        visible = narrow
        harness.clock.advance(by: .milliseconds(16))
        #expect(await publications.next()?.itemBounds == narrow.itemBounds)
        _ = try #require(await sleeps.next())

        if confirmationUnavailable { visible = nil }
        harness.clock.advance(by: .milliseconds(734))
        try await requireOwnerRetry(&sleeps)
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [narrow.itemBounds])

        let chevron = CGRect(x: 214, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: narrow.itemBounds, chevronFrame: chevron)
        visible = narrow
        harness.clock.advance(by: .milliseconds(50))
        #expect(await publications.next()?.chevronFrame == chevron)
        #expect(harness.readsForceFresh == [false, true])
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [narrow.itemBounds, narrow.itemBounds])
    }

    @Test("A late hide redraws immediately, then gets exact owner bounds and the chevron")
    func lateHideRereadsSettledOwners() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let old = harness.snapshot(at: 50)
        let narrow = harness.snapshot(at: 200)
        harness.initialSnapshot = old
        harness.value = old
        var visible = old
        harness.readVisible = { visible }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(734))
        try #require(await sleeps.next() == .milliseconds(16))
        visible = narrow
        harness.clock.advance(by: .milliseconds(16))
        #expect(await publications.next()?.itemBounds == narrow.itemBounds)
        try await requireOwnerRetry(&sleeps)
        #expect(harness.drawnSnapshot?.itemBounds == narrow.itemBounds)

        let chevron = CGRect(x: 180, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: narrow.itemBounds, chevronFrame: chevron)
        harness.clock.advance(by: .milliseconds(50))
        #expect(await publications.next()?.chevronFrame == chevron)
    }

    @Test("An owner read overtaken by a drawn edge retries with the new watermark")
    func ownerReadOvertakenByDrawnEdgeRetries() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let owners = GeometryReadGate()
        defer { owners.resume(nil) }
        let wide = harness.snapshot(at: 50)
        var visible = wide
        harness.initialSnapshot = wide
        harness.value = wide
        harness.readVisible = { visible }
        harness.readOperation = { harness.readCount == 1 ? await owners.read() : harness.value }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var ownerStarted = owners.started.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        let refresh = harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(750))
        _ = try #require(await ownerStarted.next())
        let overtaken = harness.value
        try #require(await sleeps.next() == .milliseconds(32))

        visible = harness.snapshot(at: 200)
        harness.clock.advance(by: .milliseconds(32))
        let drawnAt = harness.clock.now
        try #require(await publications.next()?.itemBounds == visible.itemBounds)
        try #require(await sleeps.next() == .milliseconds(32))
        owners.resume(overtaken)
        try #require(await sleeps.next() == .milliseconds(50))

        let chevron = CGRect(x: 180, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: visible.itemBounds, chevronFrame: chevron)
        harness.clock.advance(by: .milliseconds(50))
        await refresh.value
        #expect(harness.readsForceFresh == [false, true])
        #expect(harness.readRequirements.last.flatMap(\.self) == drawnAt)
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [visible.itemBounds, visible.itemBounds])
        #expect(harness.drawnSnapshot?.chevronFrame == chevron)
    }

    @Test("Owner confirmation overtaken by an overflow redraw retries instead of publishing its chevron")
    func ownerConfirmationOvertakenByDrawnOverflowRetries() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let confirmation = GeometryReadGate()
        defer { confirmation.resume(nil) }
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        harness.value = .init(itemBounds: [overflow, trailing], chevronFrame: .zero)
        var drawn = MenuBarGeometryRefresh.Snapshot(itemBounds: [overflow, trailing], chevronFrame: .zero, hasInkBounds: true)
        var gateNextCapture = false
        harness.readVisible = {
            guard gateNextCapture else { return drawn }
            gateNextCapture = false
            return await confirmation.read()
        }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var entered = confirmation.started.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()
        await harness.refresh.schedule(.immediate).value
        try #require(await sleeps.next() == .zero)
        try #require(await sleeps.next() == .milliseconds(125))
        try #require(await publications.next()?.itemBounds == [overflow, trailing])

        harness.clock.advance(by: .milliseconds(125))
        try #require(await sleeps.next() == .milliseconds(125))
        #expect(harness.publishedSnapshots.count == 1, "Unchanged overflow must not redraw")

        gateNextCapture = true
        harness.value = .init(itemBounds: [trailing], chevronFrame: CGRect(x: 170, y: 0, width: 16, height: 30))
        let refresh = harness.refresh.schedule(.immediate)
        _ = try #require(await entered.next())
        try #require(await sleeps.next() == .zero)
        #expect(harness.readRequirements == [nil, nil], "Unchanged overflow must not advance the owner read cutoff")
        drawn.itemBounds = [trailing]
        harness.clock.advance(by: .milliseconds(125))
        let drawnAt = harness.clock.now
        try #require(await publications.next()?.itemBounds == [trailing])
        try #require(await sleeps.next() == .milliseconds(125))

        confirmation.resume(drawn)
        try #require(await sleeps.next() == .milliseconds(50))
        let chevron = CGRect(x: 189, y: 0, width: 16, height: 30)
        harness.value.chevronFrame = chevron
        harness.clock.advance(by: .milliseconds(50))
        await refresh.value
        #expect(harness.readsForceFresh == [false, false, true])
        #expect(harness.readRequirements.last.flatMap(\.self) == drawnAt)
        #expect(harness.publishedSnapshots.map(\.chevronFrame) == [.zero, .zero, chevron])
    }

    @Test("A pre-hide owner read remains stale after the visible bar moves and tracking ends")
    func drawnReadCutoffSurvivesSettlement() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let wide = harness.snapshot(at: 50)
        let narrow = harness.snapshot(at: 200)
        harness.initialSnapshot = wide
        var visible: MenuBarGeometryRefresh.Snapshot?
        harness.readVisible = { visible }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var completions = harness.completions.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(1))
        var stale = wide
        stale.readAt = harness.clock.now
        visible = narrow
        harness.clock.advance(by: .milliseconds(15))
        _ = try #require(await completions.next())
        #expect(harness.drawnSnapshot?.itemBounds == narrow.itemBounds)
        #expect(await sleeps.next() == .milliseconds(16))

        harness.value = narrow
        harness.clock.advance(by: .milliseconds(734))
        let confirmedAt = harness.clock.now
        _ = try #require(await completions.next())
        try #require(await sleeps.next() == .milliseconds(32))
        harness.clock.advance(by: .milliseconds(350))
        harness.readOperation = { stale }
        let refresh = harness.refresh.schedule(.immediate)
        try #require(await sleeps.next() == .zero)
        try #require(await sleeps.next() == .milliseconds(50))
        harness.clock.advance(by: .milliseconds(50))
        await refresh.value
        #expect(harness.readRequirements.last.flatMap(\.self) == confirmedAt)
        #expect(harness.drawnSnapshot?.itemBounds == narrow.itemBounds)
    }

    @Test("If the drawn bar cannot be read, settled owner bounds still paint the pill", arguments: [false, true])
    func unavailableDrawnBarUsesSettledOwner(revealing: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.isRevealed = revealing
        var publications = harness.publications.makeAsyncIterator()
        var sleeps = harness.clock.requests.makeAsyncIterator()
        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())

        #expect(harness.publishedSnapshots.isEmpty)
        harness.refresh.schedule(.immediate)
        #expect(await sleeps.next() == .milliseconds(750), "A refresh cannot take over during a toggle")
        harness.clock.advance(by: .milliseconds(750))
        #expect(await publications.next()?.itemBounds == harness.value.itemBounds)
        #expect(!harness.isPending)
    }

    @Test("Pre-toggle cached bounds cannot restore the cut-off pill, even after later frame events")
    func visibilityChangeRejectsOlderSnapshots() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let beforeToggle = harness.clock.now
        let stale = MenuBarGeometryRefresh.Snapshot(
            itemBounds: [CGRect(x: 200, y: 0, width: 100, height: 30)],
            chevronFrame: .zero,
            readAt: beforeToggle
        )
        harness.readOperation = { stale }
        var completions = harness.completions.makeAsyncIterator()
        harness.clock.advance(by: .milliseconds(10))
        let toggledAt = harness.clock.now

        harness.refresh.schedule(.visibilityChanged)
        harness.clock.advance(by: .milliseconds(750))
        _ = try #require(await completions.next())
        #expect(harness.publishedSnapshots.isEmpty)
        #expect(harness.readRequirements == [toggledAt])

        harness.refresh.schedule(.geometryChanged)
        harness.clock.advance(by: .milliseconds(200))
        _ = try #require(await completions.next())
        #expect(harness.publishedSnapshots.isEmpty)
        #expect(harness.readRequirements == [toggledAt, toggledAt])
    }

    @Test("Time queued on the main actor counts toward the settle deadline")
    func queuedWorkDoesNotAddAnotherDelay() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.geometryChanged)
        harness.clock.advance(by: .milliseconds(80))
        try #require(await sleeps.next() == .milliseconds(120))
        harness.clock.advance(by: .milliseconds(120))
        _ = try #require(await publications.next())
        #expect(harness.readCount == 1)
    }

    @Test("A superseded AX answer cannot replace fresh geometry or finish its pending read")
    func staleReadDoesNotPublishOrUnfreezeReplacement() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let obsoleteOwner = GeometryReadGate()
        let replacementOwner = GeometryReadGate()
        defer {
            obsoleteOwner.resume(nil)
            replacementOwner.resume(nil)
        }
        var obsoleteEntered = obsoleteOwner.started.makeAsyncIterator()
        var replacementEntered = replacementOwner.started.makeAsyncIterator()
        harness.readOperation = {
            await (harness.readCount == 1 ? obsoleteOwner : replacementOwner).read()
        }

        let obsolete = harness.refresh.schedule(.immediate)
        _ = try #require(await obsoleteEntered.next())
        let replacement = harness.refresh.schedule(.immediate)
        _ = try #require(await replacementEntered.next())

        obsoleteOwner.resume(.init(itemBounds: [], chevronFrame: .zero))
        await obsolete.value
        #expect(harness.publishedSnapshots.isEmpty)
        #expect(harness.isPending)

        replacementOwner.resume(harness.value)
        await replacement.value

        #expect(harness.readCount == 2)
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [harness.value.itemBounds])
        #expect(harness.pendingChanges == [true, true, false])
    }

    @Test("Cancel abandons pending reads; the next request gets a new deadline")
    func cancellationResetsDeadline() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.geometryChanged)
        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(180))
        harness.refresh.cancel()
        #expect(!harness.isPending)
        harness.refresh.schedule(.geometryChanged)
        #expect(await sleeps.next() == .milliseconds(200))
        harness.clock.advance(by: .milliseconds(200))
        _ = try #require(await publications.next())
        #expect(harness.readCount == 1)
    }

    @Test("A burst of settled geometry events performs one current read")
    func geometryBurstCoalescesWithoutStarvation() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.geometryChanged)
        _ = try #require(await sleeps.next())
        for remaining in stride(from: 180, through: 20, by: -20) {
            harness.clock.advance(by: .milliseconds(20))
            harness.refresh.schedule(.geometryChanged)
            #expect(await sleeps.next() == .milliseconds(remaining))
        }
        harness.clock.advance(by: .milliseconds(20))
        _ = try #require(await publications.next())
        #expect(harness.readCount == 1)
        #expect(harness.publishedSnapshots.count == 1)
    }
}

extension MenuBarGeometryRefreshTests {
    @Test("A late hide follows both pill edges while the owner read is pending", arguments: [false, true], [false, true])
    func lateConcealFollowsDrawnBar(readCrossesDeadline: Bool, hadOverflow: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let owners = GeometryReadGate()
        let capture = GeometryReadGate()
        defer {
            owners.resume(nil)
            capture.resume(nil)
        }
        harness.notchFrame = CGRect(x: 90, y: 70, width: 40, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        let chevron = CGRect(x: 189, y: 0, width: 16, height: 30)
        harness.initialSnapshot = .init(itemBounds: hadOverflow ? [overflow, trailing] : [trailing], chevronFrame: chevron)
        var drawn: MenuBarGeometryRefresh.Snapshot? = harness.initialSnapshot
        var suspendCapture = false
        harness.readVisible = { suspendCapture ? await capture.read() : drawn }
        harness.readOperation = { await owners.read() }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var ownerStarted = owners.started.makeAsyncIterator()
        var captureStarted = capture.started.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        let shortened = trailing.offsetBy(dx: 4, dy: 0)
        let collapsed = MenuBarGeometryRefresh.Snapshot(itemBounds: [shortened], chevronFrame: .zero)
        if readCrossesDeadline {
            suspendCapture = true
            harness.clock.advance(by: .milliseconds(734))
            _ = try #require(await captureStarted.next())
            harness.clock.advance(by: .milliseconds(16))
            _ = try #require(await ownerStarted.next())
            suspendCapture = false
            drawn = collapsed
            capture.resume(collapsed)
        } else {
            harness.clock.advance(by: .milliseconds(750))
            _ = try #require(await ownerStarted.next())
            let interval: Duration = .milliseconds(hadOverflow ? 16 : 32)
            try #require(await sleeps.next() == interval)
            drawn = nil
            harness.clock.advance(by: interval)
            try #require(await sleeps.next() == interval)
            #expect(harness.publishedSnapshots.isEmpty, "An unavailable sample must not move either pill")
            drawn = collapsed
            harness.clock.advance(by: interval)
        }
        let redrawn = try #require(await publications.next())
        #expect(redrawn.itemBounds == [shortened])
        #expect(redrawn.chevronFrame == chevron)
        #expect(harness.drawnSnapshot?.itemBounds == [shortened], "Both pills must update without waiting for the owner read")
    }

    @Test("Native overflow clears on press or without input, and stale slots cannot restore it", arguments: [false, true])
    func nativeOverflowClearsWithoutASectionChange(clicked: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let display = CGRect(x: 0, y: 0, width: 250, height: 100)
        harness.notchFrame = CGRect(x: 90, y: 70, width: 40, height: 30)
        harness.isRevealed = true
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        let chevron = CGRect(x: 189, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: [overflow, trailing], chevronFrame: chevron)
        let ink = harness.value.itemBounds.map { $0.insetBy(dx: 4, dy: 0) }
        var drawn = MenuBarGeometryRefresh.Snapshot(
            itemBounds: ink, chevronFrame: .zero, sourceScreenFrame: display, hasInkBounds: true
        )
        harness.readVisible = { drawn }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()
        harness.refresh.schedule(.immediate)
        try #require(await sleeps.next() == .zero)
        #expect(await publications.next()?.itemBounds == [overflow, trailing])
        try #require(await sleeps.next() == .milliseconds(125))
        harness.clock.advance(by: .seconds(12))
        try #require(await sleeps.next() == .milliseconds(125))

        if clicked {
            harness.nativeOverflowBounds = [chevron]
            harness.refresh.followNativeOverflowClick(at: CGPoint(x: 195, y: 12))
            try #require(await sleeps.next() == .milliseconds(16))
            // A quick release must not replace the fast read already in flight.
            harness.refresh.followNativeOverflowClick(at: CGPoint(x: 195, y: 12))
        }
        drawn.itemBounds = [ink[1]]
        let interval: Duration = clicked ? .milliseconds(16) : .milliseconds(125)
        harness.clock.advance(by: interval)
        let redrawn = try #require(await publications.next())
        #expect(redrawn.itemBounds == [trailing])
        #expect(redrawn.chevronFrame == chevron)
        #expect(harness.drawnSnapshot?.itemBounds == [trailing])
        #expect(harness.readCount == 1, "Neither a section transition nor an owner read was needed")
        try #require(await sleeps.next() == interval)

        drawn = harness.value // Failed capture fell back to stale AX.
        harness.refresh.schedule(.immediate)
        try #require(await sleeps.next() == .zero)
        try #require(await sleeps.next() == .milliseconds(50))
        #expect(harness.publishedSnapshots.last?.itemBounds == [trailing])
    }

    @Test("Sustained placed reads clear overflow when ink capture stops")
    func placedBoundsRecoverAfterInkCaptureStops() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        harness.value = .init(itemBounds: [overflow, trailing], chevronFrame: .zero)
        var drawn = MenuBarGeometryRefresh.Snapshot(itemBounds: [overflow, trailing], chevronFrame: .zero, hasInkBounds: true)
        harness.readVisible = { drawn }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        await harness.refresh.schedule(.immediate).value
        try #require(await sleeps.next() == .zero)
        try #require(await sleeps.next() == .milliseconds(125))
        try #require(await publications.next()?.itemBounds == [overflow, trailing])

        drawn = .init(itemBounds: [trailing], chevronFrame: .zero)
        harness.clock.advance(by: .seconds(2))
        try #require(await sleeps.next() == .milliseconds(125))
        #expect(harness.publishedSnapshots.last?.itemBounds == [overflow, trailing], "Keep ink across the first dropped capture")

        harness.clock.advance(by: .milliseconds(500))
        #expect(await publications.next()?.itemBounds == [trailing])
        try #require(await sleeps.next() == .milliseconds(125))

        let chevron = CGRect(x: 189, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: [trailing], chevronFrame: chevron)
        await harness.refresh.schedule(.immediate).value
        #expect(harness.drawnSnapshot?.itemBounds == [trailing])
        #expect(harness.drawnSnapshot?.chevronFrame == chevron)
    }

    @Test("An AX disagreement started before the latest agreement cannot backdate overflow removal")
    func staleDisagreementDoesNotStartOverflowExpiry() {
        let notch = CGRect(x: 90, y: 0, width: 40, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let right = CGRect(x: 150, y: 0, width: 98, height: 30)
        let visible = MenuBarGeometryRefresh.Snapshot(itemBounds: [overflow, right], chevronFrame: .zero)
        let absent = MenuBarGeometryRefresh.Snapshot(itemBounds: [right], chevronFrame: .zero)
        var pixels = visible
        pixels.hasInkBounds = true
        var ink = MenuBarGeometryRefresh.OverflowInk()
        let start = ContinuousClock.now

        _ = ink.reconcile(pixels, with: visible, readAt: start, notch: notch)
        _ = ink.reconcile(visible, with: visible, readAt: start + .milliseconds(700), notch: notch)
        for offset in [210, 850, 1349] {
            let drawn = ink.reconcile(absent, with: visible, readAt: start + .milliseconds(offset), notch: notch)
            #expect(drawn.itemBounds.contains(overflow))
        }
        let drawn = ink.reconcile(absent, with: visible, readAt: start + .milliseconds(1350), notch: notch)
        #expect(drawn.itemBounds == [right])
    }

    @Test("The right tint uses the native seat while the chevron's ink moves inside it")
    func chevronInkStaysAnchoredToNativeSeat() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let screen = CGRect(x: 0, y: 0, width: 250, height: 100)
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let button = CGRect(x: 148, y: 1, width: 18, height: 28)
        let right = CGRect(x: 180, y: 0, width: 68, height: 30)
        harness.nativeOverflowBounds = [button]
        harness.initialSnapshot = .init(itemBounds: [right], chevronFrame: .zero)
        var bounds = CGRect(x: 157, y: 10, width: 91, height: 12)
        harness.readVisible = { .init(itemBounds: [bounds], chevronFrame: .zero, sourceScreenFrame: screen, hasInkBounds: true) }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.followNativeOverflowClick(at: CGPoint(x: button.midX, y: button.midY))
        #expect(await publications.next()?.itemBounds.first?.minX == button.minX)
        try #require(await sleeps.next() == .milliseconds(16))

        bounds = CGRect(x: 152, y: 10, width: 96, height: 12)
        harness.clock.advance(by: .milliseconds(16))
        try #require(await sleeps.next() == .milliseconds(16))
        #expect(harness.publishedSnapshots.last?.itemBounds.first?.minX == button.minX)

        bounds = right
        harness.clock.advance(by: .milliseconds(16))
        let departed = try #require(await publications.next()?.itemBounds.first)
        #expect(departed.minX >= button.maxX)
    }

    @Test("Resuming samples drawn bounds before a pending owner read and keeps tracking overflow")
    func resumeFollowsDrawnOverflowBeforeOwnersReturn() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let owners = GeometryReadGate()
        defer { owners.resume(nil) }
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        let chevron = CGRect(x: 189, y: 0, width: 16, height: 30)
        harness.initialSnapshot = .init(itemBounds: [trailing], chevronFrame: chevron)
        var drawn = MenuBarGeometryRefresh.Snapshot(itemBounds: [overflow, trailing], chevronFrame: .zero, hasInkBounds: true)
        harness.readVisible = { drawn }
        harness.readOperation = { await owners.read() }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.resume()
        let first = try #require(await publications.next())
        #expect(first.itemBounds == [overflow, trailing])
        #expect(first.chevronFrame == chevron)
        let delays = [try #require(await sleeps.next()), try #require(await sleeps.next())]
        #expect(delays.sorted() == [.zero, .milliseconds(125)])

        drawn.itemBounds = [trailing]
        harness.clock.advance(by: .milliseconds(125))
        #expect(await publications.next()?.itemBounds == [trailing])
    }

    @Test("Menu titles and status items never start fast overflow sampling", arguments: [false, true])
    func ordinaryClicksLeaveMenusAlone(expanded: Bool) {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        harness.initialSnapshot = .init(itemBounds: expanded ? [overflow, trailing] : [trailing], chevronFrame: .zero)
        harness.nativeOverflowBounds = [CGRect(x: 174, y: 1, width: 18, height: 28)]
        for x in [20, 160, 173, 192, 220] {
            harness.refresh.followNativeOverflowClick(at: CGPoint(x: x, y: 15))
            #expect(!harness.refresh.isFollowingVisibility)
        }
    }

    @Test("Native arrows follow status items with or without a notch, sections open or closed", arguments: [false, true], [false, true])
    func nativeOverflowRevealStartsWithNoOverflow(revealed: Bool, notched: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.notchFrame = notched ? CGRect(x: 90, y: 70, width: 40, height: 30) : nil
        harness.isRevealed = revealed
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        let chevron = CGRect(x: 190, y: 0, width: 16, height: 30)
        harness.initialSnapshot = .init(itemBounds: [trailing], chevronFrame: chevron)
        var drawn = try #require(harness.initialSnapshot)
        harness.readVisible = { drawn }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.nativeOverflowBounds = [chevron]
        harness.refresh.followNativeOverflowClick(at: CGPoint(x: 196, y: 12))
        try #require(harness.refresh.isFollowingVisibility)
        try #require(await sleeps.next() == .milliseconds(16))
        harness.refresh.acceptPlacedTrailingFrame(trailing.offsetBy(dx: -5, dy: 0))
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let moved = trailing.offsetBy(dx: 4, dy: 0)
        drawn.itemBounds = notched ? [overflow, moved] : [moved]
        harness.clock.advance(by: .milliseconds(16))
        let redrawn = try #require(await publications.next())
        let spans = MenuBarSplitPillGeometry.ItemSpans(redrawn.itemBounds, notch: harness.notchFrame)
        #expect(spans.overflow == (notched ? overflow.minX ... overflow.maxX : nil))
        #expect(spans.trailing == moved.minX ... moved.maxX)
        #expect(redrawn.chevronFrame == chevron)
        #expect(harness.drawnSnapshot?.itemBounds == redrawn.itemBounds)
        #expect(harness.readCount == 0)
    }

    @Test("Rapid clicks keep the sampler fast through the second native transition")
    func rapidNativeClickExtendsSampling() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.notchFrame = CGRect(x: 90, y: 70, width: 40, height: 30)
        let trailing = CGRect(x: 150, y: 0, width: 98, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        harness.initialSnapshot = .init(itemBounds: [trailing], chevronFrame: .zero)
        var bounds = [trailing]
        harness.readVisible = { .init(itemBounds: bounds, chevronFrame: .zero) }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.nativeOverflowBounds = [CGRect(x: 150, y: 1, width: 18, height: 28)]
        harness.refresh.followNativeOverflowClick(at: CGPoint(x: 159, y: 12))
        try #require(await sleeps.next() == .milliseconds(16))
        harness.clock.advance(by: .milliseconds(120))
        try #require(await sleeps.next() == .milliseconds(16))
        harness.refresh.followNativeOverflowClick(at: CGPoint(x: 159, y: 12))

        harness.clock.advance(by: .milliseconds(640))
        try #require(await sleeps.next() == .milliseconds(16))
        bounds.insert(overflow, at: 0)
        harness.clock.advance(by: .milliseconds(16))
        #expect(await publications.next()?.itemBounds == [overflow, trailing])
    }

    @Test("A late native reflow updates the right pill after overflow is closed")
    func lateNativeReflowUpdatesTrailingPill() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let wide = CGRect(x: 150, y: 0, width: 98, height: 30)
        let narrow = CGRect(x: 190, y: 0, width: 58, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        harness.initialSnapshot = .init(itemBounds: [overflow, wide], chevronFrame: .zero)
        var bounds = [overflow, wide]
        harness.readVisible = { .init(itemBounds: bounds, chevronFrame: .zero, hasInkBounds: true) }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.nativeOverflowBounds = [CGRect(x: 190, y: 1, width: 18, height: 28)]
        harness.refresh.followNativeOverflowClick(at: CGPoint(x: 199, y: 12))
        try #require(await sleeps.next() == .milliseconds(16))
        bounds = [wide]
        harness.clock.advance(by: .milliseconds(16))
        #expect(await publications.next()?.itemBounds == [wide])
        try #require(await sleeps.next() == .milliseconds(16))

        bounds = [narrow]
        harness.clock.advance(by: .milliseconds(1084))
        #expect(await publications.next()?.itemBounds == [narrow])
        harness.refresh.acceptPlacedTrailingFrame(wide)
        #expect(harness.drawnSnapshot?.itemBounds == [narrow])
        #expect(harness.readCount == 0)
    }

    @Test("A stationary split pill fits a system slot when it appears and shrinks when it leaves", arguments: [false, true])
    func placedStatusSlotResizesPill(revealed: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let display = CGRect(x: 0, y: 0, width: 250, height: 100)
        let notch = CGRect(x: 90, y: 0, width: 40, height: 30)
        harness.notchFrame = notch
        harness.isRevealed = revealed
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let status = CGRect(x: 180, y: 0, width: 28, height: 30)
        let clock = CGRect(x: 222, y: 0, width: 26, height: 30)
        let indicator = CGRect(x: 148, y: 0, width: 24, height: 30)
        let old = MenuBarGeometryRefresh.Snapshot(itemBounds: [overflow, status, clock], chevronFrame: .zero)
        harness.initialSnapshot = old
        func pill(_ snapshot: MenuBarGeometryRefresh.Snapshot) -> MenuBarSplitPillGeometry.StatusBounds {
            MenuBarSplitPillGeometry.statusBounds(
                itemBounds: snapshot.itemBounds, in: CGRect(x: 0, y: 0, width: 250, height: 30),
                screenFrame: display, leadingOutset: 7, trailingMargin: 7, notch: .init(frame: notch, margin: 6)
            )
        }

        harness.refresh.acceptPlacedTrailingFrame(status)
        harness.refresh.acceptPlacedTrailingFrame(indicator)
        let wide = pill(try #require(harness.publishedSnapshots.last))
        #expect(wide.trailing.minX == indicator.minX - 7)
        #expect(wide.trailing.maxX == pill(old).trailing.maxX)
        #expect(wide.overflow == pill(old).overflow)

        var sleeps = harness.clock.requests.makeAsyncIterator()
        var completions = harness.completions.makeAsyncIterator()
        _ = try #require(await completions.next())
        harness.value = old
        harness.refresh.schedule(.immediate)
        _ = try #require(await sleeps.next())
        _ = try #require(await completions.next())
        #expect(harness.drawnSnapshot.map { pill($0).trailing } == wide.trailing)

        harness.refresh.acceptPlacedTrailingFrame(nil)
        #expect(harness.publishedSnapshots.last.map { pill($0).trailing } == wide.trailing)
        harness.refresh.acceptPlacedTrailingFrame(status)
        let narrow = pill(try #require(harness.publishedSnapshots.last))
        #expect(narrow.trailing == pill(old).trailing)
        #expect(narrow.overflow == wide.overflow)
    }

    @Test("Repeated missing placed reads release the live edge watcher without clearing stable bounds")
    func missingPlacedReadsReleaseLiveEdge() async {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let stable = CGRect(x: 148, y: 0, width: 24, height: 30)
        let narrower = CGRect(x: 180, y: 0, width: 28, height: 30)
        let fitted = stable.union(narrower)
        harness.initialSnapshot = .init(itemBounds: [fitted], chevronFrame: .zero)
        harness.value = .init(itemBounds: [narrower], chevronFrame: .zero)

        harness.refresh.acceptPlacedTrailingFrame(stable)
        harness.refresh.acceptPlacedTrailingFrame(nil)
        #expect(harness.refresh.hasPlacedTrailingFrame)
        await harness.refresh.schedule(.immediate).value
        #expect(harness.drawnSnapshot?.itemBounds == [fitted])

        harness.refresh.acceptPlacedTrailingFrame(nil)
        #expect(!harness.refresh.hasPlacedTrailingFrame)
        #expect(harness.drawnSnapshot?.itemBounds == [fitted])
        await harness.refresh.schedule(.immediate).value
        #expect(harness.drawnSnapshot?.itemBounds == [narrower])

        harness.refresh.acceptPlacedTrailingFrame(stable)
        #expect(harness.refresh.hasPlacedTrailingFrame)
        #expect(harness.drawnSnapshot?.itemBounds == [fitted])
    }

    @Test("An expired probe retires an unconfirmed slot that current ink excludes")
    func expiredPlacedProbeRetiresUnconfirmedSlot() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let status = CGRect(x: 180, y: 0, width: 28, height: 30)
        let indicator = CGRect(x: 148, y: 0, width: 24, height: 30)
        let wider = indicator.union(status)
        let narrow = MenuBarGeometryRefresh.Snapshot(itemBounds: [status], chevronFrame: .zero)
        harness.initialSnapshot = narrow
        harness.value = narrow
        harness.readVisible = { .init(itemBounds: [status], chevronFrame: .zero, hasInkBounds: true) }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.acceptPlacedTrailingFrame(indicator)
        try #require(await publications.next()?.itemBounds == [wider])
        try #require(await sleeps.next() == .milliseconds(32))
        #expect(harness.drawnSnapshot?.itemBounds == [wider], "Give an arriving icon a chance to draw")

        harness.clock.advance(by: .milliseconds(750))
        #expect(await publications.next()?.itemBounds == [status])
        harness.refresh.acceptPlacedTrailingFrame(indicator)
        harness.refresh.acceptPlacedTrailingFrame(nil)
        harness.refresh.acceptPlacedTrailingFrame(nil)
        harness.refresh.acceptPlacedTrailingFrame(indicator)
        #expect(harness.publishedSnapshots.map(\.itemBounds) == [[wider], [status]])
        #expect(!harness.refresh.hasPlacedTrailingFrame)
    }

    @Test("An active status probe still lets placed AX clear overflow when capture fails")
    func placedProbeLetsAXRecoverOverflow() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let overflow = CGRect(x: 46, y: 0, width: 24, height: 30)
        let status = CGRect(x: 180, y: 0, width: 28, height: 30)
        let indicator = CGRect(x: 148, y: 0, width: 24, height: 30)
        let wider = indicator.union(status)
        harness.initialSnapshot = .init(itemBounds: [overflow, status], chevronFrame: .zero)
        var drawn = MenuBarGeometryRefresh.Snapshot(itemBounds: [overflow, wider], chevronFrame: .zero, hasInkBounds: true)
        harness.readVisible = { drawn }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.acceptPlacedTrailingFrame(indicator)
        try #require(await publications.next()?.itemBounds == [overflow, wider])
        try #require(await sleeps.next() == .milliseconds(32))

        drawn = .init(itemBounds: [status], chevronFrame: .zero)
        harness.clock.advance(by: .seconds(2))
        try #require(await sleeps.next() == .milliseconds(125))
        #expect(harness.drawnSnapshot?.itemBounds == [overflow, wider])

        harness.clock.advance(by: .milliseconds(500))
        #expect(await publications.next()?.itemBounds == [wider], "An AX fallback may update the left run, not the probed right edge")
    }

    @Test("A bar that stands still is sampled less often until it changes or can't be read")
    func paceOfAStillBar() {
        let start = ContinuousClock.now
        let still = MenuBarGeometryRefresh.Snapshot(itemBounds: [CGRect(x: 180, y: 0, width: 28, height: 30)], chevronFrame: .zero)
        let moved = MenuBarGeometryRefresh.Snapshot(itemBounds: [CGRect(x: 150, y: 0, width: 58, height: 30)], chevronFrame: .zero)
        var pace = MenuBarGeometryRefresh.SamplePace(besidePlacedSlot: true)
        func next(_ snapshot: MenuBarGeometryRefresh.Snapshot?, _ seconds: Int) -> Duration {
            pace.interval(.milliseconds(125), after: snapshot, readAt: start + .seconds(seconds))
        }
        #expect([next(still, 0), next(still, 4)] == [.milliseconds(125), .milliseconds(125)])
        #expect(next(still, 5) == .milliseconds(250))
        #expect(next(moved, 6) == .milliseconds(125))
        #expect(next(moved, 11) == .milliseconds(250))
        #expect(next(nil, 12) == .milliseconds(125))
        #expect(next(moved, 13) == .milliseconds(125))

        pace = MenuBarGeometryRefresh.SamplePace(besidePlacedSlot: false)
        #expect([next(still, 0), next(still, 60)] == [.milliseconds(125), .milliseconds(125)])
    }

    @Test("An unavailable ink sample at probe expiry does not retire the placed slot", arguments: [false, true])
    func expiredPlacedProbeRequiresCurrentInk(usesPlacedFallback: Bool) {
        let edge = MenuBarPlacedStatusEdge()
        let status = CGRect(x: 180, y: 0, width: 28, height: 30)
        let indicator = CGRect(x: 148, y: 0, width: 24, height: 30)
        let narrow = MenuBarGeometryRefresh.Snapshot(itemBounds: [status], chevronFrame: .zero)
        let ink = MenuBarGeometryRefresh.Snapshot(itemBounds: [status], chevronFrame: .zero, hasInkBounds: true)
        _ = edge.accept(indicator)
        #expect(edge.frame(matching: ink, notch: nil) == indicator)
        edge.expireProbe(for: indicator)
        #expect(edge.frame(matching: usesPlacedFallback ? narrow : nil, notch: nil) == indicator)
        #expect(edge.frame(matching: ink, notch: nil) == nil, "A later valid ink read can still retire the slot")
        #expect(edge.accept(status))
        #expect(edge.accept(indicator))
        edge.expireProbe(for: indicator)
        _ = edge.frame(matching: usesPlacedFallback ? narrow : nil, notch: nil)
        edge.releaseUnconfirmedProbe(for: indicator)
        #expect(!edge.hasSample, "Missing ink must not block the live edge indefinitely")
        #expect(!edge.accept(indicator), "Repeating the same stale AX bound must not suppress the live edge again")
    }

    @Test("A status pill follows a departed icon without waiting for its AX slot to disappear", arguments: [false, true])
    func drawnDepartureOverridesStaleSlot(hasPreviousSlot: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let status = CGRect(x: 180, y: 0, width: 28, height: 30)
        let indicator = CGRect(x: 148, y: 0, width: 24, height: 30)
        let wider = indicator.union(status)
        harness.initialSnapshot = .init(itemBounds: [status], chevronFrame: .zero)
        var ink = wider
        harness.readVisible = { .init(itemBounds: [ink], chevronFrame: .zero, hasInkBounds: true) }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        if hasPreviousSlot {
            harness.refresh.acceptPlacedTrailingFrame(status)
        }
        harness.refresh.acceptPlacedTrailingFrame(indicator)
        #expect(await publications.next()?.itemBounds == [wider])
        try #require(await sleeps.next() == .milliseconds(32))
        harness.clock.advance(by: .seconds(2))
        try #require(await sleeps.next() == .milliseconds(125))

        ink = status
        harness.clock.advance(by: .milliseconds(125))
        #expect(await publications.next()?.itemBounds == [status])
        harness.refresh.acceptPlacedTrailingFrame(indicator)
        #expect(harness.drawnSnapshot?.itemBounds == [status])

        _ = try #require(await sleeps.next())
        ink = wider
        harness.clock.advance(by: .milliseconds(125))
        #expect(await publications.next()?.itemBounds == [wider])
    }

    @Test("A placed status slot cannot clip a newly drawn edge during reflow", arguments: [false, true])
    func drawnLeadingEdgeOverridesStaleSlot(ownerRefresh: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.notchFrame = CGRect(x: 90, y: 0, width: 40, height: 30)
        let status = CGRect(x: 180, y: 0, width: 28, height: 30)
        let indicator = CGRect(x: 148, y: 0, width: 24, height: 30)
        let reflowed = indicator.union(status).insetBy(dx: -5, dy: 0)
        harness.initialSnapshot = .init(itemBounds: [status], chevronFrame: .zero)
        var ink = indicator.union(status)
        harness.readVisible = { .init(itemBounds: [ink], chevronFrame: .zero, hasInkBounds: true) }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var completions = harness.completions.makeAsyncIterator()

        harness.refresh.acceptPlacedTrailingFrame(indicator)
        _ = try #require(await completions.next())
        try #require(await sleeps.next() == .milliseconds(32))
        _ = try #require(await completions.next())
        ink = reflowed
        if ownerRefresh {
            harness.value = .init(itemBounds: [reflowed], chevronFrame: .zero)
            harness.refresh.schedule(.immediate)
            try #require(await sleeps.next() == .zero)
            _ = try #require(await completions.next())
        } else {
            harness.clock.advance(by: .milliseconds(32))
            _ = try #require(await sleeps.next())
        }
        #expect(harness.drawnSnapshot?.itemBounds == [reflowed])
    }

    @Test("The first settled read restores an unchanged system slot after reflow")
    func samePlacedSlotReconcilesAfterReflow() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let status = CGRect(x: 160, y: 0, width: 28, height: 30)
        let clock = CGRect(x: 222, y: 0, width: 26, height: 30)
        harness.initialSnapshot = .init(itemBounds: [status, clock], chevronFrame: .zero)
        harness.refresh.acceptPlacedTrailingFrame(status)
        harness.readVisible = { .init(itemBounds: [clock], chevronFrame: .zero) }
        var publications = harness.publications.makeAsyncIterator()
        var sleeps = harness.clock.requests.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        #expect(await publications.next()?.itemBounds == [clock])
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(750))
        harness.refresh.acceptPlacedTrailingFrame(status)
        #expect(harness.publishedSnapshots.last?.itemBounds == [status.union(clock)])
    }

    enum HeldRelease: CaseIterable {
        case commandLast, buttonLast, commandUpBeforeThePressArrived
    }

    @Test("A ⌘-press starts no captures, and the pill follows once ⌘ and the button are up", arguments: HeldRelease.allCases)
    func commandPressDefersSampling(release: HeldRelease) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let before = CGRect(x: 150, y: 0, width: 98, height: 30)
        let after = CGRect(x: 180, y: 0, width: 68, height: 30)
        harness.initialSnapshot = .init(itemBounds: [before], chevronFrame: .zero)
        harness.readVisible = { .init(itemBounds: [after], chevronFrame: .zero, hasInkBounds: true) }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.heldInput = .init(isCommandDown: release != .commandUpBeforeThePressArrived, isButtonDown: true)
        harness.refresh.followNativeOverflowClick(at: .zero, inMenuBar: true, withCommand: true)
        #expect(!harness.refresh.isFollowingVisibility)
        for _ in 0 ..< 20 {
            try #require(await sleeps.next() == .milliseconds(50))
            harness.clock.advance(by: .milliseconds(50))
        }
        harness.heldInput = .init(isCommandDown: release == .commandLast, isButtonDown: release != .commandLast)
        if release == .commandLast {
            harness.refresh.followNativeOverflowClick(at: .zero, inMenuBar: false, withCommand: true)
        }
        for _ in 0 ..< 20 {
            try #require(await sleeps.next() == .milliseconds(50))
            harness.clock.advance(by: .milliseconds(50))
        }
        #expect(harness.visibleReadCount == 0)

        try #require(await sleeps.next() == .milliseconds(50))
        harness.heldInput = .init()
        harness.clock.advance(by: .milliseconds(50))
        #expect(await publications.next()?.itemBounds == [after])
        #expect(harness.refresh.isFollowingVisibility)
        try #require(await sleeps.next() == .milliseconds(16))
    }

    enum CaptureTrigger: CaseIterable {
        case click, placedStatus, reveal, ownerRead
    }

    @Test("Captures already under way pause while ⌘ is down and read the bar again after it", arguments: CaptureTrigger.allCases)
    func commandPausesRunningCaptures(trigger: CaptureTrigger) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.isRevealed = true
        let before = CGRect(x: 150, y: 0, width: 98, height: 30)
        let after = CGRect(x: 140, y: 0, width: 108, height: 30)
        harness.initialSnapshot = .init(itemBounds: [before], chevronFrame: .zero)
        harness.value = .init(itemBounds: [before], chevronFrame: .zero)
        var drawn = [before]
        harness.readVisible = { .init(itemBounds: drawn, chevronFrame: .zero, hasInkBounds: true) }
        var sleeps = harness.clock.requests.makeAsyncIterator()

        switch trigger {
        case .click:
            harness.nativeOverflowBounds = [before]
            harness.refresh.followNativeOverflowClick(at: CGPoint(x: before.midX, y: before.midY))
            harness.nativeOverflowBounds = []
        case .placedStatus: harness.refresh.acceptPlacedTrailingFrame(before.insetBy(dx: -1, dy: 0))
        case .ownerRead: harness.refresh.resume()
        case .reveal: harness.refresh.schedule(.visibilityChanged)
        }
        while harness.visibleReadCount == 0 {
            _ = try #require(await sleeps.next())
        }
        await harness.settle()
        if trigger == .ownerRead {
            harness.value.itemBounds = [after]
            harness.refresh.schedule(.geometryChanged)
        }
        harness.heldInput.isCommandDown = true
        let readsBeforeHold = harness.visibleReadCount
        for _ in 0 ..< 60 {
            harness.clock.advance(by: .milliseconds(50))
            await harness.settle()
        }
        #expect(harness.visibleReadCount == readsBeforeHold)

        drawn = [after]
        harness.menuGeneration += 1
        harness.heldInput.isCommandDown = false
        harness.clock.advance(by: .milliseconds(50))
        await harness.settle()
        #expect(harness.visibleReadCount > readsBeforeHold)
        #expect(harness.publishedSnapshots.last?.itemBounds.last?.minX == after.minX)
    }

    @Test("⌘ going down again just as the pause ends delays the follow instead of dropping it")
    func commandReturningAtReleaseKeepsTheClick() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let after = CGRect(x: 180, y: 0, width: 68, height: 30)
        harness.readVisible = { .init(itemBounds: [after], chevronFrame: .zero, hasInkBounds: true) }
        harness.heldInput = .init(isCommandDown: true)
        var sleeps = harness.clock.requests.makeAsyncIterator()

        harness.refresh.followNativeOverflowClick(at: .zero, inMenuBar: true, withCommand: true)
        try #require(await sleeps.next() == .milliseconds(50))
        harness.nextHeldInputs = [.init(), .init(isCommandDown: true)]
        harness.clock.advance(by: .milliseconds(50))
        await harness.settle()
        #expect(harness.nextHeldInputs.isEmpty)
        #expect(harness.refresh.isFollowingVisibility)
        #expect(harness.visibleReadCount == 0)

        harness.heldInput = .init()
        harness.clock.advance(by: .milliseconds(50))
        await harness.settle()
        #expect(harness.publishedSnapshots.last?.itemBounds == [after])
    }

    @Test("Closing the panel during a ⌘-press drops the click it was going to follow")
    func cancelDropsDeferredClick() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        harness.heldInput = .init(isCommandDown: true, isButtonDown: true)
        var sleeps = harness.clock.requests.makeAsyncIterator()

        harness.refresh.followNativeOverflowClick(at: .zero, inMenuBar: true, withCommand: true)
        try #require(await sleeps.next() == .milliseconds(50))
        harness.refresh.cancel()
        harness.heldInput = .init()
        harness.clock.advance(by: .milliseconds(50))
        await harness.settle()
        #expect(harness.visibleReadCount == 0)
        #expect(!harness.refresh.isFollowingVisibility)
    }
}

@MainActor
private final class GeometryRefreshHarness {
    let clock = GeometryRefreshClock()
    var value = MenuBarGeometryRefresh.Snapshot(
        itemBounds: [CGRect(x: 100, y: 0, width: 24, height: 30)],
        chevronFrame: .zero
    )
    var readCount = 0
    var visibleReadCount = 0
    var heldInput = MenuBarCommandDragPause.Input()
    var nextHeldInputs: [MenuBarCommandDragPause.Input] = []
    var readRequirements: [ContinuousClock.Instant?] = []
    var readsForceFresh: [Bool] = []
    var menuGeneration: UInt64 = 0
    var isPending = false
    var pendingChanges: [Bool] = []
    var publishedSnapshots: [MenuBarGeometryRefresh.Snapshot] = []
    private(set) var drawnSnapshot: MenuBarGeometryRefresh.Snapshot?
    var readOperation: (() async -> MenuBarGeometryRefresh.Snapshot?)?
    var initialSnapshot: MenuBarGeometryRefresh.Snapshot?
    var notchFrame: CGRect?
    var nativeOverflowBounds: [CGRect] = []
    var isRevealed = false
    var readVisible: (@MainActor () async -> MenuBarGeometryRefresh.Snapshot?)?
    private let readPlacedFrame: (@MainActor () async -> CGRect?)?
    let publications: AsyncStream<MenuBarGeometryRefresh.Snapshot>
    private let publishContinuation: AsyncStream<MenuBarGeometryRefresh.Snapshot>.Continuation
    let completions: AsyncStream<Void>
    private let completionContinuation: AsyncStream<Void>.Continuation

    init(readPlacedFrame: (@MainActor () async -> CGRect?)? = nil) {
        self.readPlacedFrame = readPlacedFrame
        (publications, publishContinuation) = AsyncStream.makeStream()
        (completions, completionContinuation) = AsyncStream.makeStream()
    }

    func snapshot(at x: CGFloat) -> MenuBarGeometryRefresh.Snapshot {
        .init(itemBounds: [CGRect(x: x, y: 0, width: 240 - x, height: 30)], chevronFrame: .zero, readAt: clock.now)
    }

    lazy var refresh = MenuBarGeometryRefresh(
        sources: .init(
            read: { [weak self] minimumReadTime, refreshOwners in
                guard let self else { return nil }
                readCount += 1
                readRequirements.append(minimumReadTime)
                readsForceFresh.append(refreshOwners)
                value.readAt = clock.now
                if let readOperation {
                    return await readOperation()
                }
                return value
            },
            readVisible: { [weak self] in
                self?.visibleReadCount += 1
                return await self?.readVisible?()
            },
            readPlacedFrame: readPlacedFrame,
            menuGeneration: { [weak self] in self?.menuGeneration },
            notchFrame: { [weak self] in self?.notchFrame },
            nativeOverflowBounds: { [weak self] in self?.nativeOverflowBounds ?? [] },
            isRevealed: { [weak self] in self?.isRevealed ?? false },
            currentSnapshot: { [weak self] in
                self?.publishedSnapshots.last ?? self?.initialSnapshot ?? .init(itemBounds: [], chevronFrame: .zero)
            }
        ),
        output: .init(
            publish: { [weak self] snapshot in
                self?.publishedSnapshots.append(snapshot)
                self?.publishContinuation.yield(snapshot)
            },
            setPending: { [weak self] pending, _ in
                self?.isPending = pending
                self?.pendingChanges.append(pending)
                if !pending {
                    self?.drawnSnapshot = self?.publishedSnapshots.last
                    self?.completionContinuation.yield()
                }
            }
        ),
        timing: .init(
            heldInput: { [weak self] in
                guard let self else { return .init() }
                if !nextHeldInputs.isEmpty { heldInput = nextHeldInputs.removeFirst() }
                return heldInput
            },
            now: { [clock] in clock.now },
            sleep: { [clock] in try await clock.sleep(for: $0) }
        )
    )

    func settle() async {
        for _ in 0 ..< 50 {
            await Task.yield()
        }
    }

    func close() {
        refresh.cancel()
        readOperation = nil
        readVisible = nil
        clock.close()
        publishContinuation.finish()
        completionContinuation.finish()
    }
}

/// At the visibility deadline the sampler and owner read wake together, so
/// either task can ask the clock for its next tick first.
@MainActor
private func requireOwnerRetry(_ sleeps: inout AsyncStream<Duration>.Iterator) async throws {
    if try #require(await sleeps.next(isolation: #isolation)) != .milliseconds(50) {
        try #require(await sleeps.next(isolation: #isolation) == .milliseconds(50))
    }
}

private typealias GeometryReadGate = GeometryValueGate<MenuBarGeometryRefresh.Snapshot>

@MainActor
private final class GeometryValueGate<Value: Sendable> {
    let started: AsyncStream<Void>
    private let startedContinuation: AsyncStream<Void>.Continuation
    private var continuation: CheckedContinuation<Value?, Never>?

    init() {
        (started, startedContinuation) = AsyncStream.makeStream()
    }

    func read() async -> Value? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            startedContinuation.yield()
        }
    }

    func resume(_ value: Value?) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}

/// Cancellation deliberately does not resume a sleeper: old work can finish
/// after its replacement, as an AX read that ignores cancellation can do.
@MainActor
private final class GeometryRefreshClock {
    var now = ContinuousClock.now
    let requests: AsyncStream<Duration>
    private let requestContinuation: AsyncStream<Duration>.Continuation
    private var sleepers: [(ContinuousClock.Instant, CheckedContinuation<Void, any Error>)] = []

    init() {
        (requests, requestContinuation) = AsyncStream.makeStream()
    }

    func sleep(for delay: Duration) async throws {
        requestContinuation.yield(delay)
        guard delay > .zero else { return }
        try await withCheckedThrowingContinuation { continuation in
            sleepers.append((now.advanced(by: delay), continuation))
        }
    }

    func advance(by duration: Duration) {
        now = now.advanced(by: duration)
        let ready = sleepers.filter { $0.0 <= now }
        sleepers.removeAll { $0.0 <= now }
        for (_, continuation) in ready {
            continuation.resume()
        }
    }

    func close() {
        for (_, continuation) in sleepers {
            continuation.resume(throwing: CancellationError())
        }
        sleepers.removeAll()
        requestContinuation.finish()
    }
}
