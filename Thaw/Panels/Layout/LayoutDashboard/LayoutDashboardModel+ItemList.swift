//
//  LayoutDashboardModel+ItemList.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import ThawUI

/// What the item list's keys and checkbox drags do. The pane passes the rows it shows and whether they can move.
extension LayoutDashboardModel {
    func followSectionChanges(_ changes: AnyPublisher<Void, Never>) {
        motion.followSectionChanges(changes) { [weak self] in
            guard let self else { return }
            membershipRevision &+= 1
            motion.revealPending()
        }
    }

    // MARK: Checkbox sweep

    private func sweepRows(_ rows: [LayoutItemListRow], isEditable: Bool, appState: AppState) -> [LayoutCheckboxSweep.Row] {
        let experimental = appState.settings.layout.enableExperimentalSystemItemHiding
        return rows.map { row in
            let lock = LayoutItemVisibility.lockReason(for: row.item, in: row.section, experimentalSystemItemHiding: experimental)
            return LayoutCheckboxSweep.Row(
                id: row.id,
                span: motion.rowSpans[row.id],
                isShown: LayoutItemVisibility.isShown(row.section),
                isLocked: !isEditable || lock != nil
            )
        }
    }

    func sweepChanged(from rowID: String, to y: CGFloat, rows: [LayoutItemListRow], isEditable: Bool, appState: AppState) {
        let step = motion.stepSweep(from: rowID, to: y, rows: sweepRows(rows, isEditable: isEditable, appState: appState))
        if step.didStart {
            motion.startAutoscroll(pointer: { contentY in
                // The rows' spans start inside the list's padding.
                self.sweepChanged(from: rowID, to: contentY - ThawSpacing.base, rows: rows, isEditable: isEditable, appState: appState)
            })
        }
        if step.reachedRow {
            ThawHaptics.play(.snap)
        }
    }

    /// Selects the rows the sweep changes and moves them in one batch, so one undo puts them back.
    func sweepEnded(rows: [LayoutItemListRow], isEditable: Bool, appState: AppState) {
        defer { motion.sweep = nil }
        guard let release = motion.sweep?.release(in: sweepRows(rows, isEditable: isEditable, appState: appState)) else { return }
        ThawHaptics.play(.land)
        motion.noteBatchSweepEnded()
        selection.select(release.ids)
        LayoutItemVisibility.moveSelection(
            to: release.target ? .visible : .hidden,
            selection: selection,
            appState: appState,
            onMoved: { self.motion.noteMoved($0) }
        )
    }

    // MARK: Keys

    /// Carries out a key's command; false lets the key through. scrollTo brings the row a step lands on into view.
    func perform(
        _ command: LayoutItemListCommand,
        extends: Bool,
        rows: [LayoutItemListRow],
        isEditable: Bool,
        appState: AppState,
        scrollTo: (String) -> Void
    ) -> Bool {
        switch command {
        case let .step(delta):
            go(LayoutItemList.step(from: stepStart(), by: delta, in: rows), extends: extends, rows: rows, scrollTo: scrollTo)
        case let .page(direction):
            go(LayoutItemList.step(from: stepStart(), by: direction * pageSize, in: rows), extends: extends, rows: rows, scrollTo: scrollTo)
        case let .edge(first):
            go(first ? rows.first : rows.last, extends: extends, rows: rows, scrollTo: scrollTo)
        case .selectAll:
            selectAll(rows)
        case .showEditor:
            showEditorForSelection()
        case .menu:
            popUpMenu(isEditable: isEditable)
        case .escape:
            escape()
        case .undo, .redo, .nudge, .adjacentSection, .sectionNumber:
            change(command, isEditable: isEditable, appState: appState)
        }
    }

    /// The window's own key handler takes Escape first; this covers a responder it reads as typing.
    private func escape() -> Bool {
        if filterText.isEmpty {
            NSApp.keyWindow?.performClose(nil)
        } else {
            filterText = ""
        }
        return true
    }

    private func selectAll(_ rows: [LayoutItemListRow]) -> Bool {
        selection.selectAll(among: Set(rows.map(\.id)))
        return true
    }

    private func showEditorForSelection() -> Bool {
        guard selection.anchorItemID != nil else { return false }
        sidePane = .item
        return true
    }

    private func popUpMenu(isEditable: Bool) -> Bool {
        guard isEditable, let id = selection.anchorItemID else { return false }
        anchors.popUpMenu(for: id)
        return true
    }

    /// Keys that change the layout. Away from the target they're taken and do nothing, so they
    /// can't reach anything behind the list.
    private func change(_ command: LayoutItemListCommand, isEditable: Bool, appState: AppState) -> Bool {
        guard isEditable else { return true }
        let actions = LayoutItemListActions(selection: selection, appState: appState, onMoved: { self.motion.noteMoved($0) })
        switch command {
        case .undo: appState.layoutUndo.undo()
        case .redo: appState.layoutUndo.redo()
        case let .nudge(left): actions.nudge(left: left)
        case let .adjacentSection(up): actions.moveToAdjacentSection(up: up)
        case let .sectionNumber(number): actions.moveToSection(number: number)
        default: return false
        }
        return true
    }

    /// Where the next keyboard step starts; see LayoutItemList.stepStart.
    private func stepStart() -> String? {
        LayoutItemList.stepStart(head: keyboardHead, anchor: selection.anchorItemID, changeCount: selection.changeCount)
    }

    private func go(_ row: LayoutItemListRow?, extends: Bool, rows: [LayoutItemListRow], scrollTo: (String) -> Void) -> Bool {
        guard let row else { return false }
        selection.click(row.id, in: row.section, kind: extends ? .extend : .replace, among: Set(rows.map(\.id)))
        keyboardHead = (row.id, selection.changeCount)
        scrollTo(row.id)
        return true
    }
}
