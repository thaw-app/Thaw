//
//  HiddenAppBadges.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import ThawAXCore

// MARK: - DockAppTile

/// An app's icon in the Dock and the badge on it, if any.
nonisolated struct DockAppTile: Equatable, Sendable {
    /// The app bundle's standardized path, as the Dock reports it.
    let bundlePath: String
    let badge: String?
}

// MARK: - HiddenAppBadgeRules

nonisolated enum HiddenAppBadgeRules {
    /// The badge labels of the hidden apps among tiles, keyed by bundle identifier.
    /// bundleIDsByPath names the running apps, so an app that quit keeps no badge.
    static func labels(
        tiles: [DockAppTile],
        bundleIDsByPath: [String: String],
        hiddenBundleIDs: Set<String>
    ) -> [String: String] {
        var labels: [String: String] = [:]
        for tile in tiles {
            guard let bundleID = bundleIDsByPath[tile.bundlePath],
                  hiddenBundleIDs.contains(bundleID),
                  let label = tile.badge?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !label.isEmpty
            else { continue }
            labels[bundleID] = label
        }
        return labels
    }

    /// One badge for several apps: the total of their counts, or a dot when a badge isn't a plain number or the
    /// total is too large to hold.
    static func combined(_ labels: [String]) -> String? {
        guard labels.count > 1 else { return labels.first }
        let counts = labels.compactMap { Int($0) }
        guard counts.count == labels.count else { return "•" }
        let total = counts.reduce(Int?.some(0)) { total, count in
            total.flatMap { $0.addingReportingOverflow(count) }.flatMap { $0.overflow ? nil : $0.partialValue }
        }
        return total.map(String.init) ?? "•"
    }
}

// MARK: - DockBadgeReader

nonisolated enum DockBadgeReader {
    static let dockBundleID = "com.apple.dock"

    /// The Dock's app tiles. Each read is a round trip to the Dock, so it runs off the main actor.
    @concurrent
    static func appTiles(dockPID: pid_t) async -> [DockAppTile] {
        let dock = AXUIElementCreateApplication(dockPID)
        AXUIElementSetMessagingTimeout(dock, AXPrimitives.defaultMessagingTimeout)
        return AXPrimitives.children(of: dock)
            .flatMap(AXPrimitives.children(of:))
            .compactMap(tile)
    }

    private static func tile(_ element: AXUIElement) -> DockAppTile? {
        // Handoff tiles put a device name where the badge goes, so only app tiles count.
        guard AXPrimitives.stringAttribute(element, kAXSubroleAttribute) == "AXApplicationDockItem",
              let url = AXPrimitives.copyAttribute(element, kAXURLAttribute) as? URL
        else { return nil }
        return DockAppTile(
            bundlePath: url.standardizedFileURL.path,
            badge: AXPrimitives.stringAttribute(element, "AXStatusLabel")
        )
    }
}

// MARK: - HiddenAppBadges

/// The badges that hidden apps put on their Dock icons, for the Thaw icon, the Thaw Bar and the right-click pane,
/// and those of the apps the user's own items open. Punkto's engine links this file for its icon, bar and panel.
///
/// The Dock posts nothing when a badge changes, so this polls, and only while the setting is on,
/// a hidden app has a Dock icon and the displays are awake. Most hidden apps live only in the menu bar.
@MainActor
@Observable
final class HiddenAppBadges {
    private static let pollInterval = Duration.seconds(3)

    /// Badge labels keyed by the bundle identifier of a hidden app.
    private(set) var labels: [String: String] = [:]
    /// Badge labels of the apps in otherBundleIDs. They light no dot on the icon.
    private(set) var otherLabels: [String: String] = [:]

    var isEmpty: Bool {
        labels.isEmpty
    }

    func label(for item: MenuBarItem) -> String? {
        bundleIDForItem(item.tag).flatMap { labels[$0] }
    }

    /// One badge for the apps the items belong to, each app counted once.
    func label(forAppsOf items: [MenuBarItem]) -> String? {
        let bundleIDs = Set(items.compactMap { bundleIDForItem($0.tag) })
        return HiddenAppBadgeRules.combined(bundleIDs.compactMap { labels[$0] })
    }

