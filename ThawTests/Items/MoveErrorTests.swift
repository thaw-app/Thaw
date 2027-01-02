//
//  MoveErrorTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// What a failed move tells the log and the user, and how a move finds its item again.
@Suite("Move errors")
struct MoveErrorTests {
    private typealias EventError = MenuBarItemManager.EventError

    private static let item = ItemsFixture.item("Weather", x: 900, windowID: 41)
    private static let refusals: [MenuBarItem.OrderabilityRefusal] = [
        .hiddenControlItem, .systemAnchored, .requiresExperimentalHiding, .notAgentManaged, .nativeOverflowControl,
    ]

    private static let itemErrors: [(error: EventError, token: String)] = [
        (.eventCreationFailure(item), "eventCreationFailure"),
        (.eventOperationTimeout(item), "eventOperationTimeout"),
        (.itemNotMovable(item, nil), "itemNotMovable"),
        (.itemResponseTimeout(item), "itemResponseTimeout"),
        (.missingItemBounds(item), "missingItemBounds"),
        (.destinationAnchorLost(item), "destinationAnchorLost"),
    ]

    @Test("An error about an item names it, to the user and in the log", arguments: itemErrors.indices)
    func itemErrorsNameTheItem(index: Int) throws {
        let (error, token) = Self.itemErrors[index]
        #expect(try #require(error.errorDescription).contains(Self.item.displayName))
        #expect(error.description == "EventError.\(token)(item: \(Self.item.tag))")
    }

    @Test("An error about no item still has a sentence and a name in the log")
    func errorsWithoutAnItem() throws {
        let errors: [(EventError, String)] = [
            (.cannotComplete, "cannotComplete"),
            (.invalidEventSource, "invalidEventSource"),
            (.missingMouseLocation, "missingMouseLocation"),
        ]
        for (error, token) in errors {
            #expect(try !#require(error.errorDescription).isEmpty)
            #expect(error.description == "EventError.\(token)")
            #expect(error.recoverySuggestion != nil)
        }
    }

    @Test("Each refusal explains itself in its own words, and the log says which one it was")
    func refusalsDiffer() throws {
        let sentences = try Self.refusals.map { refusal in
            let error = EventError.itemNotMovable(Self.item, refusal)
            #expect(error.description.hasSuffix(", reason: \(refusal))"))
            return try #require(error.errorDescription)
        }
        #expect(Set(sentences).count == Self.refusals.count)
        #expect(sentences.allSatisfy { $0.contains(Self.item.displayName) })
    }

    @Test("Only the refusal a setting can lift suggests a way out", arguments: refusals)
    func refusalSuggestion(refusal: MenuBarItem.OrderabilityRefusal) {
        let suggestion = EventError.itemNotMovable(Self.item, refusal).recoverySuggestion
        #expect((suggestion != nil) == (refusal == .requiresExperimentalHiding))
    }

    @Test("Only silence from the item's app counts against it")
    func unresponsiveOwner() {
        let blamed = Self.itemErrors.filter(\.error.indicatesUnresponsiveOwner).map(\.token)
        #expect(blamed == ["eventOperationTimeout", "itemResponseTimeout"])
    }

    // MARK: - Finding the item again

    private static func readout(_ title: String, x: CGFloat, windowID: CGWindowID, owner: pid_t = 700) -> MenuBarItem {
        ItemsFixture.item(
            title, tag: MenuBarItemTag(namespace: .string("com.example.stats"), title: title, windowID: windowID, instanceIndex: 0),
            x: x, y: 0, width: 30, height: 24, windowID: windowID, ownerPID: owner, sourcePID: owner
        )
    }

    @Test("An item whose title and window changed is the same app's nearest one")
    func renamedItemIsFoundByPlace() throws {
        let held = Self.readout("12%", x: 900, windowID: 41)
        let refreshed = [
            Self.readout("3 GB", x: 925, windowID: 51),
            Self.readout("13%", x: 902, windowID: 52),
            Self.readout("Other app", x: 900, windowID: 53, owner: 701),
        ]
        #expect(try MenuBarItemManager.currentItem(for: held, among: refreshed).windowID == 52)
        #expect(try MenuBarItemManager.currentBounds(for: held, among: refreshed).minX == 902)
    }

    @Test("An item that is gone, or whose app only has items elsewhere, has no bounds")
    func missingItemThrows() {
        let held = Self.readout("12%", x: 900, windowID: 41)
        #expect(throws: EventError.self) {
            try MenuBarItemManager.currentBounds(for: held, among: [Self.readout("13%", x: 1200, windowID: 52)])
        }
        #expect(throws: EventError.self) {
            try MenuBarItemManager.currentBounds(for: held, among: [])
        }
    }
}
