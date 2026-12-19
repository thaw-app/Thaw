//
//  WorkshopTray.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawUI

/// The Pocket's tray, hanging from the stage's bar at its trailing end: the hidden sections' apps as the bar draws
/// them, in menu bar order, in rows that wrap. Hidden is on top, Always Hidden folds under a hairline while that
/// section is on, and a line at the foot names an app. Laid out from the tray's top leading corner, each row ending at
/// the tray's trailing side.
nonisolated struct WorkshopTray: Equatable {
    /// Between the tray and the stage's trailing edge, and under it at the foot of a stage it makes taller.
    static let margin = ThawSpacing.base
    /// Between the tray's sides and its pictures.
    static let padding = ThawSpacing.base
    static let topInset: CGFloat = 4
    static let bottomInset = ThawSpacing.tight
    static let separator: CGFloat = 1
    /// Around a picture in its row.
    static let rowPadding: CGFloat = 6
    /// A line of the tray's text at the default text size: the folded row's and the name line's.
    static let line: CGFloat = 16
    /// The narrowest the tray's content gets at the default text size, so its words fit beside a few apps.
    static let minWidth: CGFloat = 120

    /// What the tray is laid out for.
    struct Metrics: Equatable {
        let barHeight: CGFloat
        /// The widest the tray grows, edge to edge, before its rows wrap: no further than the bar's solid part, clear
        /// of the fade at its leading end.
        let maxWidth: CGFloat
        let line: CGFloat
        let minWidth: CGFloat

        init(barHeight: CGFloat, stageWidth: CGFloat, textSize: ThawTextSize = .default) {
            self.barHeight = barHeight
            line = textSize.scaled(WorkshopTray.line)
            minWidth = textSize.scaled(WorkshopTray.minWidth)
            maxWidth = max(stageWidth * (1 - WorkshopBar.fadeShare) - WorkshopTray.margin, minWidth + 2 * WorkshopTray.padding)
        }

        var rowHeight: CGFloat {
            barHeight + WorkshopTray.rowPadding
        }

        var foldHeight: CGFloat {
            line + 2 * ThawSpacing.tight
        }
    }

    /// A hidden section's part of the tray, which a drop on it lands in.
    struct Zone: Equatable {
        let section: MenuBarSectionName
        /// From the tray's top, or the hairline above it, to the next hairline or the tray's foot.
        let frame: CGRect
        /// Its folded row, for a section that folds.
        let fold: CGRect?
        /// Top to bottom, none while it is folded, and one with no apps while it holds none.
        let rows: [Row]
        /// Whether it shows no app and no room for one, so the tray says where to drag one.
        let isEmpty: Bool
    }

    /// One row of a section's apps, left to right.
    struct Row: Equatable {
        let minY: CGFloat
        let ids: [String]
    }

    /// An app's picture and where it is drawn. A carried app keeps its place with no width, so its view and its
    /// gesture stay.
    struct Entry: Equatable, Identifiable {
        let id: String
        let section: MenuBarSectionName
        let frame: CGRect
    }

    let metrics: Metrics
    let size: CGSize
    let zones: [Zone]
    /// In menu bar order: Hidden's apps, then Always Hidden's while it is open.
    let entries: [Entry]
    /// The line at the foot that names an app.
    let nameLine: CGRect

    /// Rows holds the hidden sections' apps, Hidden first. A section after the first is folded unless open holds it.
    /// The gap is the room a drag would land in.
    init(
        rows: [WorkshopRow],
        widths: [String: CGFloat],
        open: Set<MenuBarSectionName>,
        metrics: Metrics,
        carried: Set<String> = [],
        gap: WorkshopBar.Gap? = nil
    ) {
        let room = metrics.maxWidth - 2 * Self.padding
        let lines = rows.enumerated().map { index, row in
            index == 0 || open.contains(row.section) ? Self.lines(of: row, widths: widths, carried: carried, gap: gap, room: room) : nil
        }
        let widest = lines.compactMap(\.self).joined().map { Self.width(of: $0) }.max() ?? 0
        let width = min(max(widest, metrics.minWidth), room) + 2 * Self.padding
        var y = Self.topInset
        var tops = [CGFloat]()
        var folds = [CGRect?]()
        var placed = [[Row]]()
        var entries = [Entry]()
        for (index, row) in rows.enumerated() {
            tops.append(index == 0 ? 0 : y)
            folds.append(index == 0 ? nil : CGRect(x: 0, y: y + Self.separator, width: width, height: metrics.foldHeight))
            y = folds[index]?.maxY ?? y
            var shown = [Row]()
            for line in lines[index] ?? [] {
                entries += Self.entries(of: line, in: row.section, endingAt: width - Self.padding, top: y, metrics: metrics)
                shown.append(Row(minY: y, ids: line.compactMap(\.id)))
                y += metrics.rowHeight
            }
            placed.append(shown)
        }
        nameLine = CGRect(x: 0, y: y, width: width, height: metrics.line)
        size = CGSize(width: width, height: nameLine.maxY + Self.bottomInset)
        // The foot reads as part of the last section, so a drop there lands in it.
        let bottoms = Array(tops.dropFirst()) + [size.height]
        zones = rows.indices.map { index in
            Zone(
                section: rows[index].section,
                frame: CGRect(x: 0, y: tops[index], width: width, height: bottoms[index] - tops[index]),
                fold: folds[index],
                rows: placed[index],
                isEmpty: lines[index]?.joined().allSatisfy { $0.width == 0 } ?? false
            )
        }
        self.metrics = metrics
        self.entries = entries
    }

    /// A line's apps packed to end at trailing, each picture in the middle of its row.
    private static func entries(of line: [WorkshopTrayItem], in section: MenuBarSectionName, endingAt trailing: CGFloat, top: CGFloat, metrics: Metrics) -> [Entry] {
        var x = trailing - width(of: line)
        return line.compactMap { item in
            defer { x += item.width }
            return item.id.map { Entry(id: $0, section: section, frame: CGRect(x: x, y: top + rowPadding / 2, width: item.width, height: metrics.barHeight)) }
        }
    }

    private static func width(of line: [WorkshopTrayItem]) -> CGFloat {
        line.reduce(0) { $0 + $1.width }
    }

    /// A row's apps at their widths, a carried one at none, with the gap where the drag would land, broken into lines
    /// no wider than room. An empty row is one empty line.
    private static func lines(of row: WorkshopRow, widths: [String: CGFloat], carried: Set<String>, gap: WorkshopBar.Gap?, room: CGFloat) -> [[WorkshopTrayItem]] {
        var items = row.ids.map { id in
            WorkshopTrayItem(id: id, width: carried.contains(id) ? 0 : min(widths[id] ?? WorkshopBar.fallbackWidth, room))
        }
        if let gap, gap.slot.section == row.section {
            let index = gap.slot.before.flatMap { row.ids.firstIndex(of: $0) } ?? items.endIndex
            items.insert(WorkshopTrayItem(id: nil, width: min(gap.width, room)), at: index)
        }
        var lines = [[WorkshopTrayItem]()]
        var used: CGFloat = 0
        for item in items {
            if used > 0, used + item.width > room {
                lines.append([])
                used = 0
            }
            lines[lines.count - 1].append(item)
            used += item.width
        }
        return lines
    }

    /// The apps in the order the keys step along.
    var order: [String] {
        entries.map(\.id)
    }

    /// The tray's top leading corner, in the stage's space, for a tray hanging from anchor, its top trailing corner.
    func origin(hangingFrom anchor: CGPoint) -> CGPoint {
        CGPoint(x: anchor.x - size.width, y: anchor.y)
    }

    /// The stage's height with the tray under its bar: tall enough to hold it, and never shorter than without it.
    var stageHeight: CGFloat {
        max(WorkshopStage.height, metrics.barHeight + size.height + Self.margin)
    }

    /// Where a drop at point lands: in the section whose part of the tray holds it, before the app it is on or the
    /// next one on that app's trailing half, past a row's last app before the next row's first, and at the section's
    /// end anywhere away from its apps. A carried app keeps no place, so a drop on it goes back where it was. Read on
    /// the tray as it was before the drag, so the room a drag makes never moves the place it opens at. Nil off the tray.
    func slot(at point: CGPoint, carried: Set<String>) -> WorkshopBar.Slot? {
        guard (0 ..< size.width).contains(point.x),
              let zone = zones.first(where: { ($0.frame.minY ..< $0.frame.maxY).contains(point.y) })
        else { return nil }
        let end = WorkshopBar.Slot(section: zone.section, before: nil)
        guard let row = zone.rows.first(where: { ($0.minY ..< $0.minY + metrics.rowHeight).contains(point.y) }) else { return end }
        guard let leading = row.ids.first.flatMap(frame(of:))?.minX, point.x >= leading else { return end }
        let staying = row.ids.filter { !carried.contains($0) }
        if let next = staying.first(where: { (frame(of: $0)?.midX ?? 0) > point.x }) {
            return WorkshopBar.Slot(section: zone.section, before: next)
        }
        let all = zone.rows.flatMap(\.ids).filter { !carried.contains($0) }
        guard let last = staying.last, let index = all.firstIndex(of: last), all.indices.contains(index + 1) else { return end }
        return WorkshopBar.Slot(section: zone.section, before: all[index + 1])
    }

    /// The app in the row above or below id's nearest it across, or nil from the top or bottom row.
    func neighbour(of id: String, _ step: WorkshopSelection.Step) -> String? {
        let rows = zones.flatMap(\.rows).filter { !$0.ids.isEmpty }
        guard let index = rows.firstIndex(where: { $0.ids.contains(id) }), let from = frame(of: id)?.midX else { return nil }
        let target = switch step {
        case .up: index - 1
        case .down: index + 1
        case .left, .right: index
        }
        guard target != index, rows.indices.contains(target) else { return nil }
        return rows[target].ids.min { abs((frame(of: $0)?.midX ?? 0) - from) < abs((frame(of: $1)?.midX ?? 0) - from) }
    }

    /// The app the name line names: the one under the pointer, else the selection's lead, while it is in the tray.
    func named(pointer: String?, lead: String?) -> String? {
        [pointer, lead].lazy.compactMap(\.self).first { id in entries.contains { $0.id == id } }
    }

    func frame(of id: String) -> CGRect? {
        entries.first { $0.id == id }?.frame
    }
}

/// What takes room in a row of the tray: an app, or with no ID the room a drag would land in.
private nonisolated struct WorkshopTrayItem {
    let id: String?
    let width: CGFloat
}
