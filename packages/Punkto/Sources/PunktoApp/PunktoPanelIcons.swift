//
//  PunktoPanelIcons.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// What an app in the panel shows and does, the same as a row or as an icon.
struct PanelAppActions {
    let isSelected: Bool
    let isFocused: Bool
    /// The apps dragging this one carries: the whole selection when it's in it.
    let moving: [String]
    let moveTitle: String
    /// Why the row can't be hidden: one of Apple's own items macOS keeps, or any of them under Native. Nil when it can.
    let lockReason: String?
    let select: (LayoutSelection.Click) -> Void
    let move: () -> Void
    /// Reorders: the apps dropped on this one go in its list, before it. False when none of them could go,
    /// so the drag slides back.
    let reorder: ([String]) -> Bool
    let nudge: (Int) -> Void

    var canMove: Bool {
        lockReason == nil
    }

    /// Splits a drag's payloads into the bundle IDs it carries.
    static func ids(in payloads: [String]) -> [String] {
        payloads.flatMap { $0.split(separator: PanelDropList<EmptyView>.separator).map(String.init) }
    }
}

/// The icon layout's grid: as many icons as fit the panel's width, left to right.
enum PanelIconMetrics {
    static let cell: CGFloat = 32
    static let gap = ThawSpacing.hairline
    static let perRow = Int((PanelMetrics.width - 2 * ThawSpacing.inset + gap) / (cell + gap))

    static var columns: [GridItem] {
        Array(repeating: GridItem(.fixed(cell), spacing: gap), count: perRow)
    }

    static func rows(_ count: Int) -> Int {
        (count + perRow - 1) / perRow
    }

    /// Up or Down over the icons, as a step through Visible then Hidden: the same column a row away,
    /// into the other list past an edge, and the last icon when that row is shorter.
    static func verticalStep(from index: Int, down: Bool, visible: Int, hidden: Int, perRow: Int = perRow) -> Int {
        let inVisible = index < visible
        let position = inVisible ? index : index - visible
        let count = inVisible ? visible : hidden
        let row = position / perRow
        let column = position % perRow
        let lastRow = (count - 1) / perRow
        let target: Int = if down, row < lastRow {
            (inVisible ? 0 : visible) + min(position + perRow, count - 1)
        } else if !down, row > 0 {
            index - perRow
        } else if down, inVisible, hidden > 0 {
            visible + min(column, hidden - 1)
        } else if !down, !inVisible, visible > 0 {
            min((visible - 1) / perRow * perRow + column, visible - 1)
        } else {
            index
        }
        return target - index
    }
}

/// An app in the icon layout: its icon, with its name on hover. It selects, drags, takes drops and
/// moves the same way a row does.
struct PanelAppIcon: View {
    let app: HideableApp
    let actions: PanelAppActions
    @State private var isHovered = false
    @State private var isTargeted = false

    var body: some View {
        AppIconView(app: app)
            .frame(width: PanelIconMetrics.cell, height: PanelIconMetrics.cell)
            .background(RowHighlight(
                isHovered: isHovered,
                isSelected: actions.isSelected,
                isFocused: actions.isFocused,
                horizontalInset: 0
            ))
            .contentShape(Rectangle())
            .help(actions.lockReason.map { "\(app.name)\n\($0)" } ?? app.name)
            .onHover { isHovered = $0 }
            .onTapGesture {
                let flags = NSEvent.modifierFlags
                actions.select(LayoutSelection.Click(command: flags.contains(.command), shift: flags.contains(.shift)))
            }
            .draggable(actions.moving.joined(separator: String(PanelDropList<EmptyView>.separator))) {
                if actions.moving.count > 1 {
                    Text("\(actions.moving.count) Apps", bundle: .module)
                } else {
                    HStack(spacing: ThawSpacing.base) {
                        AppIconView(app: app)
                        Text(verbatim: app.name)
                    }
                }
            }
            .overlay(alignment: .leading) {
                // Where the dragged apps will land: just before this icon.
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 2)
                    .padding(.vertical, ThawSpacing.tight)
                    .offset(x: -1 - PanelIconMetrics.gap / 2)
                    .opacity(isTargeted ? 1 : 0)
            }
            .dropDestination(for: String.self) { payloads, _ in
                actions.reorder(PanelAppActions.ids(in: payloads))
            } isTargeted: {
                isTargeted = $0
            }
            .contextMenu {
                Button(actions.moveTitle, action: actions.move)
                    .disabled(!actions.canMove)
                Divider()
                Button(LocalizedStringResource("Move Left", bundle: .module)) { actions.nudge(-1) }
                Button(LocalizedStringResource("Move Right", bundle: .module)) { actions.nudge(1) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: app.name))
            .accessibilityHint(Text(verbatim: actions.lockReason ?? ""))
            .accessibilityAddTraits(actions.isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(named: Text(actions.moveTitle), actions.move)
    }
}

extension PunktoModel {
    /// Up or Down in the icon layout, as a step for moveFocus. With nothing focused it starts at an end.
    func iconRowStep(down: Bool) -> Int {
        let order = visibleApps + hiddenApps
        guard let current = (focusedApp ?? selection.anchor?.itemID).flatMap({ id in order.firstIndex { $0.bundleID == id } })
        else { return down ? 1 : -1 }
        return PanelIconMetrics.verticalStep(from: current, down: down, visible: visibleApps.count, hidden: hiddenApps.count)
    }
}
