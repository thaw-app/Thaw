//
//  MenuBarItemManager+OverflowBudget.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel

/// A concealed item's bounds collapse, and charged as a nominal item it would come back to a bar without room.
/// Kept across launches, since a concealed item measures again only once it returns.
@MainActor
final class OverflowItemWidths {
    /// One per process: a width belongs to an item, not to a manager.
    static let shared = OverflowItemWidths(persistent: true)
    static let capacity = 200
    static let writeThreshold: CGFloat = 2

    private let isPersistent: Bool
    private var lastMeasured: [String: CGFloat]
    /// Kept first when the memo is over capacity.
    private var measuredThisLaunch = Set<String>()

    init(persistent: Bool = false) {
        isPersistent = persistent
        let stored = persistent ? Defaults.dictionary(forKey: .overflowItemWidths) as? [String: Double] ?? [:] : [:]
        lastMeasured = stored.mapValues { CGFloat($0) }
    }

    /// A nominal status item when it never measured.
    func budgetWidth(for uid: String, measured: CGFloat) -> CGFloat {
        guard MenuBarItemImageCache.isCollapsedWidth(measured) else {
            remember(measured, for: uid)
            return measured
        }
        return rememberedWidth(for: uid)
    }

    func rememberedWidth(for uid: String) -> CGFloat {
        lastMeasured[MenuBarItemTag.canonicalPersistentIdentifier(uid)] ?? OverflowDeficits.nominalStatusItemWidth
    }

    /// For a layout reset.
    func clear() {
        lastMeasured = [:]
        measuredThisLaunch = []
        if isPersistent {
            Defaults.removeObject(forKey: .overflowItemWidths)
        }
    }

    /// A readout a point wider or narrower writes nothing.
    private func remember(_ width: CGFloat, for uid: String) {
        let key = MenuBarItemTag.canonicalPersistentIdentifier(uid)
        let rounded = width.rounded()
        measuredThisLaunch.insert(key)
        if let known = lastMeasured[key], abs(known - rounded) < Self.writeThreshold { return }
        lastMeasured[key] = rounded
        prune(keeping: key)
        if isPersistent {
            Defaults.set(lastMeasured.mapValues { Double($0) }, forKey: .overflowItemWidths)
        }
    }

    /// Drops widths not measured since launch first.
    private func prune(keeping key: String) {
        let excess = lastMeasured.count - Self.capacity
        guard excess > 0 else { return }
        let candidates = lastMeasured.keys.filter { $0 != key }.sorted { lhs, rhs in
            let (lhsSeen, rhsSeen) = (measuredThisLaunch.contains(lhs), measuredThisLaunch.contains(rhs))
            return lhsSeen == rhsSeen ? lhs < rhs : !lhsSeen
        }
        for dropped in candidates.prefix(excess) {
            lastMeasured[dropped] = nil
        }
    }
}

extension MenuBarItemManager {
    var overflowWidths: OverflowItemWidths {
        OverflowItemWidths.shared
    }

    /// Reassigning every item leaves nothing the passes remembered true. Standard hiding keeps its shortfall.
    func forgetOverflowMemory() {
        overflowWidths.clear()
        if host.isNativeHidingActive() { resetOverflowState() }
    }
}

