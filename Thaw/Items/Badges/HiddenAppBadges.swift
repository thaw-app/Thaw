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

/// The badges that hidden apps put on their Dock icons, for the Thaw icon, the Thaw Bar and the right-click pane.
///
/// The Dock posts nothing when a badge changes, so this polls, and only while the setting is on,
/// a hidden app has a Dock icon and the displays are awake. Most hidden apps live only in the menu bar.
@MainActor
@Observable
final class HiddenAppBadges {
    private static let pollInterval = Duration.seconds(3)

    /// Badge labels keyed by the bundle identifier of a hidden app.
    private(set) var labels: [String: String] = [:]

    var isEmpty: Bool {
        labels.isEmpty
    }

    func label(for item: MenuBarItem) -> String? {
        item.tag.namespace.bundleIdentifier.flatMap { labels[$0] }
    }

    /// The apps with items in Hidden or Always Hidden.
    static func hiddenBundleIDs(in itemManager: MenuBarItemManager) -> Set<String> {
        let hidden = itemManager.managedItems(for: .hidden) + itemManager.managedItems(for: .alwaysHidden)
        return Set(hidden.compactMap(\.tag.namespace.bundleIdentifier))
    }

    @ObservationIgnored private let readTiles: @MainActor () async -> [DockAppTile]
    /// The running apps that can have a Dock icon, keyed by bundle path.
    @ObservationIgnored private let runningBundleIDsByPath: @MainActor () -> [String: String]
    @ObservationIgnored private let idleGate: IdleGate
    @ObservationIgnored private var hiddenBundleIDs: @MainActor () -> Set<String> = { [] }
    @ObservationIgnored private var isEnabled = false
    @ObservationIgnored private var settingTask: Task<Void, Never>?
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

    /// Follows general's setting from now on, for the apps hidden in itemManager.
    func performSetup(general: GeneralSettings, itemManager: MenuBarItemManager) {
        hiddenBundleIDs = { [weak itemManager] in itemManager.map(Self.hiddenBundleIDs(in:)) ?? [] }
        setEnabled(general.showHiddenAppBadges)
        settingTask = Task { @MainActor [weak self, general] in
            for await isOn in Observations({ general.showHiddenAppBadges }) {
                guard let self else { return }
                setEnabled(isOn)
            }
        }
    }

    func setEnabled(_ isOn: Bool) {
        guard isOn != isEnabled else { return }
        isEnabled = isOn
        idleGateSubscription = isOn ? idleGate.subscribe { [weak self] _ in self?.updatePolling() } : nil
        dockAppsWatch = isOn ? DockAppsWatch(
            hiddenBundleIDs: { [weak self] in self?.hiddenBundleIDs() ?? [] },
            onChange: { [weak self] in self?.updatePolling() }
        ) : nil
        updatePolling()
    }

    /// Reads the Dock once and publishes what the hidden apps show.
    func refresh() async {
        let hidden = hiddenBundleIDs()
        guard isEnabled, hasDockIcon(hidden) else {
            publish([:])
            return
        }
        let tiles = await readTiles()
        // The setting may have gone off, or the polling stopped, during the read.
        guard isEnabled, !Task.isCancelled else { return }
        publish(HiddenAppBadgeRules.labels(tiles: tiles, bundleIDsByPath: runningBundleIDsByPath(), hiddenBundleIDs: hidden))
    }

    /// Starts or stops polling to match the setting, the displays and whether a hidden app has a Dock icon.
    func updatePolling() {
        guard isEnabled, idleGate.mayRunIdleWork, hasDockIcon(hiddenBundleIDs()) else {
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

    private func hasDockIcon(_ hidden: Set<String>) -> Bool {
        runningBundleIDsByPath().values.contains(where: hidden.contains)
    }

    private func publish(_ newLabels: [String: String]) {
        if newLabels != labels {
            labels = newLabels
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

/// Calls back when a hidden app may have gained or lost its Dock icon: the hidden apps changed, an app started or
/// quit, or a hidden app changed its activation policy, as some do while one of their windows is open.
@MainActor
private final class DockAppsWatch {
    private let onChange: @MainActor () -> Void
    private var hidden: Set<String> = []
    private var launches: RunningApplicationsWatch?
    private var policies: [NSKeyValueObservation] = []
    private var hiddenTask: Task<Void, Never>?

    init(hiddenBundleIDs: @escaping @MainActor () -> Set<String>, onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        launches = RunningApplicationsWatch { [weak self] _ in self?.watchPolicies() }
        hiddenTask = Task { [weak self] in
            for await hidden in Observations({ hiddenBundleIDs() }) {
                guard let self else { return }
                guard hidden != self.hidden else { continue }
                self.hidden = hidden
                watchPolicies()
            }
        }
    }

    isolated deinit {
        hiddenTask?.cancel()
    }

    private func watchPolicies() {
        policies = NSWorkspace.shared.runningApplications
            .filter { $0.bundleIdentifier.map(hidden.contains) == true }
            .map { app in
                app.observe(\.activationPolicy) { [weak self] _, _ in
                    Task { @MainActor [weak self] in self?.onChange() }
                }
            }
        onChange()
    }
}
