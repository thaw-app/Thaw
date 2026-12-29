//
//  MenuBarWindowContactMonitor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import ThawConcurrency

/// Keeps track of which displays have a window touching their menu bar, from what the window server announces.
/// A burst of announcements, as while a window is dragged, is answered with one read every batchInterval.
/// Nothing runs while no window changes.
@MainActor
@Observable
final class MenuBarWindowContactMonitor {
    enum Signal: Sendable {
        /// A window appeared that isn't followed yet.
        case windowCreated
        case windowChanged
        /// Many windows change at once and keep moving for a while, as after a Space switch or Mission Control.
        case screenSwitched
    }

    /// What the monitor asks of macOS.
    struct Source {
        var allWindows: @Sendable () async -> [WindowInfo]
        var windowsOnScreen: @Sendable () async -> [WindowInfo]
        /// Asks for announcements about these windows only; an empty list ends them.
        var follow: @MainActor ([CGWindowID]) -> Void
        /// Reports signals until the token is released.
        var signals: @MainActor (@escaping @MainActor (Signal) -> Void) -> AnyCancellable
        var touches: @MainActor ([WindowInfo]) -> [CGDirectDisplayID: Bool]
        var sleep: @MainActor (Duration) async throws -> Void
    }

    static let batchInterval = Duration.milliseconds(200)
    /// A Space switch or display change has settled by now, so a read then corrects one made halfway.
    static let settleInterval = Duration.seconds(1)
    /// How often a failed read is repeated before the next signal has to ask for one.
    static let maxRetries = 3

    /// Whether a window touches each display's menu bar. A display that hasn't been read is missing.
    private(set) var touches: [CGDirectDisplayID: Bool] = [:]

    @ObservationIgnored private let source: Source
    @ObservationIgnored private var signals: AnyCancellable?
    @ObservationIgnored private var pending: Set<Signal> = []
    /// Stays set after a failed read, so the next one tries again.
    @ObservationIgnored private var needsFollowing = false
    @ObservationIgnored private let reads = TaskSlot()
    @ObservationIgnored private let settling = TaskSlot()

    init(source: Source = .live) {
        self.source = source
    }

    func update(wanted: Bool) {
        guard wanted != (signals != nil) else { return }
        if wanted {
            signals = source.signals { [weak self] in self?.note($0) }
            note(.windowCreated)
            note(.screenSwitched)
        } else {
            signals = nil
            reads.cancel()
            settling.cancel()
            pending = []
            source.follow([])
            touches = [:]
        }
    }

    /// Does nothing while the monitor isn't wanted.
    func note(_ signal: Signal) {
        guard signals != nil else { return }
        pending.insert(signal)
        if signal == .screenSwitched {
            settling.replace { [weak self, sleep = source.sleep] _ in
                guard await (try? sleep(Self.settleInterval)) != nil else { return }
                self?.note(.windowChanged)
            }
        }
        // A read under way picks up what arrives meanwhile, so a steady stream of signals can't put it off.
        guard !reads.isRunning else { return }
        reads.replace { [weak self] ticket in await self?.readPending(ticket) }
    }

    private func readPending(_ ticket: TaskSlot.Ticket) async {
        var retries = 0
        while !pending.isEmpty {
            // The first read doesn't wait, so a look that should be clear barely shows.
            let delay = touches.isEmpty && retries == 0 ? .zero : Self.batchInterval
            guard await (try? source.sleep(delay)) != nil, reads.isCurrent(ticket) else { return }
            let due = pending
            pending = []
            needsFollowing = needsFollowing || due.contains(.windowCreated)
            if needsFollowing {
                // Followed before the read below, so no change falls between the two.
                let windows = await source.allWindows()
                guard reads.isCurrent(ticket) else { return }
                let ordinary = windows.filter { $0.layer == Int(CGWindowLevelForKey(.normalWindow)) }.map(\.windowID)
                // Following none would end the announcements.
                if !ordinary.isEmpty {
                    source.follow(ordinary)
                    needsFollowing = false
                }
            }
            let windows = await source.windowsOnScreen()
            guard reads.isCurrent(ticket) else { return }
            // The desktop always has windows, so an empty list is a failed read.
            guard !windows.isEmpty else {
                if retries < Self.maxRetries {
                    retries += 1
                    pending.insert(.windowChanged)
                }
                continue
            }
            retries = 0
            let latest = source.touches(windows)
            if latest != touches {
                touches = latest
            }
        }
    }
}
