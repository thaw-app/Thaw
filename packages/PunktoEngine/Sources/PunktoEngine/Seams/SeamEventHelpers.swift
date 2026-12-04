//
//  SeamEventHelpers.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import CoreGraphics
import MenuBarModel

// Seam: excerpts of Thaw's Items/Manager/MenuBarItemManager+EventHelpers.swift, verbatim, that store-write
// moves use. Event posting, barrier taps and MouseHelpers stay out (line ranges in VENDORED.md).
extension MenuBarItemManager {
    /// Something went wrong while driving a menu bar item with synthetic events.
    ///
    /// The cases split along one line that matters downstream: a few of them
    /// mean the item's owner was handed events and stayed silent, and the rest
    /// mean Thaw never got as far as asking. See indicatesUnresponsiveOwner.
    enum EventError: CustomStringConvertible, LocalizedError {
        /// Nothing more specific is known.
        case cannotComplete
        /// No event source could be obtained to post through.
        case invalidEventSource
        /// The pointer's location could not be read.
        case missingMouseLocation
        /// Core Graphics refused to build one of the events.
        case eventCreationFailure(MenuBarItem)
        /// The owner never acknowledged an event within the allotted time.
        case eventOperationTimeout(MenuBarItem)
        /// The item is one the window server will not let Thaw rearrange.
        ///
        /// Carries why when the refusal came from an orderability check;
        /// nil where the error is raised on a path that has no reason in
        /// hand. See MenuBarItem.orderabilityRefusal(experimentalSystemItemHiding:).
        case itemNotMovable(MenuBarItem, MenuBarItem.OrderabilityRefusal?)
        /// The item took longer to react than the caller was willing to wait.
        case itemResponseTimeout(MenuBarItem)
        /// The item's on-screen rectangle could not be resolved.
        case missingItemBounds(MenuBarItem)
        /// Every anchor the move was planned against, the primary one and the
        /// alternates recorded beside it at drop time, disappeared between
        /// planning and execution. The bar moved under us; nothing has been
        /// learned about the item itself, so this case is deliberately
        /// environmental and catch sites must not write a persisted verdict
        /// from it.
        case destinationAnchorLost(MenuBarItem)

        /// Everything a case has to be able to say about itself: a token for
        /// logs, a sentence for the user, the item it happened to, and, for
        /// the one case that subdivides, which refusal it was.
        ///
        /// Answering all of these from one switch keeps them from drifting
        /// apart as cases come and go.
        private var report: (token: String, sentence: String, item: MenuBarItem?, reason: String?) {
            switch self {
            case .cannotComplete:
                return ("cannotComplete", "The operation did not run to completion", nil, nil)
            case .invalidEventSource:
                return ("invalidEventSource", "No usable event source", nil, nil)
            case .missingMouseLocation:
                return ("missingMouseLocation", "The pointer's location is unavailable", nil, nil)
            case let .eventCreationFailure(item):
                return ("eventCreationFailure", "No event could be built for “\(item.displayName)”", item, nil)
            case let .eventOperationTimeout(item):
                return ("eventOperationTimeout", "Posting events to “\(item.displayName)” ran out of time", item, nil)
            case let .itemNotMovable(item, refusal):
                let sentence = switch refusal {
                case .hiddenControlItem:
                    String(localized: "“\(item.displayName)” is one of Thaw’s own control items and cannot be moved")
                case .systemAnchored where item.tag.isPinnedControlCenterControl:
                    String(localized: "“\(item.displayName)” is a Control Center control, so macOS places it and Thaw cannot. Hold ⌘ and drag it in the menu bar to move it")
                case .systemAnchored:
                    String(localized: "“\(item.displayName)” is anchored by macOS and cannot be moved")
                case .requiresExperimentalHiding:
                    String(localized: "“\(item.displayName)” can’t be moved until “Allow hiding macOS system items” is turned on in Layout settings")
                case .notAgentManaged:
                    String(localized: "“\(item.displayName)” is placed by macOS itself and cannot be moved")
                case .nativeOverflowControl:
                    String(localized: "“\(item.displayName)” is macOS’s overflow arrow, not a menu bar item, and cannot be moved")
                case nil:
                    "“\(item.displayName)” cannot be moved"
                }
                return (
                    "itemNotMovable",
                    sentence,
                    item,
                    refusal.map { String(describing: $0) }
                )
            case let .itemResponseTimeout(item):
                return ("itemResponseTimeout", "“\(item.displayName)” never answered", item, nil)
            case let .missingItemBounds(item):
                return ("missingItemBounds", "“\(item.displayName)” has no known bounds", item, nil)
            case let .destinationAnchorLost(item):
                return (
                    "destinationAnchorLost",
                    String(localized: "“\(item.displayName)” could not be placed. The items it was dropped beside have disappeared"),
                    item,
                    nil
                )
            }
        }

