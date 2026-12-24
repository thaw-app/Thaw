//
//  ClickPointer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// The pointer actions a synthetic click performs, replaceable in tests.
struct ClickPointer {
    var warp: (CGPoint) -> Void
    /// Returns whether a mouse-moved event was posted.
    var move: (CGPoint) -> Bool
    var hide: () -> Void
    var show: () -> Void
    /// Lets the Window Server take the warp before events are posted.
    var settle: () async -> Void

    static func live(settle: @escaping () async -> Void) -> ClickPointer {
        ClickPointer(
            warp: { MouseHelpers.warpCursor(to: $0) },
            move: { MouseHelpers.postMouseMoved(to: $0) },
            hide: { MouseHelpers.hideCursor() },
            show: { MouseHelpers.showCursor() },
            settle: settle
        )
    }
}

extension MenuBarItemManager {
    /// Parks the hidden pointer on point for body, then puts it back at restore however body ends.
    static func withPointerParked(
        at point: CGPoint,
        restoringTo restore: CGPoint,
        pointer: ClickPointer,
        body: () async throws -> Void
    ) async throws {
        pointer.warp(point)
        await pointer.settle()
        pointer.hide()
        do {
            // Checked only once the restore is in place, so a cancelled click still puts the pointer back.
            try Task.checkCancellation()
            try await body()
        } catch {
            await returnPointer(to: restore, pointer: pointer)
            throw error
        }
        await returnPointer(to: restore, pointer: pointer)
    }

    /// A warp alone makes no event, so the item's app never sees the pointer leave and its tooltip stays up.
    private static func returnPointer(to restore: CGPoint, pointer: ClickPointer) async {
        _ = pointer.move(restore)
        pointer.warp(restore)
        // The cursor stays hidden until the Window Server has taken the move and the warp.
        await pointer.settle()
        pointer.show()
    }
}
