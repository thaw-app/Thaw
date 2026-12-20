//
//  LayoutSolver+Leftmost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

public extension LayoutSolver.LeftmostMove {
    enum NoopReason: Equatable {
        /// No movable items currently sit left of the hidden divider.
        case noLeftmostItems
        /// One or more hideable candidates have unresolved sourcePID;
        /// defer until the next cache cycle resolves them.
        case unresolvedSourcePID
        /// No hideable candidate passes the newness test (either the
        /// item has a saved section, has been seen before, or appears
        /// to be an identifier migration of an existing window).
        case noNewCandidate
        /// The chosen candidate is already in the configured new-items
        /// section; moving would be a no-op.
        case alreadyInTarget
        /// Every new candidate belongs to an owner whose Accessibility
        /// answer is still late, so its title may not be final yet.
        case ownerStillAnswering
    }
}

extension LayoutSolver {
    // MARK: - Leftmost relocation

    /// Computes the next leftmost-relocation decision.
    ///
    /// Walks the cascade implemented by relocateNewLeftmostItems:
    /// (1) Thaw visible-control icon recovery, (2) non-hideable system
    /// item recovery, (3) genuinely new hideable item placement under the
    /// user's new-items section. The fourth path is "no action" with a
    /// typed reason so tests can pin down which branch fired.
    ///
    /// Pure over its inputs. The orchestrator computes hiddenBounds, the
    /// cached hidden / always-hidden tag sets, and the set of position-store
    /// recoveries (all of which depend on live state) and passes them in. State
    /// mutation (knownItemIdentifiers, persistence) and execution (move()) stay
    /// with the orchestrator.
    public static nonisolated func planLeftmostMove(
        items: [MenuBarItem],
        observation: LeftmostObservation,
        savedSectionOrder: [String: [String]],
        knownItemIdentifiers: Set<String>,
        hiddenTags: Set<MenuBarItemTag>,
        alwaysHiddenTags: Set<MenuBarItemTag>,
        effectiveNewItemsSection: MenuBarSectionName,
        recoveredTags: Set<MenuBarItemTag> = [],
        lateOwners: Set<pid_t> = [],
        supportsLegacySectionHiding: Bool = true
    ) -> LeftmostMove {
        // Items sitting left of the hidden divider. This is a legacy reflow
        // planner, so use legacy movability rather than macOS 27's broader
        // layout-anchor policy. The Thaw icon is a control item but must always
        // be visible, so we admit it here.
        //
        // Position-store recoveries are excluded outright. They are reconstructed
        // from MenuBarAgent's layout preference rather than observed, so their
        // frame is inferred and their windowID is synthetic: there is nothing to
        // drag. Left in, every recovery reads as a brand new arrival and is
        // relocated into the new-items section, where the move silently fails
        // but the assignment persists, filling the hidden section with items
        // that were never on the bar.
        let leftmostItems = MenuBarItem.sortByLeadingEdge(
            items.filter {
                $0.bounds.maxX <= observation.hiddenBounds.minX &&
                    $0.tag.isMovableInLegacySectionLayout &&
                    (!$0.isControlItem || $0.tag.matchesVisibleControlItem) &&
                    !recoveredTags.contains($0.tag)
            }
        )

        guard !leftmostItems.isEmpty else {
            return .noop(reason: .noLeftmostItems)
        }

        // The two repairs under this gate recover protected items that fell
        // left of a real legacy section divider. macOS 27 uses
        // assignment-backed sections and its divider may be
        // zero-width/synthetic, so physical position relative to that marker
        // says nothing about visibility. Retrying these moves there creates a
        // recache loop and prevents fresh order publication.
        if supportsLegacySectionHiding, let recovery = legacyRecovery(in: leftmostItems) {
            return recovery
        }

        let hideableLeftmost = leftmostItems.filter(\.canBeHiddenInLegacySectionLayout)

        // Unresolved sourcePID short-circuit. Without sourcePID
        // resolution, third-party items hosted by Control Center fall
        // back to namespace com.apple.controlcenter, which prevents
        // matching against savedSectionOrder (real bundle IDs). The
        // next cache pass with resolved sourcePIDs will handle
        // relocation safely. Only those items wait; the others are still
        // judged on this pass.
        let resolvedLeftmost = hideableLeftmost.filter { $0.sourcePID != nil }
        if resolvedLeftmost.isEmpty, !hideableLeftmost.isEmpty {
            return .noop(reason: .unresolvedSourcePID)
        }

        let savedSectionForIdentifier = savedSections(from: savedSectionOrder)

        let isNew = { (item: MenuBarItem) -> Bool in
            let identifier = item.uniqueIdentifier

            // Items with a saved section belong to restoreItemsToSavedSections,
            // not to the new-item relocation path.
            let hasSavedSection = savedSectionForIdentifier[identifier] != nil
            guard !hasSavedSection else { return false }

            // Newness is identity-based: macOS 27 mints synthetic window IDs that
            // churn and get recycled, so a windowID match says nothing about seating.
            let isNewIdentity = !knownItemIdentifiers.contains(identifier)
            let notPlacedHidden = !hiddenTags.contains(item.tag) && !alwaysHiddenTags.contains(item.tag)
            return notPlacedHidden && isNewIdentity
        }

        // A late owner's titles can still be placeholders, so its new items wait
        // until it answers on time; the ledger bounds the wait.
        let isLate = { (item: MenuBarItem) -> Bool in
            lateOwners.contains(item.sourcePID ?? item.ownerPID)
        }

        let candidate = resolvedLeftmost.first { !isLate($0) && isNew($0) }
        guard let candidate else {
            if resolvedLeftmost.contains(where: { isLate($0) && isNew($0) }) {
                return .noop(reason: .ownerStillAnswering)
            }
            return .noop(reason: .noNewCandidate)
        }

        // "Already in target" check. Every live item classifies as visible at
        // the only call site, so a visible new-items section means the
        // candidate is already there.
        if effectiveNewItemsSection == .visible {
            return .noop(reason: .alreadyInTarget)
        }

        let identifierToMark = candidate.uniqueIdentifier
        return .newHideableItem(candidate, identifierToMark: identifierToMark)
    }

