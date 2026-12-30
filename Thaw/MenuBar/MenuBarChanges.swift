//
//  MenuBarChanges.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import PlatformRuntimeKit

/// The kit's one reader of the bar's changes, paused with the rest of Thaw's idle work.
@MainActor
enum MenuBarChanges {
    typealias Follow = MenuBarChangeFeed.Follow

    static let feed: MenuBarChangeFeed = {
        let feed = MenuBarChangeFeed.shared
        feed.isPaused = !IdleGate.shared.mayRunIdleWork
        gate = IdleGate.shared.subscribe { feed.isPaused = !$0 }
        return feed
    }()

    private static var gate: AnyCancellable?
}