        var description: String {
            let form = report
            guard let item = form.item else {
                return "\(Self.self).\(form.token)"
            }
            // The refusal token stays part of this line so existing log-diffing
            // and saved searches on itemNotMovable keep matching; the reason
            // rides along instead of replacing it.
            let reason = form.reason.map { ", reason: \($0)" } ?? ""
            return "\(Self.self).\(form.token)(item: \(item.tag)\(reason))"
        }

        var errorDescription: String? {
            report.sentence
        }

        /// Whether this failure means the item's owner never acknowledged
        /// the events we posted.
        ///
        /// Only failures that are specifically about the owner staying
        /// silent count. cannotComplete is deliberately excluded: it is
        /// the catch-all, and attributing it to the owner would mark items
        /// over failures that had nothing to do with them.
        var indicatesUnresponsiveOwner: Bool {
            switch self {
            case .eventOperationTimeout, .itemResponseTimeout:
                true
            case .cannotComplete, .invalidEventSource, .missingMouseLocation,
                 .eventCreationFailure, .itemNotMovable, .missingItemBounds,
                 .destinationAnchorLost:
                false
            }
        }

        var recoverySuggestion: String? {
            guard case let .itemNotMovable(_, refusal) = self else {
                return "Try again. If this keeps happening, please file a bug report."
            }
            // Any other refusal means the system pinned the item, so a retry changes nothing. Settings can lift this one, but
            // the suggestion doesn't promise the move: the assertion path behind the gate is experimental.
            guard refusal == .requiresExperimentalHiding else { return nil }
            return String(localized: "Turning on “Allow hiding macOS system items” in Layout settings may let this item move; macOS may still refuse it.")
        }
    }

    /// Holds off until at least 25 ms have elapsed since the last move.
    ///
    /// Moves that land back-to-back race the window server's own bookkeeping,
    /// so a move arriving inside that gap waits out whatever is left of it. The
    /// first move of a session, and any move that is already late enough, waits
    /// for nothing.
    nonisolated func waitForMoveOperationBuffer() async throws {
        guard let lastMove = await moveActivity.lastInstant else {
            return
        }
        let remaining = max(.milliseconds(25) - lastMove.duration(to: .now), .zero)
        MenuBarItemManager.diagLog.debug("Holding \(remaining) before the next move operation")
        do {
            try await Task.sleep(for: remaining)
        } catch {
            throw EventError.cannotComplete
        }
    }

    // MARK: Item Geometry

    /// Returns the current bounds for the given item, from a fresh AX enumeration.
    ///
    /// macOS 27 status items carry synthetic window IDs, so a WindowServer
    /// geometry lookup always fails; the AX walk is the only source of truth
    /// for item frames on this OS.
    nonisolated func getCurrentBounds(for item: MenuBarItem) async throws -> CGRect {
        let refreshed = await MenuBarItem.getMenuBarItems(option: .onScreen)
        return try Self.currentBounds(for: item, among: refreshed)
    }

