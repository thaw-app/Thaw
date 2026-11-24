//
//  SeamDiagnosticLines.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Seam: lines 19-30 and 50-64 of Thaw's Utilities/DiagnosticLines.swift, verbatim (boundaryRepair only).
nonisolated enum DiagnosticLines {
    /// Why a reveal's boundary check found an item out of its section, with the frames it compared.
    static func boundaryRepair(
        item: String,
        itemX: CGFloat,
        section: String,
        hiddenDividerX: CGFloat,
        alwaysHiddenDividerX: CGFloat?,
        revealed: String
    ) -> String {
        "boundary repair: \(item) at x=\(itemX) is not in \(section) (hidden divider x=\(hiddenDividerX), " +
            "always hidden x=\(alwaysHiddenDividerX.map { "\($0)" } ?? "none"), revealed \(revealed))"
    }
}

nonisolated extension DiagnosticLines {
    static func boundaryRepair(
        _ item: MenuBarItem,
        section: MenuBarSection.Name,
        controlItems: ControlItemPair,
        revealed: MenuBarSection.Name
    ) -> String {
        boundaryRepair(
            item: item.logString,
            itemX: item.bounds.midX,
            section: section.logString,
            hiddenDividerX: controlItems.hidden.bounds.midX,
            alwaysHiddenDividerX: controlItems.alwaysHidden?.bounds.midX,
            revealed: revealed.logString
        )
    }
}
