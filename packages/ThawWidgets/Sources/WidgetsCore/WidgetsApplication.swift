//
//  WidgetsApplication.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawModuleKit
import Thwidgets

/// The Widgets module app. While it runs, the widget icon is in the menu bar;
/// opening it shows its page in Thaw's Settings.
public enum WidgetsApplication {
    @MainActor
    public static func run() {
        let app = NSApplication.shared
        let delegate = WidgetsAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}

/// Copies the widget design Thaw saved before widgets became a module.
enum WidgetSettingsImport {
    private static let importedKey = "ImportedThawWidgetSettings"

    /// Copies the settings once, the first time the module runs.
    static func importFromThaw(into store: UserDefaults, hostDefaults: UserDefaults?) {
        guard !store.bool(forKey: importedKey) else { return }
        store.set(true, forKey: importedKey)
        guard let host = hostDefaults else { return }
        for (key, value) in host.dictionaryRepresentation() where key.hasPrefix(WidgetKeys.prefix) {
            store.set(value, forKey: key)
        }
    }
}

@MainActor
final class WidgetsAppDelegate: NSObject, NSApplicationDelegate {
    private lazy var window = ModuleWindowController(title: String(localized: "Widgets")) { [canAskForAttention, overview] in
        WidgetsView(overview: overview, canAskForAttention: canAskForAttention)
    }

    private let overview = WidgetsOverview()

    private lazy var canAskForAttention = hostBundleIdentifier.map { AttentionRequest.isTrusted(by: $0) } ?? false

    /// The readings that are items of their own, beside the composed icon.
    private lazy var cards = MenuBarCards { [weak self] in self?.showWindow() }

    private let hostBundleIdentifier = ModuleLaunchEnvironment.hostBundleIdentifier()

    func applicationDidFinishLaunching(_: Notification) {
        WidgetSettingsImport.importFromThaw(
            into: .standard,
            hostDefaults: hostBundleIdentifier.flatMap(UserDefaults.init(suiteName:))
        )
        StatusItemPublisher.shared.onClick = { [weak self] in self?.showWindow() }
        StatusIconWidgetController.shared.start()
        if let bundleID = Bundle.main.bundleIdentifier {
            IconSettingsChange.observe(for: bundleID) { StatusIconWidgetController.shared.reload() }
        }
        followThawVisibility()
        askThawForAttention()
        cards.start()
        if ModuleWindowController.isRequestedAtLaunch {
            showWindow()
        }
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        showWindow()
        return false
    }

    /// Thaw's Settings has everything the window has, so the window is only for a module that runs alone.
    private func showWindow() {
        if let host = hostBundleIdentifier, let url = HostLink.widgetsSettings, HostLink.open(url, in: host, activates: true) { return }
        overview.take()
        window.show()
    }

    /// Has Thaw show a hidden card while something is wrong. The cards ask only with the option on.
    private func askThawForAttention() {
        guard canAskForAttention, let host = hostBundleIdentifier, let bundleID = Bundle.main.bundleIdentifier else { return }
        cards.onAttention = { card, isNeeded in
            AttentionRequest.send(itemID: WidgetVisibility.itemID(of: card, bundleID: bundleID), isNeeded: isNeeded, to: host)
        }
    }

    /// Hides or shows the icon and each card as Thaw asks, now and on each change it announces.
    private func followThawVisibility() {
        guard let host = hostBundleIdentifier, let bundleID = Bundle.main.bundleIdentifier else { return }
        let apply = { [cards] in
            let visibility = WidgetVisibility(of: bundleID, in: WidgetVisibility.folder(host: host))
            StatusItemPublisher.shared.isHiddenByThaw = visibility.hidesIcon
            StatusIconWidgetController.shared.isHidden = visibility.hidesIcon
            cards.hiddenCards = visibility.hiddenCards
        }
        apply()
        DistributedNotificationCenter.default().addObserver(
            forName: WidgetVisibility.notification(host: host), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated(apply)
        }
    }
}
