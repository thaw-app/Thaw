//
//  DrawnOnlyItemsTests+Ledger.swift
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
}
