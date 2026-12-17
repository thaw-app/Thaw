//
//  DrawnOnlyItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit
import Testing
import ThawAXCore
@testable import ThawAXProvider

@MainActor
struct DrawnOnlyItemsTests {
    typealias RawItem = MenuBarItemAXProvider.RawItem

    private let silentPID: pid_t = 40
    private let app = DrawnOnlyItems.App(bundleID: "com.example.silent", localizedName: "Silent")
    private let silentFrame = CGRect(x: 1200, y: 0, width: 30, height: 30)

    private func entry(_ pid: pid_t, x: CGFloat, width: CGFloat = 30) -> MenuBarAgentWindow.Entry {
        MenuBarAgentWindow.Entry(ownerPID: pid, frame: CGRect(x: x, y: 0, width: width, height: 30))
    }

    private func overflowEntry(x: CGFloat, width: CGFloat = 18) -> MenuBarAgentWindow.Entry {
        MenuBarAgentWindow.Entry(ownerPID: 678, frame: CGRect(x: x, y: 1, width: width, height: 30), isOverflowIndicator: true)
    }

    private func axItem(_ pid: pid_t, x: CGFloat, namespace: MenuBarItemTag.Namespace = .string("com.example.other")) -> RawItem {
        RawItem(namespace: namespace, identityTitle: "Item-0", displayTitle: "Item-0", bounds: CGRect(x: x, y: 4, width: 24, height: 22), ownerPID: pid)
    }

    private func select(
        _ entries: [MenuBarAgentWindow.Entry],
        answeredEmpty: Set<pid_t>,
        excluded: Set<pid_t> = [],
        apps: [pid_t: DrawnOnlyItems.App]? = nil,
        axItems: [RawItem] = []
    ) -> DrawnOnlyItems.Selection {
        DrawnOnlyItems.silentDrawnOwners(
            entries: entries,
            answeredEmpty: answeredEmpty,
            excluded: excluded,
            apps: apps ?? [silentPID: app],
            axItems: axItems
        )
    }

    // MARK: Selection