    /// The badge of an app, hidden or among the others.
    func label(forBundleID bundleID: String) -> String? {
        labels[bundleID] ?? otherLabels[bundleID]
    }

    /// The apps with items in Hidden or Always Hidden.
    static func hiddenBundleIDs(in itemManager: MenuBarItemManager) -> Set<String> {
        let hidden = itemManager.managedItems(for: .hidden) + itemManager.managedItems(for: .alwaysHidden)
        return Set(hidden.compactMap(\.tag.namespace.bundleIdentifier))
    }

    @ObservationIgnored private let readTiles: @MainActor () async -> [DockAppTile]
    /// The running apps that can have a Dock icon, keyed by bundle path.
    @ObservationIgnored private let runningBundleIDsByPath: @MainActor () -> [String: String]
    /// The last answer of runningBundleIDsByPath, kept until dockAppsWatch reports a change.
    @ObservationIgnored private var knownBundleIDsByPath: [String: String]?
    @ObservationIgnored private let idleGate: IdleGate
    /// The apps whose badges count.
    @ObservationIgnored var hiddenBundleIDs: @MainActor () -> Set<String> = { [] }
    /// Apps whose badges are read though they aren't hidden.
    @ObservationIgnored var otherBundleIDs: @MainActor () -> Set<String> = { [] }
    /// The app whose badge an item shows: its own, unless the item stands for another app.
    @ObservationIgnored var bundleIDForItem: @MainActor (MenuBarItemTag) -> String? = { $0.namespace.bundleIdentifier }
    @ObservationIgnored private var isEnabled = false
    @ObservationIgnored var settingTask: Task<Void, Never>?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var idleGateSubscription: AnyCancellable?
    @ObservationIgnored private var dockAppsWatch: DockAppsWatch?

    var isPolling: Bool {
        pollTask != nil
    }

    init(
        readTiles: (@MainActor () async -> [DockAppTile])? = nil,
        runningBundleIDsByPath: (@MainActor () -> [String: String])? = nil,
        idleGate: IdleGate = .shared
    ) {
        self.readTiles = readTiles ?? {
            guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: DockBadgeReader.dockBundleID).first else {
                return []
            }
            return await DockBadgeReader.appTiles(dockPID: dock.processIdentifier)
        }
        self.runningBundleIDsByPath = runningBundleIDsByPath ?? Self.liveRunningBundleIDsByPath
        self.idleGate = idleGate
    }

    isolated deinit {
        settingTask?.cancel()
        pollTask?.cancel()
    }

    func setEnabled(_ isOn: Bool) {
        guard isOn != isEnabled else { return }
        isEnabled = isOn
        knownBundleIDsByPath = nil
        idleGateSubscription = isOn ? idleGate.subscribe { [weak self] _ in self?.updatePolling() } : nil
        dockAppsWatch = isOn ? DockAppsWatch(
            watchedBundleIDs: { [weak self] in self?.watchedBundleIDs() ?? [] },
            onChange: { [weak self] in self?.dockAppsChanged() }
        ) : nil
        updatePolling()
    }

    /// Reads the running apps again, then starts or stops polling to match.
    func dockAppsChanged() {
        knownBundleIDsByPath = nil
        updatePolling()
    }

    /// Reads the Dock once and publishes what the hidden apps and the others show.
    func refresh() async {
        let hidden = hiddenBundleIDs()
        let others = otherBundleIDs()
        guard isEnabled, hasDockIcon(hidden.union(others)) else {
            publish([:])
            return
        }
        let tiles = await readTiles()
        // The setting may have gone off, or the polling stopped, during the read.
        guard isEnabled, !Task.isCancelled else { return }
        // A second copy of a running app starts without a notice, and its badge is under a path not known yet.
        if let known = knownBundleIDsByPath, tiles.contains(where: { $0.badge != nil && known[$0.bundlePath] == nil }) {
            knownBundleIDsByPath = nil
        }
        let byPath = dockApps()
        publish(
            HiddenAppBadgeRules.labels(tiles: tiles, bundleIDsByPath: byPath, hiddenBundleIDs: hidden),
            others: HiddenAppBadgeRules.labels(tiles: tiles, bundleIDsByPath: byPath, hiddenBundleIDs: others)
        )
    }

    /// Starts or stops polling to match the setting, the displays and whether a hidden app has a Dock icon.
    func updatePolling() {
        guard isEnabled, idleGate.mayRunIdleWork, hasDockIcon(watchedBundleIDs()) else {
            pollTask?.cancel()
            pollTask = nil
            // Off, asleep or with no hidden app in the Dock, an old badge would linger with nothing to clear it.
            publish([:])
            return
        }
        guard pollTask == nil else { return }
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await refresh()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    private func watchedBundleIDs() -> Set<String> {
        hiddenBundleIDs().union(otherBundleIDs())
    }

    private func hasDockIcon(_ watched: Set<String>) -> Bool {
        dockApps().values.contains(where: watched.contains)
    }

    /// Reading every running app is too slow to repeat for each poll.
    private func dockApps() -> [String: String] {
        if let knownBundleIDsByPath { return knownBundleIDsByPath }
        let byPath = runningBundleIDsByPath()
        knownBundleIDsByPath = byPath
        return byPath
    }

    private func publish(_ newLabels: [String: String], others newOthers: [String: String] = [:]) {
        if newLabels != labels {
            labels = newLabels
        }
        if newOthers != otherLabels {
            otherLabels = newOthers
        }
    }

    /// Only regular apps get a Dock icon; accessory and background apps have none to badge.
    private static func liveRunningBundleIDsByPath() -> [String: String] {
        var byPath: [String: String] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let path = app.bundleURL?.standardizedFileURL.path, let bundleID = app.bundleIdentifier else { continue }
            byPath[path] = bundleID
        }
        return byPath
    }
}

