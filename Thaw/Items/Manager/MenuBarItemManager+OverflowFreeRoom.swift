//
//  MenuBarItemManager+OverflowFreeRoom.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// The parked deficit only grows, so it is lowered when the arrow is down and the measured room holds the next unit with its margin.
/// The leading edge can read a few points short, which keeps a unit concealed rather than returning one that does not fit.
nonisolated enum OverflowSlackCheck {
    static let gapPerItem: CGFloat = 8

    /// The same edge as the overflow budget's. Nil when neither the notch nor the app menus are known.
    static func laneLeadingEdge(_ capacity: MenuBarCapacitySnapshot) -> CGFloat? {
        let menus = capacity.applicationMenuFrame.flatMap { $0.isNull || $0.isEmpty ? nil : $0.maxX }
        guard let notch = capacity.notchFrame, !notch.isNull, !notch.isEmpty else {
            return menus
        }
        return max(notch.maxX + MenuBarCapacitySnapshot.notchGap, menus ?? notch.maxX)
    }

    static func freeRoom(drawn: [CGRect], laneLeadingEdge edge: CGFloat?) -> CGFloat? {
        guard let edge,
              let leftmost = drawn.filter({ !$0.isNull && $0.midX >= edge }).map(\.minX).min()
        else { return nil }
        return max(0, leftmost - edge)
    }

    /// Nil keeps the held deficit. `headroom` is the arrow-free budget less what the lane draws.
    static func lowered(
        held: CGFloat?,
        headroom: CGFloat,
        freeRoom: CGFloat?,
        unit: (width: CGFloat, items: Int)?,
        margin: CGFloat
    ) -> CGFloat? {
        guard let held, held > 0, let freeRoom, let unit, unit.items > 0,
              freeRoom >= unit.width + gapPerItem * CGFloat(unit.items) + margin
        else { return nil }
        let lowered = max(0, held - unit.width - margin, headroom - unit.width - margin)
        return lowered < held ? lowered : nil
    }
}

extension MenuBarItemManager {
    /// Leaves out concealed items: they carry their last width, which is not on the bar.
    static func drawnHeadroom(arrowFree: CGFloat, widths: [String: CGFloat], concealed: [Set<String>]) -> CGFloat {
        let drawn = widths
            .filter { entry in !concealed.contains { ItemConcealment.isConcealed(entry.key, in: $0) } }
            .values
            .reduce(CGFloat.zero, +)
        return arrowFree - drawn
    }

    /// The free room is unknown while returned items may be missing from the bar.
    /// `pillShortfall` is room a pill that just left may take again.
    func overflowArrowReading(
        isUp: Bool,
        arrowFree: CGFloat,
        widths: [String: CGFloat],
        items: [MenuBarItem],
        capacity: MenuBarCapacitySnapshot,
        concealed: [Set<String>],
        pillShortfall: CGFloat = 0
    ) -> OverflowStuckArrow.Reading {
        let drawn = isUp ? [] : items.filter { item in
            capacity.displayBounds.contains(item.bounds.center)
                && !MenuBarItemImageCache.isCollapsedWidth(item.bounds.width)
                && !concealed.contains { ItemConcealment.isConcealed(item.uniqueIdentifier, in: $0) }
        }
        return OverflowStuckArrow.Reading(
            isUp: isUp,
            headroom: Self.drawnHeadroom(arrowFree: arrowFree, widths: widths, concealed: concealed),
            display: capacity.displayID,
            displayWidth: capacity.displayBounds.width,
            freeRoom: isUp || !overflowReturning.isEmpty || !overflowedAppsShown.isEmpty ? nil : OverflowSlackCheck.freeRoom(
                drawn: drawn.map(\.bounds),
                laneLeadingEdge: OverflowSlackCheck.laneLeadingEdge(capacity)
            ).map { max(0, $0 - pillShortfall) },
            laneLeadingEdge: OverflowSlackCheck.laneLeadingEdge(capacity)
        )
    }

