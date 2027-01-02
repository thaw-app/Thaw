//
//  WidgetsSettings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI

/// The module's settings as Thaw's Settings edits them, from another process than the one that draws the icon.
@MainActor
public final class WidgetsSettings {
    let controller: StatusIconWidgetController
    let overview: WidgetsOverview
    /// Thaw answers a module signed like itself, and the module comes with this copy of Thaw.
    let canAskForAttention = CodeSigningInfo.processTeamIdentifier != nil

    public convenience init(moduleBundleIdentifier: String) {
        self.init(
            defaults: UserDefaults(suiteName: moduleBundleIdentifier) ?? .standard,
            announce: { IconSettingsChange.announce(for: moduleBundleIdentifier) }
        )
    }

    init(defaults: UserDefaults, announce: @escaping () -> Void) {
        controller = StatusIconWidgetController(defaults: defaults, publisher: NoIcon())
        controller.onEdit = announce
        // It has no icon to keep up to date, so it reads only while the page shows a preview.
        controller.isHidden = true
        overview = WidgetsOverview(controller: controller)
    }

    private final class NoIcon: StatusIconPublishing {
        func publish(_: StatusIconPreviewState) { /* The module draws the icon. */ }
        func hide() { /* Nothing to take away here. */ }
    }
}

/// Tells the module that Settings changed the icon. Defaults don't announce what another process wrote.
enum IconSettingsChange {
    static func name(for moduleBundleIdentifier: String) -> Notification.Name {
        Notification.Name("\(moduleBundleIdentifier).iconSettingsChanged")
    }

    /// The write has to reach the module before the news of it does.
    static func announce(for moduleBundleIdentifier: String) {
        CFPreferencesAppSynchronize(moduleBundleIdentifier as CFString)
        DistributedNotificationCenter.default().postNotificationName(
            name(for: moduleBundleIdentifier),
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    @MainActor
    static func observe(for moduleBundleIdentifier: String, perform: @escaping @MainActor () -> Void) {
        DistributedNotificationCenter.default().addObserver(
            forName: name(for: moduleBundleIdentifier), object: nil, queue: .main
        ) { _ in
            CFPreferencesAppSynchronize(moduleBundleIdentifier as CFString)
            MainActor.assumeIsolated(perform)
        }
    }
}

/// Widgets in Thaw's Settings: the module's switch on top, and everything the module offers while it is on.
public struct WidgetsSettingsPage<Header: View>: View {
    private let settings: WidgetsSettings
    private let isOn: Bool
    private let tab: WidgetsTab
    private let header: Header

    public init(_ settings: WidgetsSettings, isOn: Bool, @ViewBuilder header: () -> Header) {
        self.init(settings, isOn: isOn, tab: .widgets, header: header)
    }

    init(_ settings: WidgetsSettings, isOn: Bool, tab: WidgetsTab, @ViewBuilder header: () -> Header) {
        self.settings = settings
        self.isOn = isOn
        self.tab = tab
        self.header = header()
    }

    public var body: some View {
        WidgetsView(
            controller: settings.controller,
            overview: settings.overview,
            canAskForAttention: settings.canAskForAttention,
            isOn: isOn,
            tab: tab,
            header: header
        )
        .onChange(of: isOn, initial: true) {
            guard isOn else { return }
            settings.controller.start()
            settings.overview.take()
        }
    }
}