/// MenuBarAgent moves and renames pills as macOS's overflow arrow comes and goes, which would swing the budget.
/// A pill that leaves or narrows keeps its widest room for ``holdWindow``.
nonisolated struct OverflowPillReservations {
    struct Held: Equatable {
        var width: CGFloat
        var seen: ContinuousClock.Instant
    }

    static let holdWindow: Duration = .seconds(10)
    /// The pass runs just after the held room lapses.
    static let releaseMargin: Duration = .milliseconds(100)
    private static let audioVideoPrefix = "av-module-pill"

    private(set) var held = [String: Held]()
    private(set) var lapse: ContinuousClock.Instant?

    /// Without the `:N` instance index and a recording pill's per-capture identifier.
    static func baseIdentifier(_ identifier: String) -> String {
        if let range = identifier.range(of: ":\(audioVideoPrefix)") {
            return String(identifier[..<range.upperBound])
        }
        guard let colon = identifier.lastIndex(of: ":"),
              identifier.index(after: colon) < identifier.endIndex,
              identifier[identifier.index(after: colon)...].allSatisfy(\.isNumber),
              identifier[..<colon].contains(":")
        else {
            return identifier
        }
        return String(identifier[..<colon])
    }

    /// What to reserve on top of the frames of the pills on the bar.
    mutating func shortfall(present: [(identifier: String, bounds: CGRect)], now: ContinuousClock.Instant) -> CGFloat {
        let current = Dictionary(grouping: present, by: { Self.baseIdentifier($0.identifier) })
            .mapValues { Self.coveredWidth($0.map(\.bounds)) }
        var shortfall: CGFloat = 0
        var lapse: ContinuousClock.Instant?
        for base in Set(held.keys).union(current.keys) {
            let width = current[base] ?? 0
            if let entry = held[base], entry.width > width, entry.seen.duration(to: now) < Self.holdWindow {
                shortfall += entry.width - width
                let ends = entry.seen.advanced(by: Self.holdWindow)
                lapse = lapse.map { min($0, ends) } ?? ends
            } else {
                held[base] = width > 0 ? Held(width: width, seen: now) : nil
            }
        }
        self.lapse = lapse
        return shortfall
    }

    /// Nothing marks the room lapsing, so on a quiet bar no pass would run after it. Nil when none is held.
    func releaseDelay(now: ContinuousClock.Instant) -> Duration? {
        lapse.map { max(.zero, now.duration(to: $0)) + Self.releaseMargin }
    }

    /// Overlaps count once: one pill can be reported twice on one seat.
    static func coveredWidth(_ frames: [CGRect]) -> CGFloat {
        let sorted = frames.filter { !$0.isNull && !$0.isEmpty }.sorted { $0.minX < $1.minX }
        var total: CGFloat = 0
        var end = -CGFloat.greatestFiniteMagnitude
        for frame in sorted {
            let start = max(frame.minX, end)
            total += max(0, frame.maxX - start)
            end = max(end, frame.maxX)
        }
        return total
    }
}

struct OverflowReservations {
    let bounds: [CGRect]
    let pillShortfall: CGFloat

    /// What a shortfall is measured against. It outlives the held room, so measured without that room it comes out too small.
    func measuredRoom(in capacity: MenuBarCapacitySnapshot) -> CGFloat? {
        capacity.availableWidth(applicationMenus: .visible, reserving: bounds)
    }

    /// What a pass plans with leaves out the held room, or an app comes back into it.
    func room(in capacity: MenuBarCapacitySnapshot) -> CGFloat? {
        measuredRoom(in: capacity).map { $0 - pillShortfall }
    }
}

@MainActor
final class OverflowReservationStore: OverflowPassPart {
    var pills = OverflowPillReservations()
    var release: Task<Void, Never>?

    func cancelTasks() {
        release?.cancel()
    }
}

extension MenuBarItemManager {
    private var reservationStore: OverflowReservationStore {
        overflowPassState.part()
    }

    /// On the bar only briefly.
    private static let unreservedTransientTags: [MenuBarItemTag] = [
        .audioVideoModule,
        .faceTime,
        .screenCaptureUI,
        .gameMode,
    ]

    func overflowReservations(
        _ items: [MenuBarItem],
        on display: CGDirectDisplayID,
        isProfileItem: (MenuBarItem) -> Bool,
        now: ContinuousClock.Instant = .now
    ) -> OverflowReservations {
        let reserved = items.filter { item in
            guard !isProfileItem(item), item.tag != .controlCenter, item.tag != .visibleControlItem else { return false }
            return !item.isTransientControlCenterItem && !Self.unreservedTransientTags.contains {
                $0.namespace == item.tag.namespace && $0.title == item.tag.title
            }
        }
        let displayBounds = CGDisplayBounds(display)
        noteOverflowPills(items.lazy.filter { $0.tag.isTransientIndicator && displayBounds.contains($0.bounds.center) }.map(\.uniqueIdentifier))
        let pills = reserved.filter { $0.tag.isTransientIndicator && displayBounds.contains($0.bounds.center) }
        let holdsRoom = host.isNativeHidingActive()
        if !holdsRoom {
            reservationStore.pills = OverflowPillReservations()
        }
        let shortfall = !holdsRoom ? 0 : reservationStore.pills.shortfall(
            present: pills.map { ($0.uniqueIdentifier, $0.bounds) },
            now: now
        )
        if shortfall > 0 {
            MenuBarItemManager.diagLog.debug("macOS 27 overflow: holding \(shortfall) pt for pills that left or narrowed")
        }
        armReservationRelease(after: holdsRoom ? reservationStore.pills.releaseDelay(now: now) : nil)
        return OverflowReservations(bounds: reserved.map(\.bounds), pillShortfall: shortfall)
    }

    /// Armed only while room is held, and the pass it runs finds that room gone, so it cannot loop.
    private func armReservationRelease(after delay: Duration?) {
        let store = reservationStore
        store.release?.cancel()
        store.release = delay.map { delay in
            Task { [weak self] in
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                self?.scheduleOverflowRebalance(cause: .cachePublished, reason: .externalChange)
            }
        }
    }
}
