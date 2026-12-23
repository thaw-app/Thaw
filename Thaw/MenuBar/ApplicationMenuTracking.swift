//
//  ApplicationMenuTracking.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Closes the menus Thaw has in the menu bar, the Apple menu included, once Thaw gives the bar back.
///
/// A menu left open, or opened by a click already on its way, keeps the keyboard for Thaw behind the
/// front app, and typing goes nowhere, on the lock screen too.
@MainActor
final class ApplicationMenuTracking {
    /// The live calls, replaceable in tests.
    struct Environment {
        var mainMenu: @MainActor () -> NSMenu? = { NSApp.mainMenu }
        /// An accessory app has no menus in the menu bar, so none of them should be open.
        var isAccessory: @MainActor () -> Bool = { NSApp.activationPolicy() == .accessory }
        var cancel: @MainActor (NSMenu) -> Void = { $0.cancelTrackingWithoutAnimation() }
        /// Runs work once the menu that just began tracking can be canceled, while its loop runs.
        var afterOpening: @MainActor (@escaping @MainActor () -> Void) -> Void = { work in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated(work)
            }
        }
    }

    private let environment: Environment
    private let diagLog = DiagLog(category: "ApplicationMenuTracking")
    private let center: NotificationCenter
    private var observer: (any NSObjectProtocol)?

    init(environment: Environment = Environment(), center: NotificationCenter = .default) {
        self.environment = environment
        self.center = center
        observer = center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { [weak self] notification in
            guard let menu = notification.object as? NSMenu else { return }
            let opened = ObjectIdentifier(menu)
            MainActor.assumeIsolated {
                self?.menuOpened(opened)
            }
        }
    }

    isolated deinit {
        observer.map(center.removeObserver)
    }

    /// Closes any of the menus that is open. Closing one that isn't does nothing.
    func close() {
        guard let menu = environment.mainMenu() else { return }
        environment.cancel(menu)
    }

    /// Other menus, such as the Thaw icon's, open while Thaw is an accessory and are left alone.
    private func menuOpened(_ opened: ObjectIdentifier) {
        guard isMainMenu(opened), environment.isAccessory() else { return }
        diagLog.info("An app menu opened after Thaw gave the menu bar back; closing it")
        environment.afterOpening { [weak self] in
            guard let self, environment.isAccessory() else { return }
            close()
        }
    }

    private func isMainMenu(_ opened: ObjectIdentifier) -> Bool {
        guard let menu = environment.mainMenu() else { return false }
        return ObjectIdentifier(menu) == opened || menu.items.contains { $0.submenu.map(ObjectIdentifier.init) == opened }
    }
}
