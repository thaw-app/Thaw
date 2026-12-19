//
//  WorkshopDrag.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// A change the workshop asks the bar for: the pane's move, and where each moved app is drawn until the bar shows it.
nonisolated struct WorkshopChange: Equatable {
    let command: IconPaneCommand
    let pending: [WorkshopPending]

    /// Apps sent to section beside its divider, as the pane's own action sends them: Visible at its start, the others
    /// at their end.
    static func send(_ apps: [IconPaneApp], to section: MenuBarSectionName, in content: IconPaneContent) -> Self? {
        let moving = apps.filter { $0.canGo(to: section) }
        guard let command = IconPaneArrange.send(moving, to: section) else { return nil }
        let before = section == .visible ? content.apps(in: .visible).first?.id : nil
        return Self(command: command, pending: moving.map { WorkshopPending(app: $0.id, section: section, before: before) })
    }

    /// Apps dropped into slot. Nil when none of them can land there.
    static func drop(_ apps: [IconPaneApp], at slot: WorkshopBar.Slot, in content: IconPaneContent) -> Self? {
        let row = slot.before.flatMap { id in content.apps.first { $0.id == id } }
        guard let command = IconPaneArrange.drop(apps.map(\.id), before: row, in: slot.section, content: content) else { return nil }
        let landing = apps.filter { $0.section == slot.section ? $0.canReorder : $0.canGo(to: slot.section) }
        return Self(command: command, pending: landing.map { WorkshopPending(app: $0.id, section: slot.section, before: slot.before) })
    }
}

/// Apps carried from the stage, the library or the Pocket's tray or lists, and where they would land now.
nonisolated struct WorkshopDrag: Equatable {
    enum Origin: Equatable {
        case stage
        case library
    }

    enum Target: Equatable {
        case bar(WorkshopBar.Slot)
        /// Below the bar, off it and inside the stage: Visible apps go to Hidden.
        case hide
        /// Into the Pocket's tray under the bar, or one of its lists under the stage.
        case collection(WorkshopBar.Slot)
        /// Nowhere that takes them: they go back.
        case none
    }

    /// How far above or below the bar's band the pointer still counts as on the bar.
    static let reach: CGFloat = 8

    let apps: [IconPaneApp]
    let origin: Origin
    /// Where a stage app sat, so a drop back there makes no move.
    let home: WorkshopBar.Slot?
    /// The room the carried apps take on the bar.
    let width: CGFloat
    var target = Target.none
    /// The pointer, in the workshop's space.
    var location: CGPoint

    var ids: Set<String> {
        Set(apps.map(\.id))
    }

    /// The section a target is in, for the tap a crossing gives.
    static func section(of target: Target) -> MenuBarSectionName? {
        switch target {
        case let .bar(slot), let .collection(slot): slot.section
        case .hide: .hidden
        case .none: nil
        }
    }

    /// Whether any carried app can land at target, by the rules the pane's lists drop by.
    func accepts(_ target: Target) -> Bool {
        switch target {
        case let .bar(slot), let .collection(slot):
            apps.contains { $0.section == slot.section ? $0.canReorder : $0.canGo(to: slot.section) }
        case .hide:
            apps.contains { $0.section == .visible && $0.canGo(to: .hidden) }
        case .none:
            false
        }
    }

    /// The bar, or the Pocket's tray, makes room where the apps would land, each in the sections it draws. An app
    /// nothing takes keeps its place, and one being hidden, or taken where its old place isn't drawn, leaves its
    /// neighbours to close up.
    var gap: WorkshopBar.Gap? {
        switch target {
        case let .bar(slot) where accepts(target), let .collection(slot) where accepts(target):
            WorkshopBar.Gap(slot: slot, width: width)
        case .hide:
            nil
        default:
            home.map { WorkshopBar.Gap(slot: $0, width: width) }
        }
    }

    /// The stage below the bar's band, where a stage app is let go of to hide it.
    static func hideArea(stage: CGRect, barHeight: CGFloat) -> CGRect {
        let top = stage.minY + barHeight + reach
        return CGRect(x: stage.minX, y: top, width: stage.width, height: max(0, stage.maxY - top))
    }

    /// The target under point: the bar's band across the stage, and for a stage app the stage below it. Anywhere
    /// else, under the stage or beside it, takes nothing and the app goes back.
    static func target(at point: CGPoint, stage: CGRect, barHeight: CGFloat, barMinX: CGFloat, bar: WorkshopBar, origin: Origin) -> Target {
        if let onBar = barTarget(at: point, stage: stage, barHeight: barHeight, barMinX: barMinX, bar: bar) {
            return onBar
        }
        return origin == .stage && hideArea(stage: stage, barHeight: barHeight).contains(point) ? .hide : .none
    }

    /// The target while point is on the bar's band across the stage, or nil off it.
    static func barTarget(at point: CGPoint, stage: CGRect, barHeight: CGFloat, barMinX: CGFloat, bar: WorkshopBar) -> Target? {
        let barBottom = stage.minY + barHeight + reach
        guard (stage.minX ... stage.maxX).contains(point.x), (stage.minY - reach ... barBottom).contains(point.y) else { return nil }
        return bar.slot(at: point.x - barMinX).map(Target.bar) ?? Target.none
    }

    /// The change a drop makes now. Nil for a drop back where it came from, or where nothing can land.
    func change(in content: IconPaneContent) -> WorkshopChange? {
        switch target {
        case let .bar(slot), let .collection(slot):
            slot == home ? nil : WorkshopChange.drop(apps, at: slot, in: content)
        case .hide:
            WorkshopChange.send(apps.filter { $0.section == .visible }, to: .hidden, in: content)
        case .none:
            nil
        }
    }
}
