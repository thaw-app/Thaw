//
//  MenuBarGeometrySnapshot.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics

private typealias ItemSpans = MenuBarSplitPillGeometry.ItemSpans

extension MenuBarGeometryRefresh {
    /// Read and live-state closures supplying geometry snapshots to a refresh controller.
    struct Sources {
        let read: @MainActor (_ notBefore: ContinuousClock.Instant?, _ refreshOwners: Bool) async -> Snapshot?
        let readVisible: @MainActor () async -> Snapshot?
        var readPlacedFrame: (@MainActor () async -> CGRect?)?
        let menuGeneration: @MainActor () -> UInt64?
        let notchFrame: @MainActor () -> CGRect?
        var nativeOverflowBounds: @MainActor () -> [CGRect] = { [] }
        let isRevealed: @MainActor () -> Bool
        let currentSnapshot: @MainActor () -> Snapshot
    }

    /// Callbacks receiving published snapshots and pending-state updates.
    struct Output {
        let publish: @MainActor (Snapshot) -> Void
        let setPending: @MainActor (_ pending: Bool, _ displayImmediately: Bool) -> Void
    }

    /// Clock, sleep, and held-input dependencies, overridable in tests.
    struct Timing {
        var heldInput: @MainActor () -> MenuBarCommandDragPause.Input = { .current }
        var now: () -> ContinuousClock.Instant = { .now }
        var sleep: (@MainActor (Duration) async throws -> Void)?
    }

    nonisolated struct Snapshot: Sendable {
        var itemBounds: [CGRect]
        var chevronFrame: CGRect
        /// Only this display's live edge can update bounds mirrored onto another display.
        var sourceScreenFrame: CGRect?
        /// When the bounds were read. A change seen after this is newer than the snapshot.
        var readAt: ContinuousClock.Instant = .now
        /// If true, each frame encloses a run of drawn pixels, not the item's AX slot.
        var hasInkBounds = false

        /// Use a slot only when it matches the outer glyph. The trailing run also keeps
        /// room around glyphs that draw well inside their slots, even before AX catches up.
        func paddedToSlots(_ slots: [CGRect], preserving current: [CGRect] = [], notch: CGRect?) -> Self {
            guard hasInkBounds, let screen = sourceScreenFrame else { return self }
            let inkInset: CGFloat = 4
            let currentTrailing = ItemSpans(current, notch: notch).trailing
            let ownerTrailing = ItemSpans(slots, notch: notch).trailing
            var padded = self
            padded.itemBounds = itemBounds.map { ink in
                let isOverflow = MenuBarSplitPillGeometry.ItemSpans.isOverflow(ink, notch: notch)
                let leftLimit = isOverflow ? screen.minX : notch?.maxX ?? screen.minX
                let rightLimit = isOverflow ? notch?.minX ?? screen.maxX : screen.maxX
                var slotLeft: CGFloat?
                var right = isOverflow ? ink.maxX + inkInset : ink.maxX
                for slot in slots where MenuBarSplitPillGeometry.ItemSpans.isOverflow(slot, notch: notch) == isOverflow {
                    if Self.containsLeadingInk(ink.minX, in: slot) {
                        slotLeft = max(slotLeft ?? slot.minX, slot.minX)
                    }
                    if !isOverflow {
                        right = max(right, slot.maxX)
                    } else if Self.containsTrailingInk(ink.maxX, in: slot) {
                        right = slot.maxX
                    }
                }
                let leading: CGFloat = if isOverflow {
                    slotLeft ?? ink.minX - inkInset
                } else if let slotLeft, slotLeft == currentTrailing?.lowerBound, currentTrailing == ownerTrailing {
                    // A slot already drawn at this edge needs no speculative padding.
                    slotLeft
                } else {
                    min(slotLeft ?? ink.minX, ink.minX - 12)
                }
                let left = max(leftLimit, leading)
                return CGRect(x: left, y: ink.minY, width: min(right, rightLimit) - left, height: ink.height)
            }
            return padded
        }

        func agreesWithOwner(_ owner: Self, notch: CGRect?) -> Bool {
            let drawn = ItemSpans(itemBounds, notch: notch)
            let known = ItemSpans(owner.itemBounds, notch: notch)
            return agrees(drawn.trailing, known.trailing, slots: owner.itemBounds, checkRight: false)
                && agrees(drawn.overflow, known.overflow, slots: owner.itemBounds, checkRight: true)
        }

        private func agrees(
            _ drawn: ClosedRange<CGFloat>?, _ known: ClosedRange<CGFloat>?, slots: [CGRect], checkRight: Bool
        ) -> Bool {
            guard let drawn, let known else { return drawn == known }
            if !hasInkBounds {
                return abs(drawn.lowerBound - known.lowerBound) <= 1
                    && (!checkRight || abs(drawn.upperBound - known.upperBound) <= 1)
            }
            return slots.contains { $0.minX == known.lowerBound && Self.containsLeadingInk(drawn.lowerBound, in: $0) }
                && (!checkRight || slots.contains {
                    $0.maxX == known.upperBound && Self.containsTrailingInk(drawn.upperBound, in: $0)
                })
        }

        private static func containsLeadingInk(_ x: CGFloat, in slot: CGRect) -> Bool {
            slot.minX <= x && x < slot.midX
        }

        private static func containsTrailingInk(_ x: CGFloat, in slot: CGRect) -> Bool {
            slot.midX < x && x <= slot.maxX
        }
    }
}

