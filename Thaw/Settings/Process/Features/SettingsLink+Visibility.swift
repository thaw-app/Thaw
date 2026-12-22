//
//  SettingsLink+Visibility.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The Visibility page's share of the link. Only the app runs Zen Mode, so it says why Zen Mode is
/// on and turns it off when the page asks.
@MainActor
enum VisibilitySettingsLink {
    /// Sent by the app: why Zen Mode is on, if it is.
    static let zenMode = "visibility.zenMode"
    /// Run by the app: turn Zen Mode off. Something that turned it on by itself turns it on again only once it has ended.
    static let turnOffZenMode = "visibility.turnOffZenMode"

    /// A struct, since a status of nil sends nothing.
    struct ZenMode: Codable, Equatable {
        var cause: ZenModeCause?
    }

    static func app(_ menuBarManager: MenuBarManager) -> SettingsAppFeature {
        SettingsAppFeature(
            statuses: [
                zenMode: { [weak menuBarManager] in
                    menuBarManager.flatMap { SettingsLinkPayload.encode(ZenMode(cause: $0.automaticZenRequests.cause)) }
                },
            ],
            commands: [
                turnOffZenMode: { [weak menuBarManager] _ in menuBarManager?.turnOffZenMode() },
            ]
        )
    }

    static func child(_ menuBarManager: MenuBarManager) -> SettingsChildFeature {
        SettingsChildFeature(statuses: [
            zenMode: { payload in
                guard let state = SettingsLinkPayload.decode(ZenMode.self, from: payload) else { return }
                menuBarManager.automaticZenRequests.show(appCause: state.cause)
            },
        ])
    }

    /// Turns Zen Mode off in the app: over the link from the settings process, at once in the app.
    static func turnOffZenMode(_ menuBarManager: MenuBarManager, remote: SettingsRemote?) {
        if let remote {
            remote.perform(turnOffZenMode)
        } else {
            menuBarManager.turnOffZenMode()
        }
    }
}

extension MenuBarManager {
    /// Leaves Zen Mode alone when it is already off, so a page that read it a moment ago can't turn it on.
    func turnOffZenMode() {
        if isZenModeActive {
            toggleZenMode()
        }
    }
}
