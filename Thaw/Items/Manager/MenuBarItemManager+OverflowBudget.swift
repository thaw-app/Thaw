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
