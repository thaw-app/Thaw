//
//  WorkshopModel+Pocket.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawUI

/// What the Pocket draws, and where a drag over it lands.
extension WorkshopModel {
    /// The sections gathered under the bar: Hidden, and Always Hidden while it is on.
    var pocketSections: [MenuBarSectionName] {
        content.sections.filter { $0 != .visible }
    }

    /// The search as the filter reads it.
    var searched: String {
        query.trimmingCharacters(in: .whitespaces)
    }

    /// A hidden section's apps in menu bar order, with each move drawn where it went: every one in the tray, which
    /// dims what a search doesn't find, and those it finds in a list.
    func pocketApps(in section: MenuBarSectionName) -> [IconPaneApp] {
        WorkshopPocket.apps(in: section, rows: rows, content: content, query: layout == .list ? query : "")
    }

    /// How many of a hidden section's apps the search finds, all of them with no search.
    func foundCount(in section: MenuBarSectionName) -> Int {
        WorkshopPocket.apps(in: section, rows: rows, content: content, query: query).count
    }

    /// Every app the Pocket shows, the bar's and then each hidden section's, which a Shift-click runs along and a drag
    /// or a menu takes its selection from. Thaw's own icon is only shown.
    var pocketOrder: [IconPaneApp] {
        let onBar = bar.entries.compactMap { app($0.id) }.filter { !$0.item.isControlItem }
        return onBar + pocketSections.flatMap(pocketApps)
    }

    /// The apps the search finds, which the bar and the tray mark while they dim the rest. Nil with no search, or in
    /// the Sections model, whose library finds them.
    var finds: Set<String>? {
        guard style == .pocket, !searched.isEmpty else { return nil }
        return Set(IconPaneFilter.apps(matching: query, in: content).map(\.id))
    }

    var isAlwaysHiddenOpen: Bool {
        guard alwaysHiddenEnabled else { return false }
        return fold.isOpen(query: searched, finds: searched.isEmpty ? 0 : foundCount(in: .alwaysHidden))
    }

    func toggleAlwaysHidden() {
        let finds = searched.isEmpty ? 0 : foundCount(in: .alwaysHidden)
        withThawAnimation(ThawMotion.settle) {
            fold.toggle(query: searched, finds: finds)
        }
    }

    // MARK: The tray

    /// Whether the tray hangs under the bar: in the Pocket, unless the person chose lists.
    var showsTray: Bool {
        style == .pocket && layout == .icons
    }

    /// The tray as drawn, parted where a drag would land, with the apps it carries taking no room.
    var tray: WorkshopTray {
        tray(carried: drag?.ids ?? [], gap: drag?.gap)
    }

    /// The stage's height, grown to hold the tray.
    var stageHeight: CGFloat {
        showsTray ? tray.stageHeight : WorkshopStage.height
    }

    /// Where the tray hangs from the bar, its top trailing corner, in the workshop's space.
    var trayAnchor: CGPoint {
        CGPoint(x: stageFrame.maxX - WorkshopTray.margin, y: stageFrame.minY + barHeight)
    }

    private func tray(carried: Set<String>, gap: WorkshopBar.Gap?) -> WorkshopTray {
        WorkshopTray(
            rows: pocketSections.compactMap { section in rows.first { $0.section == section } },
            widths: widths,
            open: isAlwaysHiddenOpen ? [.alwaysHidden] : [],
            metrics: WorkshopTray.Metrics(barHeight: barHeight, stageWidth: stageFrame.width, textSize: textSize),
            carried: carried,
            gap: gap
        )
    }

    // MARK: Dropping

    /// Where a drag over the Pocket lands: in the tray, on the bar's band, in a list, or nowhere, which takes it back.
    /// The stage around the tray hides nothing here.
    func pocketTarget(at point: CGPoint, carried: Set<String>) -> WorkshopDrag.Target {
        if showsTray {
            let tray = tray(carried: [], gap: nil)
            let origin = tray.origin(hangingFrom: trayAnchor)
            if let slot = tray.slot(at: CGPoint(x: point.x - origin.x, y: point.y - origin.y), carried: carried) {
                return .collection(slot)
            }
        }
        if let onBar = WorkshopDrag.barTarget(at: point, stage: stageFrame, barHeight: barHeight, barMinX: barMinX, bar: bar) {
            return onBar
        }
        guard !showsTray else { return .none }
        let sections = Set(pocketSections)
        let slot = WorkshopPocket.slot(
            at: point,
            areas: dropAreas.filter { sections.contains($0.key) },
            cells: pocketCells(in:),
            carried: carried
        )
        return slot.map(WorkshopDrag.Target.collection) ?? .none
    }

    private func pocketCells(in section: MenuBarSectionName) -> [WorkshopPocket.Cell] {
        let frames = cellFrames[section] ?? [:]
        return pocketApps(in: section).compactMap { app in frames[app.id].map { WorkshopPocket.Cell(id: app.id, frame: $0) } }
    }

    /// Where the drag would land in section, while it is over the section's part of the Pocket and something can land.
    func pocketDrop(in section: MenuBarSectionName) -> WorkshopBar.Slot? {
        guard let drag, case let .collection(slot) = drag.target, slot.section == section, drag.accepts(drag.target) else { return nil }
        return slot
    }

    /// Whether section's list takes any app the drag carries, so it can be marked as a place to let go.
    func pocketAccepts(in section: MenuBarSectionName) -> Bool {
        drag?.accepts(.collection(WorkshopBar.Slot(section: section, before: nil))) ?? false
    }

    /// A drag that rests on the folded Always Hidden row opens it, as a folder opens under a drag in Finder.
    func springOpen(under target: WorkshopDrag.Target) {
        spring?.cancel()
        guard case let .collection(slot) = target, slot.section == .alwaysHidden, !isAlwaysHiddenOpen else { return }
        let delay = environment.springDelay
        spring = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, drag?.target == target else { return }
            withThawAnimation(ThawMotion.settle) {
                fold.open()
            }
        }
    }

    /// Where the views laid out a list, nil once it is gone.
    func place(_ section: MenuBarSectionName, at frame: CGRect?) {
        dropAreas[section] = frame
    }

    /// Where the views laid out an app's row in a list, nil once it is gone.
    func place(cell id: String, in section: MenuBarSectionName, at frame: CGRect?) {
        cellFrames[section, default: [:]][id] = frame
    }
}
