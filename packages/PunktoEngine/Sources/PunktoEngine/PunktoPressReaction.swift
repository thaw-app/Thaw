//
//  PunktoPressReaction.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// Whether an app reacted to a press on its item, by Thaw's rule. Make one before the press.
public nonisolated struct PunktoPressReaction: Sendable {
    private let before: ClickReactionVerifier.Snapshot

    public init(item: MenuBarModel.MenuBarItem?, pid: pid_t) {
        before = item.map { ClickReactionVerifier.snapshot(for: $0, alsoWatching: pid) } ?? ClickReactionVerifier.Snapshot(
            pids: [pid],
            itemWindowID: kCGNullWindowID,
            itemBounds: .zero,
            itemWindowWasOnScreen: false,
            onScreenWindowIDs: Set(Bridging.getWindowList(option: .onScreen))
        )
    }

    /// Returns as soon as the app reacts, or false once a slow one has had the time Thaw gives it.
    public func wait() async -> Bool {
        await ClickReactionVerifier.verifyAllowingLateOpen(against: before).didReact
    }
}
