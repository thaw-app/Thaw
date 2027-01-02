//
//  HotkeysSettings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import ThawUI

/// Model for the app's Hotkeys settings.
@MainActor
@Observable
final class HotkeysSettings {
    @ObservationIgnored
    private let diagLog = DiagLog(category: "HotkeysSettings")
    /// The app's hotkey registry.
    let registry = HotkeyRegistry()

    /// The failure from the last shortcut that could not be written, or nil.
    ///
    /// Parked here because the change callback cannot throw; otherwise the
    /// recorder shows a shortcut that is gone after the next launch.
    private(set) var lastPersistenceError: String?

    /// Clears the pending failure once the pane has reported it.
    func clearPersistenceError() {
        lastPersistenceError = nil
    }

    /// The app's hotkeys.
    let hotkeys = HotkeyAction.settingsActions.map { action in
        Hotkey(action: action)
    }

    /// The shared app state.
    @ObservationIgnored
    private(set) weak var appState: AppState?

    /// Stands every hotkey down while a recorder listens, in the app or in the settings process.
    let standDown = HotkeyStandDown()

    @ObservationIgnored
    private var savesChanges = false

    /// Performs the initial setup of the model.
    func performSetup(with appState: AppState) {
        self.appState = appState
        loadAndSaveChanges()
        for hotkey in hotkeys {
            hotkey.performSetup(with: appState)
        }
    }

    /// Loads the saved shortcuts and saves every change from here on, without claiming any keys.
    /// The welcome offers a shortcut before performSetup(with:) runs, which waits for Accessibility.
    func loadAndSaveChanges() {
        guard !savesChanges else { return }
        savesChanges = true
        loadInitialState()
        configureCancellables()
    }

    /// Loads the model's initial state.
    private func loadInitialState() {
        let bindings = HotkeyBindingStore.actions.rawBindings()
        for hotkey in hotkeys {
            guard let data = bindings[hotkey.action.rawValue] else {
                continue
            }
            do {
                if let keyCombination = try HotkeyBindingStore.combination(from: data) {
                    hotkey.keyCombination = keyCombination
                }
            } catch {
                diagLog.error("Error decoding hotkey: \(error)")
            }
        }
    }

    /// Persists each hotkey's key combination when it changes.
    ///
    /// The callback only fires for changes made after it is assigned, so the
    /// just-loaded value is not persisted again.
    private func configureCancellables() {
        for hotkey in hotkeys {
            hotkey.keyCombinationDidChange = { [weak self, weak hotkey] in
                guard let self, let hotkey else { return }
                do {
                    try HotkeyBindingStore.actions.set(hotkey.keyCombination, for: hotkey.action.rawValue)
                } catch {
                    diagLog.error("Error encoding hotkey: \(error)")
                    lastPersistenceError = error.localizedDescription
                }
            }
        }
    }

    /// Returns the hotkey with the given action.
    func hotkey(withAction action: HotkeyAction) -> Hotkey? {
        hotkeys.first { $0.action == action }
    }
}
