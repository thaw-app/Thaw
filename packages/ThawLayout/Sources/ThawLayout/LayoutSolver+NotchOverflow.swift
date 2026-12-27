//
//  LayoutSolver+NotchOverflow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

extension LayoutSolver {
    // MARK: - Notch overflow

    /// One indivisible candidate in the visible lane: a single ungrouped item,
    /// or a whole group that must move together.
    private struct OverflowUnit {
        /// Members in visible (left-to-right) order.
        let members: [String]
        /// Summed member width.
        let width: CGFloat
        /// True when any member is unmanaged. A group is one user-visible
        /// object, so requiring all members would let a mostly-saved group
        /// pin the profile tier and never overflow.
        let isUnmanaged: Bool

        var isGroup: Bool {
            members.count > 1
        }
    }

    /// Which visible items overflow, and what the planner reports about them.
    private struct OverflowSelection {
        let uids: [String]
        let units: [OverflowUnit]
        let oversized: [OverflowUnit]
        let missingWidthUIDs: [String]
    }

    /// Decides which visible items must overflow into hidden to fit the
    /// available width under the notch.
    ///
    /// Implements the tiered priority algorithm: unmanaged items
    /// (newly-detected, not in any profile section) are the first
    /// candidates to overflow because the profile has no saved position
    /// for them. Profile-saved items only overflow if even removing all
    /// unmanaged items still leaves the layout exceeding the budget.
    /// Within each tier, leftmost items overflow first.
    ///
    /// The planner does not call Bridging or NSScreen. Callers compute
    /// availableWidth from notch geometry and Control Center position,
    /// and supply per-uid widths derived from live item bounds, which keeps
    /// the planner pure for testing.
    ///
    /// - Parameter groups: groups whose members must overflow together.
    ///   Defaults to none, which must leave the result unchanged.
    public static nonisolated func planNotchOverflow(
        desiredFiltered: [String],
        unmanagedUIDs: [String],
        controlUIDs: ControlUIDs,
        sectionMap: [String: String],
        uidWidths: [String: CGFloat],
        availableWidth: CGFloat,
        groups: MenuBarItemGroupPolicy.GroupSet = .empty
    ) -> NotchOverflowResult {
        // A non-positive or non-finite budget means the layout could not be
        // measured: during a display reconnect Control Center transiently
        // reports a stale off-screen left edge, driving availableWidth negative.
        // The eject logic would then dump the whole visible section into
        // hidden and persist it, so return no overflow until geometry settles.
        guard availableWidth > 0, availableWidth.isFinite else {
            return NotchOverflowResult(
                overflowUIDs: [],
                updatedDesiredFiltered: desiredFiltered,
                updatedSectionMap: sectionMap
            )
        }

        // Visible-section UIDs in profile order (left-to-right).
        let visibleUIDs = Array(desiredFiltered.prefix(while: { $0 != controlUIDs.hidden }))
        let selection = selectOverflow(
            visibleUIDs: visibleUIDs,
            unmanagedUIDs: unmanagedUIDs,
            controlUIDs: controlUIDs,
            uidWidths: uidWidths,
            availableWidth: availableWidth,
            groups: groups
        )
        let overflowUIDs = selection.uids

        // No overflow → return inputs unchanged.
        if overflowUIDs.isEmpty {
            return NotchOverflowResult(
                overflowUIDs: [],
                updatedDesiredFiltered: desiredFiltered,
                updatedSectionMap: sectionMap,
                missingWidthUIDs: selection.missingWidthUIDs
            )
        }

        guard let rebuilt = rebuiltLayout(
            desiredFiltered: desiredFiltered,
            visibleUIDs: visibleUIDs,
            overflowUIDs: overflowUIDs,
            controlUIDs: controlUIDs
        ) else {
            return NotchOverflowResult(
                overflowUIDs: [],
                updatedDesiredFiltered: desiredFiltered,
                updatedSectionMap: sectionMap
            )
        }

        var updatedSectionMap = sectionMap
        for uid in overflowUIDs {
            updatedSectionMap[uid] = "hidden"
        }

        return NotchOverflowResult(
            overflowUIDs: overflowUIDs,
            updatedDesiredFiltered: rebuilt,
            updatedSectionMap: updatedSectionMap,
            groupsOverflowedWhole: selection.units.filter(\.isGroup).map(\.members),
            oversizedGroups: selection.oversized.map(\.members),
            missingWidthUIDs: selection.missingWidthUIDs
        )
    }

