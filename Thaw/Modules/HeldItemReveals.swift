//
//  HeldItemReveals.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Items other apps asked to keep shown with thaw://reveal-item?hold=true. An item hides when its last holder
/// lets go, and a module that quits lets go of everything, so a crash can't leave items stuck in view.
@MainActor
final class HeldItemReveals {
    /// The app's held reveals, for the paths that conceal an item on their
    /// own, such as a click from the Thaw Bar, and must leave a held one shown.
    private(set) static weak var current: HeldItemReveals?

    private let reveal: (String) -> Void
    private let conceal: (String) -> Void
    /// Hears each hold with its sender, for the Modules page's Recently list.
    private let noteHold: (_ identifier: String, _ sender: String) -> Void
    private var holders: [String: Set<String>] = [:]

    init(
        reveal: @escaping (String) -> Void,
        conceal: @escaping (String) -> Void,
        noteHold: @escaping (_ identifier: String, _ sender: String) -> Void = { AutomationLog.shared.noteHold(of: $0, by: $1) }
    ) {
        self.reveal = reveal
        self.conceal = conceal
        self.noteHold = noteHold
    }

    func isHeld(_ identifier: String) -> Bool {
        holders[identifier] != nil
    }

    /// Whether a path that conceals an item on its own may conceal this one.
    /// No holds at all, as before anything was held, never stand in the way.
    static func mayConceal(_ identifier: String, holds: HeldItemReveals?) -> Bool {
        holds?.isHeld(identifier) != true
    }

    /// Makes these the holds the other conceal paths respect.
    func makeCurrent() {
        Self.current = self
    }

    /// Shows the item on every hold, not only the first: a click or another
    /// reveal may have hidden it since, and a new hold should bring it back.
    func hold(_ identifier: String, for sender: String) {
        let isNew = holders[identifier, default: []].insert(sender).inserted
        reveal(identifier)
        // A sender asking again for an item it holds did nothing new.
        if isNew {
            noteHold(identifier, sender)
        }
    }

    func release(_ identifier: String, for sender: String) {
        guard var current = holders[identifier], current.remove(sender) != nil else { return }
        if current.isEmpty {
            holders[identifier] = nil
            conceal(identifier)
        } else {
            holders[identifier] = current
        }
    }

    /// Lets go of what release-item names for this sender: one item by item-id, or every item of the
    /// bundle, since the app's items may have changed since the hold. Returns the items let go of.
    /// Exactly one of the two must be given, so a URL with both can't release another app's item.
    @discardableResult
    func release(bundle: String?, itemID: String?, for sender: String) -> [String] {
        let bundle = bundle.flatMap { $0.isEmpty ? nil : $0 }
        let itemID = itemID.flatMap { $0.isEmpty ? nil : $0 }
        let named: [String] = switch (bundle, itemID) {
        case let (nil, itemID?):
            [MenuBarItemTag.canonicalPersistentIdentifier(itemID)]
        case let (bundle?, nil):
            holders.keys.filter { $0.hasPrefix("\(bundle):") }.sorted()
        default:
            []
        }
        let held = named.filter { holders[$0]?.contains(sender) == true }
        for identifier in held {
            release(identifier, for: sender)
        }
        return held
    }

    /// Lets go of every item one sender held, as when the sender quits.
    func releaseAll(for sender: String) {
        for identifier in holders.keys.sorted() where holders[identifier]?.contains(sender) == true {
            release(identifier, for: sender)
        }
    }
}

@MainActor
extension MenuBarSectionControlling {
    /// Conceals a temporarily revealed item now, unless a module holds it
    /// shown with thaw://reveal-item?hold=true.
    func concealTemporarilyRevealedItemUnlessHeld(_ identifier: String, holds: HeldItemReveals? = .current, ledger: SharedSwitchReveals = .shared) {
        handBackReveal(of: identifier, holds: holds, ledger: ledger, conceal: concealTemporarilyRevealedItem)
    }

    /// Schedules the re-concealment of a temporarily revealed item, unless a
    /// module holds it shown.
    func scheduleTemporaryItemConcealUnlessHeld(_ identifier: String, holds: HeldItemReveals? = .current, ledger: SharedSwitchReveals = .shared) {
        handBackReveal(of: identifier, holds: holds, ledger: ledger, conceal: scheduleTemporaryItemConceal)
    }

    /// Conceals an item nobody holds any more, with every reveal the hold kept shown.
    func concealReleasedItem(_ identifier: String, ledger: SharedSwitchReveals = .shared) {
        for companions in ledger.takeKeptForHold(identifier) {
            for revealed in [identifier] + companions {
                concealTemporarilyRevealedItem(revealed)
            }
        }
    }

    /// The kit counts reveals, so one that a hold keeps from being handed back now is owed at the release.
    private func handBackReveal(of identifier: String, holds: HeldItemReveals?, ledger: SharedSwitchReveals, conceal: (String) -> Void) {
        let companions = ledger.handBack(for: identifier)
        guard HeldItemReveals.mayConceal(identifier, holds: holds) else {
            ledger.keepForHold(identifier, companions: companions)
            return
        }
        conceal(identifier)
        for companion in companions {
            if HeldItemReveals.mayConceal(companion, holds: holds) {
                conceal(companion)
            } else {
                ledger.keepForHold(companion, companions: [])
            }
        }
    }
}