// MARK: - DockAppsWatch

/// Calls back when a watched app may have gained or lost its Dock icon: the watched apps changed, an app started or
/// quit, or a watched app changed its activation policy, as some do while one of their windows is open.
@MainActor
private final class DockAppsWatch {
    private let onChange: @MainActor () -> Void
    private var watched: Set<String> = []
    private var launches: RunningApplicationsWatch?
    /// Each app is held until its observation ends: AppKit keeps an unretained pointer to an observed app,
    /// and the next Launch Services notification crashes on one that was freed.
    private var policies: [(app: NSRunningApplication, observation: NSKeyValueObservation)] = []
    private var watchedTask: Task<Void, Never>?

    init(watchedBundleIDs: @escaping @MainActor () -> Set<String>, onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        launches = RunningApplicationsWatch { [weak self] _ in
            guard let self, watchPolicies() else { return }
            self.onChange()
        }
        watchedTask = Task { [weak self] in
            for await watched in Observations({ watchedBundleIDs() }) {
                guard let self else { return }
                guard watched != self.watched else { continue }
                self.watched = watched
                watchPolicies()
                self.onChange()
            }
        }
    }

    isolated deinit {
        watchedTask?.cancel()
        policies.forEach { $0.observation.invalidate() }
    }

    /// Observes the watched apps that run now and leaves those already observed alone. Returns whether they changed.
    @discardableResult
    private func watchPolicies() -> Bool {
        let running = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier.map(watched.contains) == true }
        let runningIDs = Set(running.map(ObjectIdentifier.init))
        let gone = policies.filter { !runningIDs.contains(ObjectIdentifier($0.app)) }
        gone.forEach { $0.observation.invalidate() }
        policies.removeAll { !runningIDs.contains(ObjectIdentifier($0.app)) }
        let observed = Set(policies.map { ObjectIdentifier($0.app) })
        let new = running.filter { !observed.contains(ObjectIdentifier($0)) }
        policies += new.map { ($0, observePolicy(of: $0)) }
        return !gone.isEmpty || !new.isEmpty
    }

    private func observePolicy(of app: NSRunningApplication) -> NSKeyValueObservation {
        app.observe(\.activationPolicy) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.onChange() }
        }
    }
}
