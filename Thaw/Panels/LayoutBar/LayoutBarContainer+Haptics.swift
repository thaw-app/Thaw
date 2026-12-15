//
//  LayoutBarContainer+Haptics.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension LayoutBarContainer {
    /// A drag reaching this bar, with a tap when it came from another section.
    func handleDragEntered(_ draggingInfo: NSDraggingInfo) -> NSDragOperation {
        noteDragEntered(handleDrag(draggingInfo, phase: .entered))
    }

    /// Returns the operation unchanged, with a tap that says whether this bar takes the drag.
    func noteDragEntered(_ operation: NSDragOperation) -> NSDragOperation {
        LayoutDragHaptics.enter(section, accepts: !operation.isEmpty)
        return operation
    }
}
