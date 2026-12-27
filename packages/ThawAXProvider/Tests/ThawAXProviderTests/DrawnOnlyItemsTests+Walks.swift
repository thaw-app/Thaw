//
//  DrawnOnlyItemsTests+Walks.swift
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

    @Test
    func `with several saved identities a named one wins, then the first in bar order`() {
        let order = [
            "alwaysHidden": ["com.example.named:Item-0", "com.example.first:One", "com.example.twin:Clip:1"],
            "hidden": ["com.example.named:Sync", "com.example.first:Two", "com.example.twin:Clip", "com.example.untitled:Item-1"],
            "visible": ["com.example.untitled:Item-0", "com.example.second:Clip:1", "com.example.lone:Lone"],
        ]
        #expect(DrawnOnlyItems.savedIdentityTitles(in: order) == [
            "com.example.named": "Sync",
            "com.example.first": "One",
            "com.example.twin": "Clip",
            "com.example.untitled": "Item-1",
            "com.example.lone": "Lone",
        ])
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
    func `an owner with two saved identities is one item under the first, not a third name`() throws {
        let saved = ["com.example.silent:\(savedTitle)", "com.example.silent:1"]
        let order: [MenuBarSectionName: [String]] = [.hidden: saved]
        let items = try resolvedItems(savedPass(order))
        #expect(items.map(\.uniqueIdentifier) == [saved[0]])
        let helperWalk = DrawnOnlyItems.confirmedItems(confirmed: [silentPID], read: [entry(silentPID, x: 1200)], pass: savedPass(order))
        #expect(helperWalk.map(\.identityTitle) == [savedTitle])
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
