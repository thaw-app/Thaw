//
//  SettingsLink+SettingsMenu.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation

/// The Settings window's More menu share of the link. Only the app swaps and runs Zen Mode, so
/// the settings process shows the app's state and has the app switch them.
@MainActor
enum SettingsMenuLink {
    /// Sent by the app: whether the menu bar is swapped and Zen Mode is on.
    static let state = "settingsMenu.state"
    /// Run by the app: swap shown and hidden items, or swap back.
    static let toggleSwap = "settingsMenu.toggleSwap"
    /// Run by the app: turn Zen Mode on or off.
    static let toggleZenMode = "settingsMenu.toggleZenMode"

    nonisolated struct State: Codable, Equatable, Sendable {
        var isSwapped = false
        var isZenModeActive = false
    }

    /// The app's state as the settings process last heard it. Nil until the app's first status arrives.
    @MainActor
    @Observable
    final class Mirror {
        static let shared = Mirror()

        var state: State?
    }

    static func app(_ menuBarManager: MenuBarManager) -> SettingsAppFeature {
        app(
            state: { [weak menuBarManager] in
                menuBarManager.map { State(isSwapped: $0.swap.isSwapped, isZenModeActive: $0.isZenModeActive) }
            },
            toggleSwap: { [weak menuBarManager] in menuBarManager?.swap.toggleSwap() },
            toggleZenMode: { [weak menuBarManager] in menuBarManager?.toggleZenMode() }
        )
    }

    static func app(
        state: @escaping @MainActor () -> State?,
        toggleSwap: @escaping @MainActor () -> Void,
        toggleZenMode: @escaping @MainActor () -> Void
    ) -> SettingsAppFeature {
        SettingsAppFeature(
            statuses: [
                Self.state: { state().flatMap(SettingsLinkPayload.encode) },
            ],
            commands: [
                Self.toggleSwap: { _ in toggleSwap() },
                Self.toggleZenMode: { _ in toggleZenMode() },
            ]
        )
    }

    static func child(_ mirror: Mirror = .shared) -> SettingsChildFeature {
        SettingsChildFeature(statuses: [
            state: { payload in
                guard let state = SettingsLinkPayload.decode(State.self, from: payload) else { return }
                mirror.state = state
            },
        ])
    }

    /// What the menu shows: the app's own state in the app, the mirrored one in the settings process.
    /// Nil in the settings process until the app has sent its state: the menu keeps both items off
    /// until then, since a label could name the wrong action.
    static func state(of menuBarManager: MenuBarManager, remote: SettingsRemote?, mirror: Mirror = .shared) -> State? {
        guard remote != nil else {
            return State(isSwapped: menuBarManager.swap.isSwapped, isZenModeActive: menuBarManager.isZenModeActive)
        }
        return mirror.state
    }

    /// Runs a menu command here in the app, or has the app run it from the settings process.
    static func perform(_ command: String, remote: SettingsRemote?, here: () -> Void) {
        guard let remote else { return here() }
        remote.perform(command)
    }
}