    /// Runs on a settled pass, so a bar that stays full schedules nothing.
    func ageParkedDeficit(
        _ visibleLive: [MenuBarItem],
        arrow: OverflowStuckArrow.Reading,
        concealed: Set<String>
    ) {
        guard !arrow.isUp else { return }
        let display = OverflowDeficits.Display(id: arrow.display, width: arrow.displayWidth)
        let held = overflowDeficits.parkedLanes[arrow.display].flatMap { $0.displayWidth == display.width ? $0.width : nil }
        let members = OverflowLaneUnits.rightmostConcealedUnit(
            overflowLaneUnits(visibleLive),
            isConcealed: { ItemConcealment.isConcealed($0, in: concealed) }
        )
        let unit = members.map { uids in
            (width: uids.reduce(CGFloat.zero) { $0 + overflowChargedWidth($1) }, items: uids.count)
        }
        // A failed return holds back units as wide as it, not narrower ones the room may hold.
        if let unit, overflowReturnFailed(arrow: arrow, unitWidth: unit.width) { return }
        guard let lowered = OverflowSlackCheck.lowered(
            held: held,
            headroom: arrow.headroom,
            freeRoom: arrow.freeRoom,
            unit: unit,
            margin: OverflowReturnHysteresis.margin
        ) else { return }
        overflowDeficits.replaceParkedLane(width: lowered, display: display)
        MenuBarItemManager.diagLog.info(
            "macOS 27 overflow: \(arrow.freeRoom ?? 0) pt free in the lane; deficit \(lowered) pt (was \(held ?? 0)) to hand back a \(unit?.width ?? 0) pt unit"
        )
    }
}

// MARK: - Room for the apps that made room

extension MenuBarItemManager {
    /// Items opened while there was room are still out, and with the others back macOS would raise its arrow.
    /// Those done with are hidden first. One with something open keeps the others away until it is closed.
    func waitForRoom(for added: Set<String>, controller: any MenuBarSectionControlling) async {
        let need = added.reduce(CGFloat.zero) { $0 + overflowChargedWidth($1) + OverflowSlackCheck.gapPerItem }
        let end = SuspendingClock.now + RevealRoomHold.longest
        // An app that was hidden is drawn for up to 1.5 seconds more.
        var lastOut = SuspendingClock.now
        while SuspendingClock.now < end, SuspendingClock.now - lastOut < .seconds(2), !Task.isCancelled {
            if let free = await freeRoomNow(), free >= need { return }
            let out = leftoversToHide(controller)
            if !out.isEmpty { lastOut = .now }
            for item in out {
                guard !Task.isCancelled else { return }
                if await menuOpenMonitor.isMenuOpen(ownedBy: menuPIDs(keepingShown: item)) || hasPanel(of: item, sinceClickOnly: true) { continue }
                controller.concealTemporarilyRevealedItemUnlessHeld(item.uniqueIdentifier)
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// A revealed section or a module keeps its items on the bar, so waiting for those to leave would not end.
    func leftoversToHide(_ controller: any MenuBarSectionControlling, holds: HeldItemReveals? = .current) -> [MenuBarItem] {
        guard controller.revealedSection == nil else { return [] }
        let isConcealed = controller.concealmentCheck()
        return managedItems.filter { item in
            !item.isControlItem && controller.authoredSection(for: item.uniqueIdentifier) != .visible
                && !isConcealed(item) && HeldItemReveals.mayConceal(item.uniqueIdentifier, holds: holds)
        }
    }

    /// None with macOS's arrow up. Nil when the bar can't be read.
    private func freeRoomNow() async -> CGFloat? {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == Bridging.activeMenuBarDisplayID }),
              let entries = await LiveMenuBarCaptureReader().drawnBarOnDisplay(CGDisplayBounds(screen.displayID))
        else { return nil }
        guard !entries.contains(where: \.isOverflowIndicator) else { return 0 }
        let capacity = MenuBarCapacitySnapshot.capture(on: screen, items: MenuBarSection.Name.allCases.flatMap { itemCache[$0] })
        return OverflowSlackCheck.freeRoom(drawn: entries.map(\.frame), laneLeadingEdge: OverflowSlackCheck.laneLeadingEdge(capacity))
    }
}