    /// Picks the visible items that must overflow to fit availableWidth.
    private static nonisolated func selectOverflow(
        visibleUIDs: [String],
        unmanagedUIDs: [String],
        controlUIDs: ControlUIDs,
        uidWidths: [String: CGFloat],
        availableWidth: CGFloat,
        groups: MenuBarItemGroupPolicy.GroupSet
    ) -> OverflowSelection {
        let chevronWidth = controlUIDs.visible.flatMap { uidWidths[$0] } ?? 0

        let unmanagedSet = Set(unmanagedUIDs)
        let nonChevronUIDs = visibleUIDs.filter { $0 != controlUIDs.visible }
        let missingWidthUIDs = nonChevronUIDs.filter { uidWidths[$0] == nil }

        // Fit units, not identifiers: a group is one indivisible object, so
        // it must overflow whole or not at all. Without this the budget could
        // conceal one member of a bundle and leave its sibling visible.
        let units = overflowUnits(
            in: nonChevronUIDs,
            groups: groups,
            unmanagedSet: unmanagedSet,
            uidWidths: uidWidths
        )
        let unmanagedUnits = units.filter(\.isUnmanaged)
        let profileUnits = units.filter { !$0.isUnmanaged }

        // Profile baseline: chevron + all profile-saved visible units.
        let profileBaseline = profileUnits.reduce(chevronWidth) { $0 + $1.width }

        var overflowUnits = [OverflowUnit]()
        var oversized = [OverflowUnit]()

        if profileBaseline > availableWidth {
            // Profile alone exceeds budget. All unmanaged overflow plus enough
            // profile units (leftmost first) to fit.
            overflowUnits.append(contentsOf: unmanagedUnits)
            let fitted = fitFromTrailingEdge(
                profileUnits,
                startingWidth: chevronWidth,
                emptyBarWidth: chevronWidth,
                availableWidth: availableWidth,
                oversized: &oversized
            )
            overflowUnits.append(contentsOf: profileUnits.filter { !fitted.contains($0.members) })
        } else {
            // Profile fits. Try to fit unmanaged units from the CC end;
            // whatever doesn't fit overflows. Profile units stay put.
            let fitted = fitFromTrailingEdge(
                unmanagedUnits,
                startingWidth: profileBaseline,
                emptyBarWidth: chevronWidth,
                availableWidth: availableWidth,
                oversized: &oversized
            )
            overflowUnits.append(contentsOf: unmanagedUnits.filter { !fitted.contains($0.members) })
        }

        let overflowMembers = Set(overflowUnits.flatMap(\.members))
        // Back to identifiers in the original visible order, so the existing
        // "leftmost-from-visible lands deepest in hidden" contract holds.
        let overflowUIDs = nonChevronUIDs.filter { overflowMembers.contains($0) }
        return OverflowSelection(
            uids: overflowUIDs,
            units: overflowUnits,
            oversized: oversized,
            missingWidthUIDs: missingWidthUIDs
        )
    }

