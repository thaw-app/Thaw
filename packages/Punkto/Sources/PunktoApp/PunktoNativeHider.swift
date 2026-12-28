//
//  PunktoNativeHider.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import PlatformRuntimeKit

/// The store's writes, so tests can stand in for Control Center's app list.
protocol PunktoNativeStore: AnyObject {
    var lastPassAddedRecords: Bool { get }
    func reconcile(hiddenBundleIDs: Set<String>) throws
    func switchOnAgain(shownBundleIDs: Set<String>) throws -> [String]
}

extension NativeAppVisibilityStore: PunktoNativeStore {}

/// Native hiding: switches apps off in Control Center's app list, as System Settings > Menu Bar
/// does. The kit keeps a journal, so the switches can always be put back.
final class PunktoNativeHider {
    /// The one file Native hiding writes. Group containers refuse every read until the user picks
    /// the file in an open panel.
    static let appListAccess = PickedFileAccess(
        fileURL: URL(fileURLWithPath: CFPreferencesTrackedApplications.defaultDomain + ".plist"),
        bookmarkKey: "AppListBookmark",
        title: String(localized: "Grant Access to Control Center's App List", bundle: .module),
        message: String(localized: "Select “group.com.apple.controlcenter.plist” to let Punkto hide apps the way System Settings does. Punkto gets access to this one file only.", bundle: .module),
        prompt: String(localized: "Grant Access", bundle: .module)
    )

    private lazy var store: any PunktoNativeStore = makeStore()
    private let makeStore: () -> any PunktoNativeStore
    private var hiding: Set<String> = []
    /// Apps switched back on while one of their items is being opened from the Punkto Bar. A hide
    /// that comes in meanwhile leaves them on, so it can't close the menu under the user.
    private var opening: Set<String> = []

    /// MenuBarAgent removes an icon only when it sees the app's switch go off. A record the kit
    /// adds goes in switched on, so it is switched off this long after, once MenuBarAgent has it.
    private let switchOffDelay: Duration
    /// How often the bar is checked for the icon of a hidden app whose record the kit added, as
    /// such an icon can come back. Thaw checks on its own refreshes instead.
    private let iconCheckInterval: Duration
    private let drawnIcons: @MainActor (Set<String>) -> Set<String>
    private var nextWrite: Task<Void, Never>?
    private var iconWatch: Task<Void, Never>?

    init(
        store: @escaping () -> any PunktoNativeStore = { NativeAppVisibilityStore() },
        switchOffDelay: Duration = NativeAppHidingController.switchOffDelay,
        iconCheckInterval: Duration = .seconds(3),
        drawnIcons: @escaping @MainActor (Set<String>) -> Set<String> = NativeIconPresence.drawn(among:)
    ) {
        makeStore = store
        self.switchOffDelay = switchOffDelay
        self.iconCheckInterval = iconCheckInterval
        self.drawnIcons = drawnIcons
    }

    var isAvailable: Bool {
        Self.appListAccess.hasAccess
    }

    /// Told after every write whether it reached the app list, the one that ends an open too.
    var didWrite: (_ succeeded: Bool) -> Void = { _ in }

    /// Switches exactly these apps off. An empty set switches every app Punkto turned off back on.
    /// Returns false when the app list couldn't be written, so the caller can try again.
    @discardableResult
    func apply(hiding bundleIDs: Set<String>) -> Bool {
        hiding = bundleIDs
        // A release ends the pending write too, so it can't report for the method that replaces Native.
        if bundleIDs.isEmpty { nextWrite?.cancel() }
        return writeReporting()
    }

    /// Switches one hidden app back on for an open. Throws when the app list can't be written, as
    /// when it was changed in System Settings or another app owns Native hiding.
    func showForOpening(_ bundleID: String) throws {
        opening.insert(bundleID)
        do {
            try write()
        } catch where Self.concernsOtherApps(error) {
            PunktoModel.log.notice("native hiding: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The store throws these after its write, about apps it was asked to hide. The app being opened isn't one.
    private static func concernsOtherApps(_ error: any Error) -> Bool {
        if case NativeAppVisibilityStoreError.untrackedApplications = error { return true }
        return error is NativeAppHidingShortfall
    }

    /// Switches the app off again, if it is still hidden. Called after every showForOpening, even one that threw.
    func endOpening(_ bundleID: String) {
        opening.remove(bundleID)
        writeReporting()
    }

    private func write() throws {
        defer {
            if store.lastPassAddedRecords { writeAgain() }
            watchIcons()
        }
        try store.reconcile(hiddenBundleIDs: hiding.subtracting(opening))
    }

    private func writeAgain() {
        nextWrite?.cancel()
        nextWrite = Task { [weak self, switchOffDelay] in
            try? await Task.sleep(for: switchOffDelay)
            guard !Task.isCancelled else { return }
            self?.writeReporting()
        }
    }

    /// The hidden apps whose record the kit added.
    private var watched: Set<String> {
        hiding.subtracting(opening).intersection(NativeAppVisibilityStore.recordAddedBundleIDs)
    }

    private func watchIcons() {
        guard !watched.isEmpty else {
            iconWatch?.cancel()
            iconWatch = nil
            return
        }
        guard iconWatch == nil else { return }
        iconWatch = Task { [weak self, iconCheckInterval] in
            while !Task.isCancelled {
                try? await Task.sleep(for: iconCheckInterval)
                guard !Task.isCancelled, let self else { return }
                checkIcons()
            }
        }
    }

    /// Switches an app whose icon is back on the bar on again, so the next write switches it off.
    /// The store also hears when an icon has left, so it is told on every check.
    private func checkIcons() {
        do {
            if try !store.switchOnAgain(shownBundleIDs: drawnIcons(watched)).isEmpty {
                writeAgain()
            }
        } catch {
            PunktoModel.log.error("native hiding: \(error.localizedDescription, privacy: .public)")
            // The next write starts the check again, so an unreadable list is logged once, not every few seconds.
            iconWatch?.cancel()
            iconWatch = nil
        }
    }

    @discardableResult
    private func writeReporting() -> Bool {
        let succeeded: Bool
        do {
            try write()
            succeeded = true
        } catch let shortfall as NativeAppHidingShortfall {
            // Only some apps were left as they are, which the panel's Native note already covers.
            PunktoModel.log.notice("native hiding: \(shortfall.localizedDescription, privacy: .public)")
            succeeded = true
        } catch {
            PunktoModel.log.error("native hiding: \(error.localizedDescription, privacy: .public)")
            succeeded = false
        }
        didWrite(succeeded)
        return succeeded
    }
}
