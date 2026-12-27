//
//  DrawnOnlyItemsTests+Selection.swift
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

extension DrawnOnlyItemsTests {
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

    /// A silent owner whose entry sits under the native overflow indicator, read once on a settled pass.
    struct FoldedFixture {
        let overflow: MenuBarAgentWindow.Entry
        let folded: MenuBarAgentWindow.Entry
        let pass: DrawnOnlyItems.Pass
        let resolution: DrawnOnlyItems.Resolution
        let ledger: DrawnOnlyOwnerLedger
        let now: ContinuousClock.Instant
        let expected: RawItem
    }

    func foldedFixture() throws -> FoldedFixture {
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
        return FoldedFixture(
            overflow: overflow,
            folded: folded,
            pass: overflowPass,
            resolution: resolution,
            ledger: ledger,
            now: now,
            expected: expected
        )
    }

    @Test
    func `confirms an entry folded behind native overflow immediately on a settled read`() throws {
        let fixture = try foldedFixture()
        let (resolution, ledger, now, expected) = (fixture.resolution, fixture.ledger, fixture.now, fixture.expected)
        #expect(resolution.answers == [silentPID: .record([expected])])
        #expect(expected.isFoldedBehindNativeOverflow)
        #expect(resolution.newlyConfirmed == [silentPID])
        #expect(ledger.confirmedOwners(now: now) == [silentPID])
        #expect(ledger.confirmedSnapshot(now: now) == .init(matured: [], immediateOnly: [silentPID]))
        #expect(DrawnOnlyItems.confirmedItems(
            confirmed: [],
            immediateOnly: [silentPID],
            read: [fixture.folded, fixture.overflow],
            pass: fixture.pass
        ) == [expected])
    }

    @Test
    func `a folded synthetic origin does not deduplicate an unrelated MenuBarAgent item at the same origin`() throws {
        // Folded synthetic origins must not deduplicate an unrelated MenuBarAgent item sharing the same origin,
        // while non-folded direct items still deduplicate true MenuBarAgent re-vends.
        let expected = try foldedFixture().expected
        let agentAtSameOrigin = RawItem(
            namespace: .menuBarAgent,
            identityTitle: "live-activity-pill",
            displayTitle: "pill",
            bounds: CGRect(x: 904, y: 4, width: 50.5, height: 24),
            ownerPID: 678
        )
        let assembledFolded = MenuBarItemAXProvider.assemble([expected, agentAtSameOrigin])
        #expect(assembledFolded.count == 2)
        #expect(assembledFolded.first { $0.ownerPID == silentPID }?.isFoldedBehindNativeOverflow == true)
        #expect(assembledFolded.first { $0.ownerPID == 678 }?.isFoldedBehindNativeOverflow == false)

        let directCopy = RawItem(
            namespace: expected.namespace,
            identityTitle: expected.identityTitle,
            displayTitle: expected.displayTitle,
            bounds: CGRect(x: 904, y: 4, width: 84, height: 22),
            ownerPID: silentPID
        )
        #expect(MenuBarItemAXProvider.assemble([directCopy, agentAtSameOrigin]).count == 1)
    }

    @Test
    func `an immediate-only owner is not synthesized once the helper sees it unfolded`() throws {
        // Helper sees unfolding before the next in-process pass: immediate-only owner is not synthesized.
        let fixture = try foldedFixture()
        let unfolded = entry(silentPID, x: 1101, width: 84)
        #expect(DrawnOnlyItems.confirmedItems(
            confirmed: [],
            immediateOnly: [silentPID],
            read: [unfolded, fixture.overflow],
            pass: fixture.pass
        ).isEmpty)
    }

    @Test
    func `unfolding removes immediate eligibility without backdating real silence or repeating confirmation logs`() {
        let ledger = DrawnOnlyOwnerLedger()
        let start = ContinuousClock.now

        let foldedAt0 = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [silentPID], now: start)
        #expect(foldedAt0 == .init(confirmed: [silentPID], newlyConfirmed: [silentPID]))

        let unfoldedEarly = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [], now: start + .milliseconds(200))
        #expect(unfoldedEarly == .init(confirmed: [], newlyConfirmed: []))
        #expect(ledger.confirmedOwners(now: start + .milliseconds(200)).isEmpty)

        let refolded = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [silentPID], now: start + .milliseconds(500))
        #expect(refolded == .init(confirmed: [silentPID], newlyConfirmed: []))

        _ = ledger.confirm(silent: [], answered: [], running: [silentPID], immediatelyConfirmed: [], now: start + .milliseconds(600))
        #expect(ledger.confirmedSnapshot(now: start + .milliseconds(600)) == .init(matured: [], immediateOnly: [silentPID]))

        let matured = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [], now: start + .seconds(2))
        #expect(matured == .init(confirmed: [silentPID], newlyConfirmed: []))
        #expect(ledger.confirmedSnapshot(now: start + .seconds(2)) == .init(matured: [silentPID], immediateOnly: []))

        _ = ledger.confirm(silent: [], answered: [silentPID], running: [silentPID], now: start + .seconds(3))
        #expect(ledger.owners.isEmpty)
        #expect(ledger.confirmedOwners(now: start + .seconds(3)).isEmpty)
        let afterReturn = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], immediatelyConfirmed: [silentPID], now: start + .seconds(4))
        #expect(afterReturn == .init(confirmed: [silentPID], newlyConfirmed: [silentPID]))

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
    func `never duplicates a folded owner already observed in AX across in-process and helper walks`() {
        let overflow = overflowEntry(x: 971, width: 18)
        let folded = entry(silentPID, x: 904, width: 84)
        let hostedAX = RawItem(
            namespace: .menuBarAgent,
            identityTitle: "Item-0",
            displayTitle: "Silent",
            bounds: CGRect(x: 904, y: 4, width: 84, height: 22),
            ownerPID: silentPID
        )
        let pass = DrawnOnlyItems.Pass(
            apps: [silentPID: app],
            excluded: [],
            axItems: [hostedAX],
            ceiling: 40
        )
        let ledger = DrawnOnlyOwnerLedger()
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID],
            read: [folded, overflow],
            pass: pass,
            ledger: ledger
        )
        #expect(resolution.answers == [silentPID: .record([])])
        let inProcessAssembled = MenuBarItemAXProvider.assemble(pass.axItems)
        #expect(inProcessAssembled.count == 1)

        let helperAdded = DrawnOnlyItems.confirmedItems(
            confirmed: [silentPID],
            immediateOnly: [silentPID],
            read: [folded, overflow],
            pass: pass
        )
        #expect(helperAdded.isEmpty)
        #expect(MenuBarItemAXProvider.assemble(pass.axItems + helperAdded).count == 1)
    }

    @Test
    func `mid-change nil read still clears owners that answered normally while keeping pending owners`() {
        let otherPID: pid_t = 41
        let otherApp = DrawnOnlyItems.App(bundleID: "com.example.other", localizedName: "Other")
        let now = ContinuousClock.now
        let ledger = DrawnOnlyOwnerLedger()
        _ = ledger.confirm(
            silent: [silentPID, otherPID],
            answered: [silentPID, otherPID],
            running: [silentPID, otherPID],
            now: now - .seconds(3)
        )
        let pass = DrawnOnlyItems.Pass(
            apps: [silentPID: app, otherPID: otherApp],
            excluded: [],
            axItems: [axItem(otherPID, x: 1100)],
            ceiling: 40
        )
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID],
            read: nil,
            pass: pass,
            ledger: ledger,
            now: now
        )
        #expect(resolution.answers == [silentPID: .keepPrior])
        #expect(ledger.owners == [silentPID])

        // Even when the observed owner is itself in pending (answered empty directly while MenuBarAgent
        // exposed its AX child), a nil read clears it from the ledger and records empty rather than keeping prior.
        let overlapResolution = DrawnOnlyItems.resolve(
            pending: [silentPID, otherPID],
            read: nil,
            pass: pass,
            ledger: ledger,
            now: now
        )
        #expect(overlapResolution.answers == [silentPID: .keepPrior, otherPID: .record([])])
        #expect(ledger.owners == [silentPID])
    }

    func savedFoldedPass() -> DrawnOnlyItems.Pass {
        let order: [MenuBarSectionName: [String]] = [.visible: ["com.example.silent:\(savedTitle)"]]
        let rawOrder = Dictionary(uniqueKeysWithValues: order.map { ($0.key.rawValue, $0.value) })
        return DrawnOnlyItems.Pass(
            apps: [silentPID: app],
            excluded: [],
            axItems: [axItem(7, x: 1184)],
            ceiling: 40,
            savedTitles: DrawnOnlyItems.savedIdentityTitles(in: rawOrder)
        )
    }

    @Test
    func `folded owner keeps saved named identity immediately and clears folded provenance upon AX recovery`() throws {
        let overflow = overflowEntry(x: 971, width: 18)
        let folded = entry(silentPID, x: 904, width: 84)
        let foldedPass = savedFoldedPass()
        let ledger = DrawnOnlyOwnerLedger()
        let now = ContinuousClock.now
        let foldedResolution = DrawnOnlyItems.resolve(
            pending: [silentPID],
            read: [folded, overflow],
            pass: foldedPass,
            ledger: ledger,
            now: now
        )
        guard case let .record(foldedRaw) = foldedResolution.answers[silentPID] else {
            Issue.record("Expected synthesized folded item")
            return
        }
        let foldedItem = try #require(MenuBarItemAXProvider.assemble(foldedRaw).first)
        #expect(foldedItem.uniqueIdentifier == "com.example.silent:\(savedTitle)")
        #expect(foldedItem.isFoldedBehindNativeOverflow)

        let recoveredRaw = try #require(MenuBarItemAXProvider.rawItem(
            namespace: .string("com.example.silent"),
            labels: AXItemLabels(identifier: savedTitle),
            fallbackIndex: 0,
            bounds: CGRect(x: 1101, y: 4, width: 84, height: 22),
            ownerPID: silentPID
        ).item)
        let recoveredPass = DrawnOnlyItems.Pass(
            apps: [silentPID: app],
            excluded: [],
            axItems: [axItem(7, x: 1184), recoveredRaw],
            ceiling: 40,
            savedTitles: foldedPass.savedTitles
        )
        _ = DrawnOnlyItems.resolve(
            pending: [],
            read: [entry(silentPID, x: 1101, width: 84)],
            pass: recoveredPass,
            ledger: ledger,
            now: now + .milliseconds(300)
        )
        #expect(ledger.owners.isEmpty)
        let recoveredItem = try #require(MenuBarItemAXProvider.assemble([recoveredRaw]).first)
        #expect(recoveredItem.uniqueIdentifier == foldedItem.uniqueIdentifier)
        #expect(!recoveredItem.isFoldedBehindNativeOverflow)
    }

    @Test
    func `skips an owner with more than one drawn entry`() {
        let selection = select([entry(silentPID, x: 1100), entry(silentPID, x: 1200)], answeredEmpty: [silentPID])
        #expect(selection.owners.isEmpty)
        #expect(selection.multiEntryOwners == [silentPID])
    }
}
