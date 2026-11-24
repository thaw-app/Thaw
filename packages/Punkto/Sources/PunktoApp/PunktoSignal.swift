//
//  PunktoSignal.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What the panel process tells the menu bar process. Both run the same app, so the names carry
/// the bundle ID, and Punkto Debug never hears Punkto.
nonisolated enum PunktoSignal: String {
    /// The user changed which apps to hide, with the chosen apps in `hiddenKey`. Without them, a
    /// setting or a grant changed, and the menu bar process reads everything again.
    case choicesChanged
    /// The panel opened a file picker. The menu bar process keeps the panel's process alive until
    /// the next choicesChanged, even when the picker ends its session.
    case pickingFile
    /// The panel asks the menu bar process, which stays running, to ask for Accessibility.
    case requestAccessibility
    /// The user reordered the apps in the panel: the bar should follow, in `visibleKey` and `hiddenKey` order.
    case orderChanged

    static let hiddenKey = "hidden"
    static let visibleOrderKey = "visibleOrder"
    static let hiddenOrderKey = "hiddenOrder"

    var name: Notification.Name {
        Notification.Name("\(Bundle.main.bundleIdentifier ?? "org.thaw.punkto").\(rawValue)")
    }

    func post(hidden: Set<String>? = nil) {
        DistributedNotificationCenter.default().postNotificationName(
            name,
            object: nil,
            userInfo: hidden.map { [Self.hiddenKey: $0.sorted()] },
            deliverImmediately: true
        )
    }

    func post(visible: [String], hidden: [String]) {
        DistributedNotificationCenter.default().postNotificationName(
            name,
            object: nil,
            userInfo: [Self.visibleOrderKey: visible, Self.hiddenOrderKey: hidden],
            deliverImmediately: true
        )
    }

    /// The two orders an orderChanged signal carries.
    static func order(in userInfo: [AnyHashable: Any]?) -> (visible: [String], hidden: [String])? {
        guard let visible = userInfo?[visibleOrderKey] as? [String], let hidden = userInfo?[hiddenOrderKey] as? [String] else {
            return nil
        }
        return (visible, hidden)
    }

    /// The chosen apps a choicesChanged signal carries, or nil when it carries none.
    static func hidden(in userInfo: [AnyHashable: Any]?) -> Set<String>? {
        (userInfo?[hiddenKey] as? [String]).map(Set.init)
    }
}
