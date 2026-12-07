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
    @Test("The pill moves with the first drawn icon positions on both reveal and hide", arguments: [false, true])
    func pillFollowsVisibleTransition(revealing: Bool) async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        let old = harness.snapshot(at: revealing ? 200 : 50)
        var new = harness.snapshot(at: revealing ? 50 : 200)
        new.inkLeadingX = new.itemLeadingX
        harness.initialSnapshot = old
        let ownerBounds = new.itemBounds.map { $0.insetBy(dx: -4, dy: 0) }
        let chevron = revealing ? CGRect.zero : CGRect(x: 180, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: ownerBounds, chevronFrame: chevron)
        var visible = old
        harness.readVisible = { visible }
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()

        harness.refresh.schedule(.visibilityChanged)
        let delays = [try #require(await sleeps.next()), try #require(await sleeps.next())]
        #expect(delays.sorted() == [.milliseconds(16), .milliseconds(750)])
        #expect(harness.publishedSnapshots.isEmpty, "A section request alone must not move the pill")
        #expect(harness.readCount == 0, "Owner geometry must not get ahead of what is drawn")

        visible = new
        harness.clock.advance(by: .milliseconds(16))
        #expect(await publications.next()?.itemBounds == new.itemBounds)
        #expect(harness.drawnSnapshot?.itemBounds == new.itemBounds)
        #expect(harness.readCount == 0, "No owner debounce may delay a drawn change")

        _ = try #require(await sleeps.next())
        harness.clock.advance(by: .milliseconds(734))
        let ownerSnapshot = try #require(await publications.next())
        #expect(ownerSnapshot.itemBounds == ownerBounds)
        #expect(ownerSnapshot.chevronFrame == chevron)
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
        _ = try #require(await completions.next())
        #expect(harness.publishedSnapshots.isEmpty)

        visible = new
        harness.refresh.schedule(.immediate)
        _ = try #require(await completions.next())
        #expect(harness.drawnSnapshot?.itemBounds == new.itemBounds)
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
        try #require(await sleeps.next() == .milliseconds(50))
        #expect(harness.drawnSnapshot?.itemBounds == narrow.itemBounds)

        let chevron = CGRect(x: 180, y: 0, width: 16, height: 30)
        harness.value = .init(itemBounds: narrow.itemBounds, chevronFrame: chevron)
        harness.clock.advance(by: .milliseconds(50))
        #expect(await publications.next()?.chevronFrame == chevron)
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
        let movedAt = harness.clock.now
        _ = try #require(await completions.next())
        #expect(harness.drawnSnapshot?.itemBounds == narrow.itemBounds)
        #expect(await sleeps.next() == .milliseconds(16))

        harness.value = narrow
        harness.clock.advance(by: .milliseconds(734))
        _ = try #require(await completions.next())
        visible = wide
        harness.readOperation = { stale }
        harness.refresh.schedule(.immediate)
        _ = try #require(await completions.next())
        #expect(harness.readRequirements.last.flatMap(\.self) == movedAt)
        #expect(harness.drawnSnapshot?.itemBounds == narrow.itemBounds)
    }

    @Test("If the drawn bar cannot be read, settled owner bounds still paint the pill")
    func unavailableDrawnBarUsesSettledOwner() async throws {
        let harness = GeometryRefreshHarness()
        defer { harness.close() }
        var publications = harness.publications.makeAsyncIterator()
        var sleeps = harness.clock.requests.makeAsyncIterator()
        harness.refresh.schedule(.visibilityChanged)
        _ = try #require(await sleeps.next())
        _ = try #require(await sleeps.next())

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
        let gate = GeometryReadGate()
        defer { gate.resume(nil) }
        var entered = gate.started.makeAsyncIterator()
        var sleeps = harness.clock.requests.makeAsyncIterator()
        var publications = harness.publications.makeAsyncIterator()
        harness.readOperation = {
            if harness.readCount == 1 {
                return await gate.read()
            }
            return harness.value
        }

        harness.refresh.schedule(.immediate)
        _ = try #require(await entered.next())
        _ = try #require(await sleeps.next())
        harness.refresh.schedule(.immediate)
        _ = try #require(await sleeps.next())
        gate.resume(MenuBarGeometryRefresh.Snapshot(itemBounds: [], chevronFrame: .zero))
        _ = try #require(await publications.next())

        #expect(harness.readCount == 2)
        #expect(harness.publishedSnapshots.count == 1)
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

@MainActor
private final class GeometryRefreshHarness {
    let clock = GeometryRefreshClock()
    var value = MenuBarGeometryRefresh.Snapshot(
        itemBounds: [CGRect(x: 100, y: 0, width: 24, height: 30)],
        chevronFrame: .zero
    )
    var readCount = 0
    var readRequirements: [ContinuousClock.Instant?] = []
    var isPending = false
    var pendingChanges: [Bool] = []
    var publishedSnapshots: [MenuBarGeometryRefresh.Snapshot] = []
    private(set) var drawnSnapshot: MenuBarGeometryRefresh.Snapshot?
    var readOperation: (() async -> MenuBarGeometryRefresh.Snapshot?)?
    var initialSnapshot: MenuBarGeometryRefresh.Snapshot?
    var readVisible: (@MainActor () async -> MenuBarGeometryRefresh.Snapshot?)?
    let publications: AsyncStream<MenuBarGeometryRefresh.Snapshot>
    private let publishContinuation: AsyncStream<MenuBarGeometryRefresh.Snapshot>.Continuation
    let completions: AsyncStream<Void>
    private let completionContinuation: AsyncStream<Void>.Continuation

    init() {
        (publications, publishContinuation) = AsyncStream.makeStream()
        (completions, completionContinuation) = AsyncStream.makeStream()
    }

    func snapshot(at x: CGFloat) -> MenuBarGeometryRefresh.Snapshot {
        .init(itemBounds: [CGRect(x: x, y: 0, width: 240 - x, height: 30)], chevronFrame: .zero, readAt: clock.now)
    }

    lazy var refresh = MenuBarGeometryRefresh(
        read: { [weak self] minimumReadTime in
            guard let self else { return nil }
            readCount += 1
            readRequirements.append(minimumReadTime)
            value.readAt = clock.now
            if let readOperation {
                return await readOperation()
            }
            return value
        },
        readVisible: { [weak self] in await self?.readVisible?() },
        currentItemLeadingX: { [weak self] in
            (self?.publishedSnapshots.last ?? self?.initialSnapshot)?.itemLeadingX
        },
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
        },
        now: { [clock] in clock.now },
        sleep: { [clock] in try await clock.sleep(for: $0) }
    )

    func close() {
        refresh.cancel()
        readOperation = nil
        readVisible = nil
        clock.close()
        publishContinuation.finish()
        completionContinuation.finish()
    }
}

@MainActor
private final class GeometryReadGate {
    let started: AsyncStream<Void>
    private let startedContinuation: AsyncStream<Void>.Continuation
    private var continuation: CheckedContinuation<MenuBarGeometryRefresh.Snapshot?, Never>?

    init() {
        (started, startedContinuation) = AsyncStream.makeStream()
    }

    func read() async -> MenuBarGeometryRefresh.Snapshot? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            startedContinuation.yield()
        }
    }

    func resume(_ snapshot: MenuBarGeometryRefresh.Snapshot?) {
        continuation?.resume(returning: snapshot)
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