extension MenuBarGeometryRefresh.Snapshot {
    func nativeOverflowSlot(notch: CGRect?, frames: @autoclosure () -> [CGRect]) -> CGRect? {
        guard let notch, hasInkBounds, let leading = ItemSpans(itemBounds, notch: notch).trailing?.lowerBound
        else { return nil }
        return frames().first { $0.minX >= notch.maxX && ($0.minX ..< $0.maxX).contains(leading) }
    }

    /// Replace only the leading edge of the right run. Its screen-pinned end and the
    /// independently sampled overflow at the left of the notch do not move with this slot.
    func fittingPlacedTrailingFrame(_ frame: CGRect?, notch: CGRect?) -> Self {
        guard let frame else { return self }
        let trailing = ItemSpans(itemBounds, notch: notch).trailing
        guard trailing?.lowerBound != frame.minX || !chevronFrame.isEmpty else { return self }
        var updated = self
        updated.itemBounds.removeAll { !ItemSpans.isOverflow($0, notch: notch) }
        var right = frame
        right.size.width = max(frame.maxX, trailing?.upperBound ?? frame.maxX) - frame.minX
        updated.itemBounds.append(right)
        updated.chevronFrame = .zero
        return updated
    }

    /// Update the late-arriving left run without replacing any settled geometry on the right.
    func updatingOverflow(from drawn: Self, notch: CGRect, slots: [CGRect]) -> Self? {
        typealias Spans = MenuBarSplitPillGeometry.ItemSpans
        func isOverflow(_ frame: CGRect) -> Bool { Spans.isOverflow(frame, notch: notch) }
        var overflow = drawn
        overflow.itemBounds.removeAll { !isOverflow($0) }
        let padded = overflow.paddedToSlots(slots, notch: notch)
        guard Spans(padded.itemBounds, notch: notch).overflow != Spans(itemBounds, notch: notch).overflow else { return nil }
        var updated = self
        updated.replaceOverflow(with: padded.itemBounds, notch: notch)
        updated.readAt = drawn.readAt
        return updated
    }

    mutating func replaceOverflow(with frames: [CGRect], notch: CGRect) {
        func isOverflow(_ frame: CGRect) -> Bool { MenuBarSplitPillGeometry.ItemSpans.isOverflow(frame, notch: notch) }
        itemBounds.removeAll(where: isOverflow)
        itemBounds.append(contentsOf: frames.lazy.filter(isOverflow))
    }
}