    /// Maps each saved identifier (canonical form) to the section it is saved in.
    private static nonisolated func savedSections(
        from savedSectionOrder: [String: [String]]
    ) -> [String: MenuBarSectionName] {
        var savedSectionForIdentifier = [String: MenuBarSectionName]()
        for (sectionKeyString, identifiers) in savedSectionOrder {
            guard let section = sectionName(forPersistedKey: sectionKeyString) else { continue }
            for identifier in identifiers {
                savedSectionForIdentifier[MenuBarItemTag.canonicalPersistentIdentifier(identifier)] = section
            }
        }
        return savedSectionForIdentifier
    }

    /// The two repairs that recover protected items which fell left of a real
    /// legacy section divider, or nil when neither applies.
    private static nonisolated func legacyRecovery(in leftmostItems: [MenuBarItem]) -> LeftmostMove? {
        if let thawIcon = leftmostItems.first(where: { $0.tag.matchesVisibleControlItem }) {
            return .thawIcon(thawIcon)
        }

        // Non-hideable system items are camera / mic / screen recording.
        // Excludes transient Control Center items (Live Activities,
        // iPhone Mirroring); those live deeply off-screen and cannot be
        // dragged successfully, so retrying every cache cycle would
        // burn the eventSemaphore for ~4 s per attempt.
        if let systemItem = leftmostItems.first(where: {
            !$0.canBeHiddenInLegacySectionLayout && !$0.isTransientControlCenterItem
        }) {
            return .systemItem(systemItem)
        }
        return nil
    }

    /// Maps a persisted section key string to its enum value. The persisted key
    /// is the enum's raw value, so this is MenuBarSectionName's own
    /// init?(rawValue:).
    private static nonisolated func sectionName(forPersistedKey key: String) -> MenuBarSectionName? {
        MenuBarSectionName(rawValue: key)
    }
}
