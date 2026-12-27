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

    let silentPID: pid_t = 40
    let app = DrawnOnlyItems.App(bundleID: "com.example.silent", localizedName: "Silent")
    let silentFrame = CGRect(x: 1200, y: 0, width: 30, height: 30)

    func entry(_ pid: pid_t, x: CGFloat, width: CGFloat = 30) -> MenuBarAgentWindow.Entry {
        MenuBarAgentWindow.Entry(ownerPID: pid, frame: CGRect(x: x, y: 0, width: width, height: 30))
    }

    func overflowEntry(x: CGFloat, width: CGFloat = 18) -> MenuBarAgentWindow.Entry {
        MenuBarAgentWindow.Entry(ownerPID: 678, frame: CGRect(x: x, y: 1, width: width, height: 30), isOverflowIndicator: true)
    }

    func axItem(_ pid: pid_t, x: CGFloat, namespace: MenuBarItemTag.Namespace = .string("com.example.other")) -> RawItem {
        RawItem(namespace: namespace, identityTitle: "Item-0", displayTitle: "Item-0", bounds: CGRect(x: x, y: 4, width: 24, height: 22), ownerPID: pid)
    }

    func select(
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

    var pass: DrawnOnlyItems.Pass {
        DrawnOnlyItems.Pass(apps: [silentPID: app], excluded: [], axItems: [axItem(7, x: 100)], ceiling: 40)
    }

    func confirmedLedger(now: ContinuousClock.Instant) -> DrawnOnlyOwnerLedger {
        let ledger = DrawnOnlyOwnerLedger()
        _ = ledger.confirm(silent: [silentPID], answered: [silentPID], running: [silentPID], now: now - .seconds(3))
        return ledger
    }

    let savedTitle = "Silent Sync"

    func savedPass(_ order: [MenuBarSectionName: [String]]) -> DrawnOnlyItems.Pass {
        let raw = Dictionary(uniqueKeysWithValues: order.map { ($0.key.rawValue, $0.value) })
        return DrawnOnlyItems.Pass(
            apps: [silentPID: app],
            excluded: [],
            axItems: [axItem(7, x: 100)],
            ceiling: 40,
            savedTitles: DrawnOnlyItems.savedIdentityTitles(in: raw)
        )
    }

    func resolvedItems(_ pass: DrawnOnlyItems.Pass) throws -> [MenuBarItem] {
        let now = ContinuousClock.now
        let resolution = DrawnOnlyItems.resolve(
            pending: [silentPID],
            read: [entry(silentPID, x: 1200)],
            pass: pass,
            ledger: confirmedLedger(now: now),
            now: now
        )
        let recorded: [RawItem]? = if case let .record(items) = resolution.answers[silentPID] {
            items
        } else {
            nil
        }
        return try MenuBarItemAXProvider.assemble(#require(recorded))
    }

    func resolvedItem(_ pass: DrawnOnlyItems.Pass) throws -> MenuBarItem {
        try #require(resolvedItems(pass).first)
    }
}

extension MenuBarItemAXProvider.RawItem {
    func withBounds(_ bounds: CGRect) -> Self {
        Self(namespace: namespace, identityTitle: identityTitle, displayTitle: displayTitle, bounds: bounds, ownerPID: ownerPID)
    }
}
