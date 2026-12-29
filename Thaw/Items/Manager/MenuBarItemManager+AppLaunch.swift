//
//  MenuBarItemManager+AppLaunch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import AsyncAlgorithms
import Combine
import Foundation
import MenuBarModel

extension MenuBarItemManager {
    /// A launch refreshes the cache to find new items and puts a relaunched app's items back in their
    /// sections. A quit drops the app's items and refreshes. Both debounce to a second, and an app
    /// with nothing to do with the menu bar causes neither.
    func watchAppLaunchesAndExits() -> AnyCancellable {
        let (launches, launched) = AsyncStream<Void>.makeStream()
        let (exits, exited) = AsyncStream<Void>.makeStream()
        let arrivals = LaunchedApps()
        let watch = RunningApplicationsWatch { [weak self] change in
            var lostItems = false
            for app in change.terminated {
                if self?.ownsMenuBarItems(app) == true { lostItems = true }
                // At once, so a relaunch re-reads the icon and Layout drops the rows without waiting.
                OverflowFallbackIcon.forgetIcon(forPID: app.processIdentifier)
                ItemPressWatch.noteQuit(pid: app.processIdentifier)
                self?.noteDoubledItems(afterExitOf: app.processIdentifier)
                self?.purgeItemsOwnedBy(app)
            }
            // Noted as they arrive: the refresh is debounced, and keeping only the last launch of a
            // burst lost a tracked relaunch that an unrelated app followed within the second.
            for app in change.launched {
                self?.noteAppLaunched(bundleID: app.bundleIdentifier, processIdentifier: app.processIdentifier)
            }
            if !change.launched.isEmpty {
                arrivals.add(change.launched)
                launched.yield()
            }
            if lostItems { exited.yield() }
        }
        let launchTask = Task { @MainActor [weak self] in
            for await _ in launches.debounce(for: .seconds(1)) {
                await self?.refreshForLaunchedApps(arrivals.take())
            }
        }
        let exitTask = Task { @MainActor [weak self] in
            for await _ in exits.debounce(for: .seconds(1)) {
                Self.diagLog.debug("App terminated, refreshing cache")
                // Not gated on the window list: an item published only as an AXExtrasMenuBar child owns
                // no window, so its app can quit without changing it.
                await self?.cacheItemsRegardless()
            }
        }
        return AnyCancellable {
            withExtendedLifetime(watch) {
                launched.finish()
                exited.finish()
                launchTask.cancel()
                exitTask.cancel()
            }
        }
    }

    /// Logs a launch and settles the bar when it is a relaunch of an app Thaw tracks an item for.
    func noteAppLaunched(bundleID: String?, processIdentifier: pid_t?) {
        Self.diagLog.debug("App launched\(bundleID.map { " (\($0))" } ?? "")")
        if let bundleID, let processIdentifier {
            ownerPurge.noteLaunched(bundleID, processIdentifier: processIdentifier)
        }
        if let settle = launchSettle(bundleID: bundleID) {
            barSettling.note(settle)
        }
    }

    private func launchSettle(bundleID: String?) -> BarSettling.Disturbance? {
        let isNoShow = bundleID.map(CacheSightings.shared.launchesWithoutItem) == true
        return Self.launchSettle(bundleID: bundleID, knownIdentifiers: knownItemIdentifiers, isNoShow: isNoShow)
    }

    /// Handles tracked apps the liveness check found running again as launches with no notice:
    /// settles on each and rescans. Their hidden items come back from their conceal snapshots.
    func noteAppsRunningAgain(_ bundleIDs: Set<String>) {
        guard !bundleIDs.isEmpty else { return }
        for bundleID in bundleIDs.sorted() {
            Self.diagLog.debug("App running again without a launch notice (\(bundleID))")
            if let settle = launchSettle(bundleID: bundleID) {
                barSettling.note(settle)
            }
        }
        Task { [weak self] in await self?.refreshForLaunchedApps(nil) }
    }

    /// Whether the app has an item Thaw lists or tracks, asked before its items are purged.
    func ownsMenuBarItems(_ app: NSRunningApplication) -> Bool {
        Self.ownsMenuBarItems(
            pid: app.processIdentifier,
            bundleID: app.bundleIdentifier,
            items: itemCache.managedItems,
            knownIdentifiers: knownItemIdentifiers
        )
    }

    static nonisolated func ownsMenuBarItems(
        pid: pid_t,
        bundleID: String?,
        items: [MenuBarItem],
        knownIdentifiers: Set<String>
    ) -> Bool {
        items.contains { $0.ownerPID == pid || $0.sourcePID == pid }
            || bundleID.map { tracksMenuBarItem(bundleID: $0, in: knownIdentifiers) } == true
    }

    /// The rescans after a launch.
    nonisolated enum LaunchRescan {
        case first, second, last

        /// Whether an app in this state is worth the rescan. A command-line tool starts background-only
        /// and is usually gone in a moment; one that adds an icon later turns into an accessory app first.
        /// The last rescan counts every app still running, in case one shows an item without doing that.
        func isWorth(isTerminated: Bool, isBackgroundOnly: Bool) -> Bool {
            !isTerminated && (self == .last || !isBackgroundOnly)
        }
    }

    /// Rescans for the items of launched apps now, and again after each pause.
    /// Without a list of apps every rescan runs.
    func refreshForLaunchedApps(_ apps: [NSRunningApplication]?, pause: Duration = .seconds(2.5)) async {
        func isWorth(_ rescan: LaunchRescan) -> Bool {
            guard let apps else { return true }
            return apps.contains {
                rescan.isWorth(isTerminated: $0.isTerminated, isBackgroundOnly: $0.activationPolicy == .prohibited)
            }
        }
        if isWorth(.first) {
            Self.diagLog.debug("Refreshing cache for potential new items after app launches")
            await cacheItemsRegardless()
        }
        // Many apps register their status item more than a second after they start. The window-list
        // gate is dropped first: an item published only as an AXExtrasMenuBar child adds no window.
        for rescan in [LaunchRescan.second, .last] {
            try? await Task.sleep(for: pause)
            guard isWorth(rescan) else { continue }
            periodicWindowListSignature = nil
            await cacheItemsIfNeeded()
        }
    }

    /// The settle a launch starts. A tracked app's item is about to re-register, and the move pass waits on
    /// barSettling.settled() until it re-pairs, or a bulk apply on the moving bar sweeps hidden items into Visible.
    /// An app that keeps launching without its item is left to the rescans.
    static nonisolated func launchSettle(
        bundleID: String?,
        knownIdentifiers: Set<String>,
        isNoShow: Bool = false
    ) -> BarSettling.Disturbance? {
        guard !isNoShow, let bundleID, tracksMenuBarItem(bundleID: bundleID, in: knownIdentifiers) else { return nil }
        return .appLaunched(bundleID: bundleID)
    }
}

/// The apps launched since the last rescan, kept while the launches are debounced.
@MainActor
final class LaunchedApps {
    private var apps: [NSRunningApplication] = []

    func add(_ launched: [NSRunningApplication]) {
        apps += launched
    }

    func take() -> [NSRunningApplication] {
        defer { apps = [] }
        return apps
    }
}