    /// Rebuilds the desired order with the overflowed items moved into hidden,
    /// or nil when Always Hidden sits ahead of Hidden, a layout this can't rebuild.
    private static nonisolated func rebuiltLayout(
        desiredFiltered: [String],
        visibleUIDs: [String],
        overflowUIDs: [String],
        controlUIDs: ControlUIDs
    ) -> [String]? {
        // Rebuild desiredFiltered: chevron + remaining visible items +
        // hiddenCtrl + existingHidden + overflowUIDs + ahCtrl +
        // existingAH. Overflowed items append in their original visible
        // order so leftmost-from-visible lands at the deepest end of
        // hidden.
        var controlSet: Set<String> = [controlUIDs.hidden]
        if let ahUID = controlUIDs.alwaysHidden {
            controlSet.insert(ahUID)
        }

        let hiddenStart = desiredFiltered.firstIndex(of: controlUIDs.hidden)
            .map { $0 + 1 } ?? desiredFiltered.endIndex
        let hiddenEnd = controlUIDs.alwaysHidden.flatMap { desiredFiltered.firstIndex(of: $0) }
            ?? desiredFiltered.endIndex
        // Always Hidden ahead of Hidden is no layout this can rebuild; slicing it would trap.
        guard hiddenStart <= hiddenEnd else {
            return nil
        }
        let existingHidden = desiredFiltered[hiddenStart ..< hiddenEnd]
            .filter { !controlSet.contains($0) }

        let ahStart = controlUIDs.alwaysHidden.flatMap { desiredFiltered.firstIndex(of: $0) }
            .map { $0 + 1 } ?? desiredFiltered.endIndex
        let existingAH = desiredFiltered[ahStart...]
            .filter { !controlSet.contains($0) }

        let overflowSet = Set(overflowUIDs)
        // Keep the visible items in their saved order and drop only the
        // overflowed ones. The visible control item is never in overflowSet, so
        // filtering preserves its saved position; prepending it would move the
        // Thaw icon to the leftmost slot on every overflow.
        let remainingVisible = visibleUIDs.filter { !overflowSet.contains($0) }

        var rebuilt = [String]()
        rebuilt.append(contentsOf: remainingVisible)
        rebuilt.append(controlUIDs.hidden)
        rebuilt.append(contentsOf: existingHidden)
        rebuilt.append(contentsOf: overflowUIDs)
        if let ahUID = controlUIDs.alwaysHidden {
            rebuilt.append(ahUID)
            rebuilt.append(contentsOf: existingAH)
        }
        return rebuilt
    }

    /// Collapses uids into indivisible units: each group becomes one unit at
    /// its leftmost member's position, everything else stays a singleton.
    ///
    /// Members need not be adjacent: a group scattered across the lane is still
    /// one unit, so the budget can never split it.
    private static nonisolated func overflowUnits(
        in uids: [String],
        groups: MenuBarItemGroupPolicy.GroupSet,
        unmanagedSet: Set<String>,
        uidWidths: [String: CGFloat]
    ) -> [OverflowUnit] {
        // Gather each group's members in one pass, in lane order, so a long
        // lane is not rescanned once per group.
        var membersByGroup = [Int: [String]]()
        for uid in uids {
            if let group = groups.groupIndex(of: uid) {
                membersByGroup[group, default: []].append(uid)
            }
        }

        var units = [OverflowUnit]()
        var emittedGroups = Set<Int>()

        for uid in uids {
            guard let group = groups.groupIndex(of: uid) else {
                units.append(
                    OverflowUnit(
                        members: [uid],
                        width: uidWidths[uid] ?? 0,
                        isUnmanaged: unmanagedSet.contains(uid)
                    )
                )
                continue
            }
            guard emittedGroups.insert(group).inserted else {
                continue // already emitted at this group's leftmost member
            }
            let members = membersByGroup[group, default: []]
            units.append(
                OverflowUnit(
                    members: members,
                    width: members.reduce(0) { $0 + (uidWidths[$1] ?? 0) },
                    isUnmanaged: members.contains { unmanagedSet.contains($0) }
                )
            )
        }
        return units
    }

    /// Fills the budget from the Control Center end inward, returning the units
    /// that fit.
    ///
    /// Stops at the first unit that does not fit, so the survivors are always a
    /// trailing run with no holes, the contract the caller's "leftmost
    /// overflows first" rebuild depends on.
    ///
    /// The one exception is a group that could not fit even in an empty bar,
    /// meaning `emptyBarWidth` (the chevron) plus the group, not
    /// `startingWidth`, which may already hold the profile items.
    /// Breaking on it would cascade every unit to its left into hidden and empty
    /// the visible section over one oversized cluster, so it overflows whole and
    /// the scan continues past it.
    private static nonisolated func fitFromTrailingEdge(
        _ units: [OverflowUnit],
        startingWidth: CGFloat,
        emptyBarWidth: CGFloat,
        availableWidth: CGFloat,
        oversized: inout [OverflowUnit]
    ) -> Set<[String]> {
        var fitted = Set<[String]>()
        var usedWidth = startingWidth

        for unit in units.reversed() {
            if usedWidth + unit.width <= availableWidth {
                usedWidth += unit.width
                fitted.insert(unit.members)
                continue
            }
            if unit.isGroup, emptyBarWidth + unit.width > availableWidth {
                oversized.append(unit)
                continue
            }
            break
        }
        return fitted
    }
}
