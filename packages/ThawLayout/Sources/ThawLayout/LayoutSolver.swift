//
//  LayoutSolver.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

// MARK: - LayoutSolver

/// Snapshot-pure planners that decide which menu bar item moves are
/// needed to reach a desired layout given the currently observed state.
///
/// LayoutSolver answers the question: "given what's here right now,
/// what is the next move?" Every function is pure over its inputs.
/// Nothing inside calls Bridging or NSScreen; the orchestrator pre-
/// computes the observed state (section classification, hidden divider
/// bounds, item widths, etc.) and passes it in.
public nonisolated enum LayoutSolver {
    // MARK: - Result types

    /// A decision emitted by the leftmost-item relocation planner.
    ///
    /// Only describes which item should move and what kind of move it is.
    /// The orchestrator owns destination computation (which depends on
    /// instance state like newItemsPlacement) and state mutation
    /// (knownItemIdentifiers).
    public enum LeftmostMove: Equatable {
        /// The Thaw visible-control icon is sitting left of the hidden
        /// divider; restore it to the visible section.
        case thawIcon(MenuBarItem)
        /// A non-hideable system item (screen recording / mic / camera
        /// indicator) is left of the hidden divider; restore it to
        /// visible.
        case systemItem(MenuBarItem)
        /// A genuinely new hideable item is left of the hidden divider;
        /// relocate it to the user's new-items section and persist its
        /// identifier so future cache cycles do not treat it as "new"
        /// again.
        case newHideableItem(MenuBarItem, identifierToMark: String)
        /// No relocation is warranted on this pass.
        case noop(reason: NoopReason)
    }

    /// The result of the notch-overflow planner.
    public struct NotchOverflowResult: Equatable {
        /// UIDs of items that should overflow from visible to hidden.
        public let overflowUIDs: [String]
        /// The desiredFiltered sequence after the overflow has been applied
        /// (overflowed items repositioned into the hidden section).
        public let updatedDesiredFiltered: [String]
        /// Updated section assignments. Overflowed UIDs are remapped to
        /// "hidden". Keys are uniqueIdentifiers, values are persisted
        /// section keys ("visible"/"hidden"/"alwaysHidden").
        public let updatedSectionMap: [String: String]

        // MARK: Diagnostics

        // The planner is pure and nonisolated, and that purity is load-bearing
        // for its tests, so it reports facts instead of logging them. Callers log.

        /// Groups moved to hidden as one unit.
        public let groupsOverflowedWhole: [[String]]
        /// Groups wider than the entire budget, which can never fit. These
        /// overflow whole without cascading the rest of the section after them.
        public let oversizedGroups: [[String]]
        /// UIDs with no entry in uidWidths. They coerce to zero width, which
        /// silently deflates the budget, worth surfacing rather than guessing.
        public let missingWidthUIDs: [String]

        public init(
            overflowUIDs: [String],
            updatedDesiredFiltered: [String],
            updatedSectionMap: [String: String],
            groupsOverflowedWhole: [[String]] = [],
            oversizedGroups: [[String]] = [],
            missingWidthUIDs: [String] = []
        ) {
            self.overflowUIDs = overflowUIDs
            self.updatedDesiredFiltered = updatedDesiredFiltered
            self.updatedSectionMap = updatedSectionMap
            self.groupsOverflowedWhole = groupsOverflowedWhole
            self.oversizedGroups = oversizedGroups
            self.missingWidthUIDs = missingWidthUIDs
        }
    }

    /// The observation planLeftmostMove needs: hiddenBounds is the leftmost
    /// zone's right edge.
    public struct LeftmostObservation {
        public let hiddenBounds: CGRect

        public init(hiddenBounds: CGRect) {
            self.hiddenBounds = hiddenBounds
        }
    }

    /// Computes the new saved-section identifiers array for one section,
    /// preserving closed-app positions relative to their old neighbors.
    ///
    /// Appending closed apps to the end would destroy positional intent every
    /// time the user quits an app. Instead this starts from the items currently
    /// in the section (cache order), then walks the old saved order and splices
    /// each entry that is no longer present (a closed app) and is not a stale
    /// instance index in next to its old neighbours that are still present:
    /// before the closest present successor, else after the closest present
    /// predecessor, else at the end.
    ///
    /// Pure over its inputs.
    public static nonisolated func planSectionOrder(
        currentInSection: [String],
        oldSavedForSection: [String],
        allCurrentIdentifiers: Set<String>,
        allCurrentBaseIdentifiers: Set<String>,
        allCurrentNamespaces: Set<String> = []
    ) -> [String] {
        SavedSectionOrderMerge.merge(
            currentInSection: currentInSection,
            oldSavedForSection: oldSavedForSection
        ) { savedUID in
            // Present somewhere in the cache (other section): the item moved, do not re-preserve it here.
            if allCurrentIdentifiers.contains(savedUID) {
                return true
            }
            // Stale instance index: the app is back with a different :N suffix and the cache has its new uid.
            let base = savedUID.split(separator: ":", maxSplits: 2)
                .prefix(2).joined(separator: ":")
            if allCurrentBaseIdentifiers.contains(base) {
                return true
            }
            // Stale title-variant of a still-running app: items that vary their title mint a fresh identifier
            // on every change, and the live item is already in currentInSection, so drop the variant.
            // The namespace is the prefix up to the first ':' (a bundle id or reserved keyword never contains one).
            if !allCurrentNamespaces.isEmpty {
                let namespace = MenuBarItemTag.persistentIdentifierParts(savedUID)?.namespace ?? savedUID
                if !namespace.isEmpty, allCurrentNamespaces.contains(namespace) {
                    return true
                }
            }
            return false
        }
    }

    // MARK: - State flag gates

    /// Truth table for the saveSectionOrder gate: only persist when no
    /// in-flight orchestrator owns the menu bar state. Each input maps
    /// to a class-level flag whose individual semantics are documented
    /// in MenuBarItemManager's coordination block.
    ///
    /// Pure over its inputs so the gate can be characterized without
    /// instantiating MenuBarItemManager. Any future addition to the
    /// gate (new in-flight signal) should extend both this function
    /// and its tests.
    public static nonisolated func shouldPersistSavedOrder(
        isRestoringItemOrder: Bool,
        isResettingLayout: Bool,
        isInStartupSettling: Bool,
        isApplyingProfileLayout: Bool
    ) -> Bool {
        !isRestoringItemOrder &&
            !isResettingLayout &&
            !isInStartupSettling &&
            !isApplyingProfileLayout
    }
}
