//
//  PunktoOverrideIndicator.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Thaw's switch that hides the System & App Protection Override indicator, for Punkto. The panel process
/// records the choice; the menu bar process keeps every app's Live Activity switch off while it's on.
@MainActor
public final class PunktoOverrideIndicator {
    /// The agent that draws the indicator, which is what Native hiding switches off.
    public nonisolated static let bundleID = OverrideIndicatorQuiet.indicatorBundleID
    /// The file macOS keeps the switches in.
    public nonisolated static let fileURL = OverrideIndicatorQuiet.fileURL

    private let defaults: UserDefaults
    private let quieter: OverrideIndicatorQuieter

    /// - Parameters:
    ///   - file: The grant for `fileURL`.
    ///   - switchesChanged: The indicator has become a plain icon, so hiding should be applied again.
    public convenience init(defaults: UserDefaults, file: PickedFileAccess, switchesChanged: @escaping @MainActor () -> Void) {
        let quieter = OverrideIndicatorQuieter(defaults: defaults, hasAccess: { Self.canChange(file: file) })
        self.init(defaults: defaults, quieter: quieter, switchesChanged: switchesChanged)
    }

    init(defaults: UserDefaults, quieter: OverrideIndicatorQuieter, switchesChanged: @escaping @MainActor () -> Void) {
        self.defaults = defaults
        self.quieter = quieter
        quieter.rehide = { isForced in
            if isForced { switchesChanged() }
        }
    }

    /// Whether Punkto may write the switches: the file was picked, or Punkto has Full Disk Access.
    public static func canChange(file: PickedFileAccess) -> Bool {
        OverrideIndicatorQuiet.canWriteSwitches(file: file)
    }

    /// Whether the user turned it on. A stored choice without the go-ahead beside the switches reads as off.
    public static func isOn(in defaults: UserDefaults) -> Bool {
        isOn(in: defaults, hasConsent: OverrideIndicatorQuiet.hasConsent)
    }

    static func isOn(in defaults: UserDefaults, hasConsent: () -> Bool) -> Bool {
        defaults.bool(forKey: OverrideIndicatorQuieter.chosenKey) && hasConsent()
    }

    /// The switch in the panel. Turning it on puts the go-ahead on record here, where the user gave it; the menu bar
    /// process takes it off once it has put the switches back. Returns false when it couldn't be recorded.
    public static func choose(_ isOn: Bool, in defaults: UserDefaults) async -> Bool {
        await choose(isOn, in: defaults, writeConsent: OverrideIndicatorQuiet.writeConsent)
    }

    static func choose(_ isOn: Bool, in defaults: UserDefaults, writeConsent: (Bool) async -> Bool) async -> Bool {
        // The choice goes first: a go-ahead without one is what a refused restore leaves, and is taken off.
        defaults.set(isOn, forKey: OverrideIndicatorQuieter.chosenKey)
        guard isOn, await !writeConsent(true) else { return true }
        defaults.set(false, forKey: OverrideIndicatorQuieter.chosenKey)
        return false
    }

    /// Starts or stops with the switch as the panel shows it. The menu bar process calls it at launch and when a setting changed.
    public func followSetting() {
        if quieter.isRunning {
            if !Self.isOn(in: defaults, hasConsent: quieter.hasConsent) {
                quieter.stop(restoring: true)
            }
        } else if !quieter.resume() {
            quieter.retryPendingRestore()
        }
    }
}
