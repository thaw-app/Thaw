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
/// opening it shows the builder.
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
    private let window = ModuleWindowController(title: String(localized: "Widgets")) { WidgetsView() }

    /// The readings that are items of their own, beside the composed icon.
    private lazy var cards = MenuBarCards { [weak self] in self?.showWindow() }

    private let hostBundleIdentifier = ModuleLaunchEnvironment.hostBundleIdentifier()

    func applicationDidFinishLaunching(_: Notification) {
        WidgetSettingsImport.importFromThaw(
            into: .standard,
            hostDefaults: hostBundleIdentifier.flatMap(UserDefaults.init(suiteName:))
        )
        StatusIconWidgetController.shared.start()
        followThawVisibility()
        cards.start()
        if ModuleWindowController.isRequestedAtLaunch {
            showWindow()
        }
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        showWindow()
        return false
    }

    private func showWindow() {
        window.show()
    }

    /// Hides or shows the icon as Thaw asks, now and on each change it announces.
    private func followThawVisibility() {
        guard let host = hostBundleIdentifier, let bundleID = Bundle.main.bundleIdentifier else { return }
        let apply = { [cards] in
            let isHidden = WidgetVisibility.isHidden(bundleID, in: WidgetVisibility.folder(host: host))
            StatusItemPublisher.shared.isHiddenByThaw = isHidden
            StatusIconWidgetController.shared.isHidden = isHidden
            cards.isHidden = isHidden
        }
        apply()
        DistributedNotificationCenter.default().addObserver(
            forName: WidgetVisibility.notification(host: host), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated(apply)
        }
    }
}