    @Test
    func `selects a drawn owner that answered empty this pass`() {
        let selection = select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID])
        #expect(selection.owners == [silentPID: entry(silentPID, x: 1200)])
        #expect(selection.multiEntryOwners.isEmpty)
    }

    @Test
    func `leaves out an owner that was not answered empty this pass`() {
        #expect(select([entry(silentPID, x: 1200)], answeredEmpty: []).owners.isEmpty)
    }

    @Test
    func `leaves out excluded pids`() {
        #expect(select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID], excluded: [silentPID]).owners.isEmpty)
    }

    @Test
    func `leaves out owners that are not running or have no bundle id`() {
        #expect(select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID], apps: [:]).owners.isEmpty)
        let unnamed = [silentPID: DrawnOnlyItems.App(bundleID: nil, localizedName: "Silent")]
        #expect(select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID], apps: unnamed).owners.isEmpty)
    }

    @Test
    func `leaves out this app's and MenuBarAgent's namespaces`() {
        let agent = [silentPID: DrawnOnlyItems.App(bundleID: SharedConstants.menuBarHostingBundleID, localizedName: nil)]
        #expect(select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID], apps: agent).owners.isEmpty)
        let own = [silentPID: DrawnOnlyItems.App(bundleID: ThawMenuBarIdentity.bundleIdentifier, localizedName: nil)]
        #expect(select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID], apps: own).owners.isEmpty)
    }

    @Test
    func `leaves out an entry an AX item of this pass already covers`() {
        let covered = select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID], axItems: [axItem(7, x: 1203)])
        #expect(covered.owners.isEmpty)
        let neighbour = select([entry(silentPID, x: 1200)], answeredEmpty: [silentPID], axItems: [axItem(7, x: 1222)])
        #expect(neighbour.owners.keys.sorted() == [silentPID])
    }

    @Test
    func `keeps an entry folded behind native overflow even when another AX item overlaps it`() {
        let overflow = overflowEntry(x: 971, width: 18)
        let folded = entry(silentPID, x: 904, width: 84)
        let pill = RawItem(
            namespace: .menuBarAgent,
            identityTitle: "live-activity-pill",
            displayTitle: "pill",
            bounds: CGRect(x: 905.5, y: 4.5, width: 50.5, height: 24),
            ownerPID: 678
        )
        let selection = select([folded, overflow], answeredEmpty: [silentPID], axItems: [pill])
        #expect(selection.owners == [silentPID: folded])
        #expect(selection.foldedBehindOverflow == [silentPID])

        let narrowFolded = entry(silentPID, x: 980, width: 8)
        let coveringAX = axItem(7, x: 972).withBounds(CGRect(x: 972, y: 4, width: 24, height: 22))
        let narrowSelection = select([narrowFolded, overflow], answeredEmpty: [silentPID], axItems: [coveringAX])
        #expect(narrowSelection.owners == [silentPID: narrowFolded])
        #expect(narrowSelection.foldedBehindOverflow == [silentPID])
    }

    @Test
    func `confirms an entry folded behind native overflow immediately on a settled read`() throws {
        let overflow = overflowEntry(x: 971, width: 18)
        let folded = entry(silentPID, x: 904, width: 84)
        let pill = RawItem(
            namespace: .menuBarAgent,
            identityTitle: "live-activity-pill",
            displayTitle: "pill",
            bounds: CGRect(x: 905.5, y: 4.5, width: 50.5, height: 24),
            ownerPID: 678
        )
        let overflowPass = DrawnOnlyItems.Pass(
            apps: [silentPID: app],
            excluded: [],
            axItems: [axItem(7, x: 1184), pill],
            ceiling: 40
        )
        let ledger = DrawnOnlyOwnerLedger()
        let now = ContinuousClock.now
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID],
            read: [folded, overflow],
            pass: overflowPass,
            ledger: ledger,
            now: now
        )
        let expected = try #require(DrawnOnlyItems.rawItem(
            ownerPID: silentPID,
            app: app,
            frame: CGRect(x: 904, y: 4, width: 84, height: 22),
            isFoldedBehindNativeOverflow: true
        ))
        #expect(resolution.answers == [silentPID: .record([expected])])
        #expect(expected.isFoldedBehindNativeOverflow)
        #expect(MenuBarItemAXProvider.assemble([expected]).first?.isFoldedBehindNativeOverflow == true)

        // Folded synthetic origins must not deduplicate an unrelated MenuBarAgent item sharing the same origin,
        // while non-folded direct items still deduplicate true MenuBarAgent re-vends.
        let agentAtSameOrigin = RawItem(
            namespace: .menuBarAgent,
            identityTitle: "live-activity-pill",
            displayTitle: "pill",
            bounds: CGRect(x: 904, y: 4, width: 50.5, height: 24),
            ownerPID: 678
        )
        let assembledFolded = MenuBarItemAXProvider.assemble([expected, agentAtSameOrigin])
        #expect(assembledFolded.count == 2)

        let directCopy = RawItem(
            namespace: expected.namespace,
            identityTitle: expected.identityTitle,
            displayTitle: expected.displayTitle,
            bounds: CGRect(x: 904, y: 4, width: 84, height: 22),
            ownerPID: silentPID
        )
        let assembledDirect = MenuBarItemAXProvider.assemble([directCopy, agentAtSameOrigin])
        #expect(assembledDirect.count == 1)
        #expect(resolution.newlyConfirmed == [silentPID])
        #expect(ledger.confirmedOwners(now: now) == [silentPID])
        #expect(ledger.confirmedSnapshot(now: now) == .init(matured: [], immediateOnly: [silentPID]))
        #expect(DrawnOnlyItems.confirmedItems(
            confirmed: [],
            immediateOnly: [silentPID],
            read: [folded, overflow],
            pass: overflowPass
        ) == [expected])
        // Helper sees unfolding before the next in-process pass: immediate-only owner is not synthesized.
        let unfolded = entry(silentPID, x: 1101, width: 84)
        #expect(DrawnOnlyItems.confirmedItems(
            confirmed: [],
            immediateOnly: [silentPID],
            read: [unfolded, overflow],
            pass: overflowPass
        ).isEmpty)
    }

    @Test
    func `unfolding removes immediate eligibility without backdating real silence or repeating confirmation logs`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now

        // Folded at t=0: confirmed immediately, real silentSince stays at t=0.
        let foldedAt0 = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [silentPID], now: start)
        #expect(foldedAt0 == .init(confirmed: [silentPID], newlyConfirmed: [silentPID]))

        // Unfolded at t=0.2s while still silent: waits for genuine 2s threshold.
        let unfoldedEarly = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [], now: start + .milliseconds(200))
        #expect(unfoldedEarly == .init(confirmed: [], newlyConfirmed: []))
        #expect(ledger.confirmedOwners(now: start + .milliseconds(200)).isEmpty)

        // Refolded at t=0.5s: confirmed again without repeating newlyConfirmed.
        let refolded = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [silentPID], now: start + .milliseconds(500))
        #expect(refolded == .init(confirmed: [silentPID], newlyConfirmed: []))

        // Partial walk that did not ask silentPID preserves its state.
        _ = ledger.confirm(silent: [], answered: [], running: [silentPID], immediatelyConfirmed: [], now: start + .milliseconds(600))
        #expect(ledger.confirmedSnapshot(now: start + .milliseconds(600)) == .init(matured: [], immediateOnly: [silentPID]))

        // Unfolded at t=2.0s: genuine elapsed silence matures, still without repeating newlyConfirmed.
        let matured = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [], now: start + .seconds(2))
        #expect(matured == .init(confirmed: [silentPID], newlyConfirmed: []))
        #expect(ledger.confirmedSnapshot(now: start + .seconds(2)) == .init(matured: [silentPID], immediateOnly: []))

        // Answering via AX (including when pending is empty) clears eligibility and logging history.
        _ = ledger.confirm(silent: [], answered: [silentPID], running: [silentPID], now: start + .seconds(3))
        #expect(ledger.owners.isEmpty)
        #expect(ledger.confirmedOwners(now: start + .seconds(3)).isEmpty)
        let afterReturn = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [silentPID], now: start + .seconds(4))
        #expect(afterReturn == .init(confirmed: [silentPID], newlyConfirmed: [silentPID]))

        // Process termination also clears eligibility and logging history.
        _ = ledger.confirm(silent: [], answered: [], running: [], now: start + .seconds(5))
        #expect(ledger.owners.isEmpty)
        #expect(ledger.confirmedOwners(now: start + .seconds(5)).isEmpty)
    }

    @Test
    func `ordinary confirmed owner stays confirmed across fold and unfold`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now
        _ = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start)
        let matured = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start + .seconds(2))
        #expect(matured == .init(confirmed: [silentPID], newlyConfirmed: [silentPID]))
        let folded = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [silentPID], now: start + .seconds(3))
        #expect(folded == .init(confirmed: [silentPID], newlyConfirmed: []))
        let unfolded = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [], now: start + .milliseconds(3200))
        #expect(unfolded == .init(confirmed: [silentPID], newlyConfirmed: []))
    }

    @Test
    func `still leaves out a covered non-folded entry seated beside native overflow`() {
        let overflow = overflowEntry(x: 971, width: 18)
        let seated = entry(silentPID, x: 1101, width: 30)
        let coveringAX = axItem(7, x: 1103)
        #expect(select([seated, overflow], answeredEmpty: [silentPID], axItems: [coveringAX]).owners.isEmpty)
    }

    @Test
    func `skips an owner with more than one drawn entry`() {
        let selection = select([entry(silentPID, x: 1100), entry(silentPID, x: 1200)], answeredEmpty: [silentPID])
        #expect(selection.owners.isEmpty)
        #expect(selection.multiEntryOwners == [silentPID])
    }

    // MARK: Identity

    @Test
    func `gives the identity an untitled AX child of the same app gets`() throws {
        let synthesized = try #require(DrawnOnlyItems.rawItem(ownerPID: silentPID, app: app, frame: silentFrame))
        let untitled = try #require(MenuBarItemAXProvider.rawItem(
            namespace: .string("com.example.silent"),
            labels: AXItemLabels(),
            fallbackIndex: 0,
            bounds: silentFrame,
            ownerPID: silentPID
        ).item)
        let fromDrawn = try #require(MenuBarItemAXProvider.assemble([synthesized]).first)
        let fromAX = try #require(MenuBarItemAXProvider.assemble([untitled]).first)
        #expect(fromDrawn.tag == fromAX.tag)
        #expect(fromDrawn.windowID == fromAX.windowID)
        #expect(fromDrawn.tag.title == "Item-0")
        #expect(fromDrawn.title == "Silent")
        #expect(fromDrawn.windowID == PositionStoreItemSource.syntheticWindowID(
            namespace: .string("com.example.silent"), title: "Item-0", instanceIndex: 0
        ))
    }

    // MARK: Frame

    @Test
    func `takes the vertical band from the median of this pass's own items`() {
        let items = [
            axItem(1, x: 100),
            axItem(2, x: 140),
            RawItem(namespace: .string("a"), identityTitle: "x", displayTitle: "x", bounds: CGRect(x: 180, y: 6, width: 24, height: 18), ownerPID: 3),
            axItem(4, x: 220, namespace: .menuBarAgent).withBounds(CGRect(x: 220, y: 0, width: 30, height: 30)),
        ]
        let band = DrawnOnlyItems.band(of: items, around: silentFrame, screens: [])
        #expect(band == DrawnOnlyItems.Band(minY: 4, height: 22))
        let frame = DrawnOnlyItems.normalizedFrame(entry: silentFrame, band: band, ceiling: 40)
        #expect(frame == CGRect(x: 1200, y: 4, width: 30, height: 22))
    }

    @Test
    func `has no band without items outside MenuBarAgent`() {
        #expect(DrawnOnlyItems.band(of: [axItem(4, x: 220, namespace: .menuBarAgent)], around: silentFrame, screens: []) == nil)
    }

    @Test
    func `takes the band only from items seated on the entry's bar`() {
        let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let parked = [axItem(1, x: 100), axItem(2, x: 140).withBounds(CGRect(x: 140, y: 1400, width: 24, height: 22)), axItem(3, x: 180).withBounds(CGRect(x: 180, y: 1400, width: 24, height: 22))]

        #expect(DrawnOnlyItems.band(of: parked, around: silentFrame, screens: [display]) == DrawnOnlyItems.Band(minY: 4, height: 22))
    }

    @Test
    func `takes the band from the entry's own display when displays are stacked`() {
        let main = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let lower = CGRect(x: 0, y: 1117, width: 1920, height: 1080)
        let peers = [axItem(1, x: 100), axItem(2, x: 140).withBounds(CGRect(x: 140, y: 1121, width: 24, height: 22))]
        let lowerEntry = CGRect(x: 1200, y: 1117, width: 30, height: 30)

        #expect(DrawnOnlyItems.band(of: peers, around: lowerEntry, screens: [main, lower]) == DrawnOnlyItems.Band(minY: 1121, height: 22))
        #expect(DrawnOnlyItems.band(of: [axItem(1, x: 100)], around: lowerEntry, screens: [main, lower]) == nil, "No seated peer on its bar: the entry keeps its own frame")
    }

    @Test
    func `without a band insets the entry to the ceiling`() {
        #expect(DrawnOnlyItems.normalizedFrame(entry: silentFrame, band: nil, ceiling: 40) == silentFrame)
        let tall = CGRect(x: 1200, y: 0, width: 30, height: 50)
        #expect(DrawnOnlyItems.normalizedFrame(entry: tall, band: nil, ceiling: 40) == CGRect(x: 1200, y: 5, width: 30, height: 40))
    }

    // MARK: Ledger

    @Test
    func `confirms an owner only after it stays drawn and silent for two seconds`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now
        let first = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start)
        #expect(first.confirmed.isEmpty)
        let early = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start + .seconds(1))
        #expect(early.confirmed.isEmpty)
        let late = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start + .seconds(2))
        #expect(late == DrawnOnlyOwnerLedger.Confirmation(confirmed: [silentPID], newlyConfirmed: [silentPID]))
        let again = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start + .seconds(3))
        #expect(again == DrawnOnlyOwnerLedger.Confirmation(confirmed: [silentPID], newlyConfirmed: []))
    }

    @Test
    func `an owner that publishes through AX starts over`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now
        _ = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start)
        _ = ledger.confirm(silent: [], answered: [silentPID], running: [silentPID], now: start + .seconds(1))
        #expect(ledger.owners.isEmpty)
        let back = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start + .seconds(2))
        #expect(back.confirmed.isEmpty)
    }

    @Test
    func `an owner that was not asked this pass keeps its place`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now
        _ = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start)
        _ = ledger.confirm(silent: [], answered: [], running: [silentPID], now: start + .seconds(1))
        let late = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start + .seconds(2))
        #expect(late.confirmed == [silentPID])
    }

    @Test
    func `an owner that quits is dropped`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now
        _ = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start)
        _ = ledger.confirm(silent: [], answered: [], running: [], now: start + .seconds(1))
        #expect(ledger.owners.isEmpty)
    }

    @Test
    func `reports each skipped owner once`() {
        let ledger = DrawnOnlyOwnerLedger()
        #expect(ledger.firstSkips(of: [silentPID]) == [silentPID])
        #expect(ledger.firstSkips(of: [silentPID]).isEmpty)
    }

    // MARK: Merge

    private var pass: DrawnOnlyItems.Pass {
        DrawnOnlyItems.Pass(apps: [silentPID: app], excluded: [], axItems: [axItem(7, x: 100)], ceiling: 40)
    }

    private func confirmedLedger(now: ContinuousClock.Instant) -> DrawnOnlyOwnerLedger {
        let ledger = DrawnOnlyOwnerLedger()
        _ = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: now - .seconds(3))
        return ledger
    }

    @Test
    func `a settled read replaces the empty answer of a confirmed owner`() throws {
        let now = ContinuousClock.now
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID], read: [entry(silentPID, x: 1200)], pass: pass, ledger: confirmedLedger(now: now), now: now
        )
        let item = try #require(DrawnOnlyItems.rawItem(ownerPID: silentPID, app: app, frame: CGRect(x: 1200, y: 4, width: 30, height: 22)))
        #expect(resolution.answers == [silentPID: .record([item])])
        #expect(resolution.newlyConfirmed == [silentPID])
    }

    @Test
    func `an owner not yet confirmed records its empty answer`() {
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID], read: [entry(silentPID, x: 1200)], pass: pass, ledger: DrawnOnlyOwnerLedger()
        )
        #expect(resolution.answers == [silentPID: .record([])])
    }

    @Test
    func `a read taken mid-change keeps the prior answer`() {
        let now = ContinuousClock.now
        let ledger = confirmedLedger(now: now)
        let resolution = DrawnOnlyItems.resolve(pending: [silentPID], read: nil, pass: pass, ledger: ledger, now: now)
        #expect(resolution.answers == [silentPID: .keepPrior])
        #expect(ledger.owners == [silentPID])
    }

    @Test
    func `a settled read without the owner records its empty answer`() {
        let now = ContinuousClock.now
        let ledger = confirmedLedger(now: now)
        let resolution = DrawnOnlyItems.resolve(pending: [silentPID], read: [entry(8, x: 900)], pass: pass, ledger: ledger, now: now)
        #expect(resolution.answers == [silentPID: .record([])])
        #expect(ledger.owners.isEmpty)
    }

    @Test
    func `a skipped owner with several entries records its empty answer`() {
        let now = ContinuousClock.now
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID],
            read: [entry(silentPID, x: 1100), entry(silentPID, x: 1200)],
            pass: pass,
            ledger: confirmedLedger(now: now),
            now: now
        )
        #expect(resolution.answers == [silentPID: .record([])])
        #expect(resolution.newlySkipped == [silentPID])
    }

    // MARK: Walk

    @Test
    func `the walk waits on drawn owners and on owners the ledger watches`() {
        let inventory = DrawnOnlyInventory()
        #expect(inventory.candidates(drawn: nil).isEmpty)
        #expect(inventory.candidates(drawn: [entry(silentPID, x: 1200), entry(8, x: 900)]) == [silentPID, 8])
    }

    @Test
    func `the walk keeps prior answers when the drawn read is mid-change`() {
        let inventory = DrawnOnlyInventory()
        let answers = inventory.answers(pending: [silentPID], answeredEmpty: [silentPID], read: nil, apps: [:], excluded: [], axItems: [])
        #expect(answers == [silentPID: .keepPrior])
    }

    @Test
    func `the walk records an empty answer for an owner that is not running`() {
        let inventory = DrawnOnlyInventory()
        let answers = inventory.answers(
            pending: [silentPID], answeredEmpty: [silentPID], read: [entry(silentPID, x: 1200)], apps: [:], excluded: [], axItems: []
        )
        #expect(answers == [silentPID: .record([])])
    }

    @Test
    func `the walk has nothing to record when no owner waited`() {
        let inventory = DrawnOnlyInventory()
        #expect(inventory.answers(pending: [], answeredEmpty: [], read: [entry(silentPID, x: 1200)], apps: [:], excluded: [], axItems: []).isEmpty)
    }

    // MARK: Walks without empty answers

    @Test
    func `an inventory with no confirmed owner adds nothing to a helper walk`() {
        let inventory = DrawnOnlyInventory()
        #expect(!inventory.hasConfirmedOwners)
        #expect(inventory.confirmedItems(read: [entry(silentPID, x: 1200)], apps: [:], excluded: [], axItems: []).isEmpty)
        #expect(inventory.confirmedItems(read: nil, apps: [:], excluded: [], axItems: []).isEmpty)
    }

    @Test
    func `the ledger confirms an owner once it has been silent for the delay`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now
        _ = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: start)
        #expect(ledger.confirmedOwners(now: start + .seconds(1)).isEmpty)
        #expect(ledger.confirmedOwners(now: start + .seconds(2)) == [silentPID])
    }

    @Test
    func `a walk without empty answers adds the item of a confirmed owner it found nothing for`() throws {
        let items = DrawnOnlyItems.confirmedItems(confirmed: [silentPID], read: [entry(silentPID, x: 1200)], pass: pass)
        let item = try #require(items.first)
        #expect(items.count == 1)
        #expect(item.ownerPID == silentPID)
        #expect(item.bounds.minX == 1200)
    }

    @Test
    func `a walk without empty answers adds nothing for an owner it read items for`() {
        let walked = DrawnOnlyItems.Pass(
            apps: [silentPID: app], excluded: [], axItems: [axItem(silentPID, x: 600)], ceiling: 40
        )
        #expect(DrawnOnlyItems.confirmedItems(confirmed: [silentPID], read: [entry(silentPID, x: 1200)], pass: walked).isEmpty)
    }

    @Test
    func `a walk without empty answers adds nothing for unconfirmed, multi-entry or covered owners`() {
        #expect(DrawnOnlyItems.confirmedItems(confirmed: [], read: [entry(silentPID, x: 1200)], pass: pass).isEmpty)
        let twice = [entry(silentPID, x: 1200), entry(silentPID, x: 1240)]
        #expect(DrawnOnlyItems.confirmedItems(confirmed: [silentPID], read: twice, pass: pass).isEmpty)
        let covered = DrawnOnlyItems.Pass(apps: [silentPID: app], excluded: [], axItems: [axItem(7, x: 1203)], ceiling: 40)
        #expect(DrawnOnlyItems.confirmedItems(confirmed: [silentPID], read: [entry(silentPID, x: 1200)], pass: covered).isEmpty)
    }

    // MARK: Saved identity

    private let savedTitle = "Silent Sync"

    private func savedPass(_ order: [MenuBarSectionName: [String]]) -> DrawnOnlyItems.Pass {
        let raw = Dictionary(uniqueKeysWithValues: order.map { ($0.key.rawValue, $0.value) })
        return DrawnOnlyItems.Pass(
            apps: [silentPID: app], excluded: [], axItems: [axItem(7, x: 100)], ceiling: 40,
            savedTitles: DrawnOnlyItems.savedIdentityTitles(in: raw)
        )
    }

    private func resolvedItem(_ pass: DrawnOnlyItems.Pass) throws -> MenuBarItem {
        let now = ContinuousClock.now
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID], read: [entry(silentPID, x: 1200)], pass: pass, ledger: confirmedLedger(now: now), now: now
        )
        let recorded: [RawItem]? = if case let .record(items) = resolution.answers[silentPID] {
            items
        } else {
            nil
        }
        let items = try #require(recorded)
        return try #require(MenuBarItemAXProvider.assemble(items).first)
    }

    @Test
    func `the saved order gives each app its only saved identity`() {
        let order = [
            "hidden": ["com.example.silent:\(savedTitle)", "com.example.pair:One"],
            "visible": ["com.example.pair:Two", "com.example.lone:Item-0"],
            "alwaysHidden": ["com.example.twin:Clip", "com.example.twin:Clip:1", "com.example.second:Clip:1"],
        ]
        #expect(DrawnOnlyItems.savedIdentityTitles(in: order) == ["com.example.silent": savedTitle, "com.example.lone": "Item-0"])
    }

    @Test
    func `an owner with one saved identity gets it and keeps its saved Hidden section`() throws {
        let order: [MenuBarSectionName: [String]] = [.hidden: ["com.example.silent:\(savedTitle)"], .visible: ["com.example.other:Item-0"]]
        let item = try resolvedItem(savedPass(order))
        let titled = try #require(MenuBarItemAXProvider.rawItem(
            namespace: .string("com.example.silent"),
            labels: AXItemLabels(identifier: savedTitle),
            fallbackIndex: 0,
            bounds: CGRect(x: 1200, y: 4, width: 30, height: 22),
            ownerPID: silentPID
        ).item)
        let fromAX = try #require(MenuBarItemAXProvider.assemble([titled]).first)
        #expect(item.tag == fromAX.tag)
        #expect(item.windowID == fromAX.windowID)
        #expect(RuntimePreferenceKeys.naiveKey(for: item) == RuntimePreferenceKeys.naiveKey(for: fromAX))
        #expect(item.uniqueIdentifier == "com.example.silent:\(savedTitle)")
        #expect(item.title == "Silent")
        #expect(RuntimeSectionController.assignmentFromOrder(order)[item.uniqueIdentifier] == .hidden)
    }

    @Test
    func `a helper walk gives a confirmed owner its one saved identity`() throws {
        let items = DrawnOnlyItems.confirmedItems(
            confirmed: [silentPID], read: [entry(silentPID, x: 1200)], pass: savedPass([.hidden: ["com.example.silent:\(savedTitle)"]])
        )
        #expect(try #require(items.first).identityTitle == savedTitle)
    }

    @Test
    func `an owner with no saved identity stays Item-0`() throws {
        let item = try resolvedItem(savedPass([.hidden: ["com.example.other:Other"]]))
        #expect(item.tag.title == "Item-0")
        #expect(item.windowID == PositionStoreItemSource.syntheticWindowID(
            namespace: .string("com.example.silent"), title: "Item-0", instanceIndex: 0
        ))
    }

    @Test
    func `an owner with two saved identities stays Item-0`() throws {
        let item = try resolvedItem(savedPass([.hidden: ["com.example.silent:\(savedTitle)"], .visible: ["com.example.silent:Other"]]))
        #expect(item.tag.title == "Item-0")
    }

    @Test
    func `an owner with several drawn entries stays out even with one saved identity`() {
        let now = ContinuousClock.now
        let twice = [entry(silentPID, x: 1100), entry(silentPID, x: 1200)]
        let pass = savedPass([.hidden: ["com.example.silent:\(savedTitle)"]])
        let resolution = DrawnOnlyItems.resolve(pending: [silentPID], read: twice, pass: pass, ledger: confirmedLedger(now: now), now: now)
        #expect(resolution.answers == [silentPID: .record([])])
        #expect(DrawnOnlyItems.confirmedItems(confirmed: [silentPID], read: twice, pass: pass).isEmpty)
    }
}

private extension MenuBarItemAXProvider.RawItem {
    func withBounds(_ bounds: CGRect) -> Self {
        Self(namespace: namespace, identityTitle: identityTitle, displayTitle: displayTitle, bounds: bounds, ownerPID: ownerPID)
    }
}
