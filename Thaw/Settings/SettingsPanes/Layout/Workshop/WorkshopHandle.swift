//
//  WorkshopHandle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// A section boundary dragged along the bar. The apps it passes change sides as it passes them, and the release
/// moves them all at once.
nonisolated struct WorkshopHandle {
    /// An app beside the boundary, where it sat when the drag began.
    struct Neighbour: Equatable {
        let id: String
        let midX: CGFloat
        /// False for an app macOS keeps in place: the handle passes it, but it stays.
        let canCross: Bool
    }

    let left: MenuBarSectionName
    let right: MenuBarSectionName
    let start: CGFloat
    private(set) var x: CGFloat
    /// Left to right, held from the drag's start, so the apps the bar moves don't move what the handle passes.
    private let leftApps: [Neighbour]
    private let rightApps: [Neighbour]
    private var passedIDs = [String]()
    private var taps = TapRepeatGuard<Set<String>>()

    init(boundary: WorkshopBar.Boundary, bar: WorkshopBar, content: IconPaneContent) {
        let apps = Dictionary(content.apps.map { ($0.id, $0) }) { first, _ in first }
        func neighbours(in section: MenuBarSectionName, crossingTo other: MenuBarSectionName) -> [Neighbour] {
            bar.entries.filter { $0.section == section }.map {
                Neighbour(id: $0.id, midX: $0.midX, canCross: apps[$0.id]?.canGo(to: other) ?? false)
            }
        }
        left = boundary.left
        right = boundary.right
        start = boundary.x
        x = boundary.x
        leftApps = neighbours(in: boundary.left, crossingTo: boundary.right)
        rightApps = neighbours(in: boundary.right, crossingTo: boundary.left)
    }

    /// The apps passed, in bar order: the right section's first ones going right, the left section's last ones going left.
    var passed: [Neighbour] {
        x >= start
            ? Array(rightApps.prefix { $0.midX < x })
            : Array(leftApps.reversed().prefix { $0.midX > x }.reversed())
    }

    /// The passed apps that change side, in bar order.
    var crossing: [String] {
        passed.filter(\.canCross).map(\.id)
    }

    /// Where the crossing apps go.
    var target: MenuBarSectionName {
        x >= start ? left : right
    }

    /// Where to drag to move one more app across: the nearest one that can change side, toward the trailing end
    /// for a positive step and the leading end for a negative one. Nil when none is left that way.
    func nudge(by step: Int) -> CGFloat? {
        step > 0
            ? rightApps.first(where: \.canCross).map { $0.midX + 1 }
            : leftApps.last(where: \.canCross).map { $0.midX - 1 }
    }

    /// Follows the pointer, kept between the two sections' far apps. Passing apps, or passing back over them, taps: a
    /// snap when one changes side, a refusal when every one stays.
    mutating func drag(to x: CGFloat, at now: ContinuousClock.Instant) -> ThawTap? {
        let lower = leftApps.first.map { $0.midX - 1 } ?? start
        let upper = rightApps.last.map { $0.midX + 1 } ?? start
        self.x = min(max(x, lower), upper)
        let ids = passed.map(\.id)
        let changed = Set(ids).symmetricDifference(passedIDs)
        passedIDs = ids
        guard !changed.isEmpty, taps.allows(changed, at: now) else { return nil }
        return (leftApps + rightApps).contains { changed.contains($0.id) && $0.canCross } ? .snap : .refuse
    }

    /// The rows as they would be after the release: crossing apps at the left section's end going right, at the right
    /// section's start going left, which keeps the bar's order.
    func rows(_ rows: [WorkshopRow]) -> [WorkshopRow] {
        let moving = crossing
        guard !moving.isEmpty else { return rows }
        return rows.map { row in
            let kept = row.ids.filter { !moving.contains($0) }
            guard row.section == target else { return WorkshopRow(section: row.section, ids: kept) }
            return WorkshopRow(section: row.section, ids: target == left ? kept + moving : moving + kept)
        }
    }

    /// The one move the release makes. Nil when nothing changes side.
    func change(in content: IconPaneContent) -> WorkshopChange? {
        let moving = crossing
        guard !moving.isEmpty else { return nil }
        let apps = content.apps.filter { moving.contains($0.id) }
        let before = target == left ? nil : content.apps(in: right).first { !moving.contains($0.id) }?.id
        return WorkshopChange.drop(apps, at: WorkshopBar.Slot(section: target, before: before), in: content)
    }
}