    static nonisolated func currentBounds(for item: MenuBarItem, among refreshed: [MenuBarItem]) throws -> CGRect {
        if let refreshedItem = refreshed.first(where: { $0.windowID == item.windowID && $0.tag == item.tag }) ??
            refreshed.first(where: { $0.tag.matchesIgnoringWindowID(item.tag) && !$0.isSystemClone && !$0.isNativeOverflowControl }) ??
            refreshed.first(where: { $0.tag.matchesIgnoringWindowID(item.tag) }) ??
            nearestSameOwnerMatch(for: item, in: refreshed)
        {
            return refreshedItem.bounds
        }
        throw EventError.missingItemBounds(item)
    }

    /// Re-resolves a live-updating item whose tag and window ID both change
    /// under us. Some apps rewrite their status-item title every second, and on
    /// macOS 27 the synthetic window ID derives from that title (see
    /// MenuBarItemTag), so a fresh enumeration matches neither.
    ///
    /// Position is the only stable signal: in the sub-second between
    /// enumeration and drag the item has not moved, so the same owner's item
    /// nearest the original X is the same logical item. Restricted to
    /// volatile-title third-party items; system items share one namespace and
    /// owning PID, so positional guessing would conflate them, and their stable
    /// titles already resolve through the title-based fallbacks.
    private static nonisolated func nearestSameOwnerMatch(
        for item: MenuBarItem,
        in refreshed: [MenuBarItem]
    ) -> MenuBarItem? {
        guard !item.tag.isNonConcealableSystemItem else { return nil }
        guard item.bounds.width > 0 else { return nil }
        let tolerance = max(item.bounds.width, 24)
        return refreshed
            .filter { $0.hasSameOwner(as: item) && !$0.isSystemClone && !$0.isNativeOverflowControl }
            .filter { abs($0.bounds.minX - item.bounds.minX) <= tolerance }
            .min { abs($0.bounds.minX - item.bounds.minX) < abs($1.bounds.minX - item.bounds.minX) }
    }

    // Excerpt end. The two input-pause waits below replace the MouseHelpers-based ones:
    // Punkto has no event taps, so it treats the user as never mid-gesture.
    nonisolated func waitForUserToPauseInput() async throws {}
    nonisolated func waitForUserToPauseInput(timeout _: Duration?) async -> Bool { true }
}

extension MenuBarItem {
    /// Seam: Thaw's displayName also resolves spacers, folders and stand-ins, all cut here.
    nonisolated var displayName: String { autoDetectedName }
}

// Seam: the Layout-reset, overflow and group parts of MenuBarItemManager+LayoutReset.swift are cut.
// These keep the call sites compiling and answer "nothing to do".
extension MenuBarItemManager {
    static func groupPolicySet(for _: [MenuBarItem], groupSet _: MenuBarItemGroupSet) -> MenuBarItemGroupPolicy.GroupSet {
        .empty
    }

    @discardableResult
    func rebalanceOverflowIfNeeded(
        items _: [MenuBarItem]? = nil,
        reason _: LayoutChangeReason,
        immediate _: Bool = false,
        aftermath _: RepairTurn.Aftermath? = nil,
        permit _: borrowing StoreWritePermit
    ) async -> Bool {
        false
    }

    func applySavedLayout(
        items _: [MenuBarItem],
        previousWindowIDs _: [CGWindowID],
        controlItems _: ControlItemPair,
        previousDisplayID _: CGDirectDisplayID? = nil,
        currentDisplayID _: CGDirectDisplayID? = nil
    ) async -> Bool {
        false
    }

    /// Verbatim: Thaw's answers 0 too.
    func restoreBlockedItemsToVisible() async -> Int {
        0
    }
}

// Seam: MenuBarItemManager+VisibleControlDiagnostics.swift only logs; it reads Thaw's ControlItem.
extension MenuBarItemManager {
    func recordVisibleControlObservation(items _: [MenuBarItem], displayID _: CGDirectDisplayID) {}
}
