//
//  IconPaneUndo.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// The pane's last move, said the way Layout announces it, with the moves that take it back.
nonisolated struct IconPaneUndo: Equatable {
    /// How long the pane offers the undo.
    static let lifetime = Duration.seconds(6)

    let id = UUID()
    /// A line per section the move sent items to.
    let summary: String
    /// Run in order, they put each moved item back where the bar had it.
    let restoring: [LayoutBatchMove]

    /// The undo for the moves that landed, worked out from the bar as it was before them. Nil when none landed.
    init?(landed: [LayoutBatchMove], before snapshot: LayoutBatchMoveSnapshot) {
        guard !landed.isEmpty else { return nil }
        summary = landed.map { LayoutSelectionModel.movedAnnouncement(count: $0.itemIDs.count, to: $0.section) }.joined(separator: "\n")
        restoring = Self.restoring(Set(landed.flatMap(\.itemIDs)), in: snapshot)
    }

    /// A move per run of moved items in each section, back after the item before the run, or at the section's
    /// start. The items before a run stayed where they were, so the runs can go back in any order.
    static func restoring(_ moved: Set<String>, in snapshot: LayoutBatchMoveSnapshot) -> [LayoutBatchMove] {
        MenuBarSectionName.allCases.flatMap { section in
            var moves = [LayoutBatchMove]()
            var run = [String]()
            var anchor: String?
            func endRun() {
                guard !run.isEmpty else { return }
                moves.append(LayoutBatchMove(itemIDs: run, section: section, placement: anchor.map(LayoutBatchMove.Placement.after) ?? .start))
                run = []
            }
            for entry in snapshot.sections[section] ?? [] {
                if moved.contains(entry.id) {
                    run.append(entry.id)
                    continue
                }
                endRun()
                // Items go back beside an app's item, not beside Thaw's own.
                if !entry.isControlItem {
                    anchor = entry.id
                }
            }
            endRun()
            return moves
        }
    }
}

extension IconPane {
    /// Runs moves and then offers to undo the ones that landed.
    func move(_ moves: [LayoutBatchMove], names: [String: String]) {
        let before = state.content.snapshot
        let number = state.startMove()
        Task {
            let landed = await source.move(moves, names)
            state.offer(IconPaneUndo(landed: landed, before: before), forMove: number)
        }
    }

    /// The row's Undo and ⌘Z: the items go back through the move path, and the row goes.
    func undoLastMove() {
        guard let undo = state.takeUndo() else { return }
        source.undo(undo.restoring)
    }
}
