//
//  Hotkey.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Observation
import ThawUI

// MARK: - Hotkey

/// Triggers actions from system-wide key-up or key-down events.
@MainActor
@Observable
final class Hotkey {
    fileprivate static nonisolated let diagLog = DiagLog(category: "Hotkey")
    var keyCombination: KeyCombination? {
        didSet {
            enable()
            keyCombinationDidChange?()
        }
    }

    /// Runs after the new keyCombination is stored and the listener is updated, allowing owners to persist changes.
    @ObservationIgnored
    var keyCombinationDidChange: (() -> Void)?

    private weak var appState: AppState?

    /// Manages the lifetime of the hotkey observation.
    private var listener: Listener?

    let action: HotkeyAction

    /// Set in the settings process, which registers nothing: whether the app could claim the combination.
    var isEnabledInApp: Bool?

    /// Hears a recorder start or stop listening, so the settings process can have the app stand the hotkey down.
    @ObservationIgnored
    var recordingDidChange: ((Bool) -> Void)?

    /// Released while a recorder listens. Settings keeps showing it as set.
    private(set) var isStandingDown = false

    @ObservationIgnored
    private var windowCloseWatch: AnyCancellable?

    var isEnabled: Bool {
        isEnabledInApp ?? (listener != nil || isStandingDown)
    }

    /// Holds a combination that macOS refused when the app asked for it. Not before setup, when nothing has asked yet.
    var isRefused: Bool {
        guard keyCombination != nil else { return false }
        if let isEnabledInApp {
            return !isEnabledInApp
        }
        return appState != nil && !isEnabled
    }

    init(action: HotkeyAction, keyCombination: KeyCombination? = nil) {
        self.action = action
        self.keyCombination = keyCombination
    }

    func performSetup(with appState: AppState) {
        self.appState = appState
        enable()
    }

    func enable() {
        disable()
        listener = Listener(hotkey: self, eventKind: .keyDown)
        if listener != nil {
            appState?.settings.hotkeys.standDown.didRegister(self)
        }
    }

    func disable() {
        listener?.invalidate()
        listener = nil
        if isStandingDown {
            isStandingDown = false
            appState?.settings.hotkeys.standDown.didDisable(self)
        }
    }

    /// Releases a registered combination for a recorder, which enable() claims again.
    func standDown() {
        guard listener != nil else { return }
        disable()
        isStandingDown = true
    }

    /// Asks for the combination again, as after another shortcut gave it up.
    func claimAgain() {
        let keyCombination = keyCombination
        self.keyCombination = keyCombination
    }

    /// Stands Thaw's hotkeys down while its recorder listens, so the keys being replaced, and keys another Thaw
    /// shortcut uses, reach the recorder. With no app behind it, it is left to recordingDidChange.
    func setRecording(_ isRecording: Bool, in window: NSWindow? = NSApp.keyWindow) {
        endRecording(whenClosing: isRecording ? window : nil, isRecording)
        if let appState {
            appState.settings.hotkeys.standDown.recorder(.app(ObjectIdentifier(self)), isListening: isRecording)
        } else if isRecording {
            disable()
        } else {
            enable()
        }
        recordingDidChange?(isRecording)
    }

    /// A window can close without its views disappearing first, and then its recorder never says it stopped,
    /// which would leave every hotkey standing down. The recorder's window is the key one as the recording starts;
    /// with none, any titled window that isn't a panel counts, since panels, such as alerts, hold no recorder.
    private func endRecording(whenClosing recorderWindow: NSWindow?, _ isRecording: Bool) {
        guard isRecording else {
            windowCloseWatch = nil
            return
        }
        windowCloseWatch = NotificationCenter.default
            .publisher(for: NSWindow.willCloseNotification)
            .sink { [weak self, weak recorderWindow] notification in
                guard let window = notification.object as? NSWindow else { return }
                let holdsTheRecorder = if let recorderWindow {
                    window === recorderWindow
                } else {
                    window.styleMask.contains(.titled) && !(window is NSPanel)
                }
                if holdsTheRecorder {
                    self?.setRecording(false)
                }
            }
    }
}

// MARK: - Hotkey Listener

extension Hotkey {
    /// An object that manages the lifetime of a hotkey observation.
    private final class Listener {
        private weak var registry: HotkeyRegistry?
        private var id: UInt32?

        @MainActor
        init?(hotkey: Hotkey, eventKind: HotkeyRegistry.EventKind) {
            guard
                let appState = hotkey.appState,
                hotkey.keyCombination != nil
            else {
                return nil
            }
            let registry = appState.settings.hotkeys.registry
            let id = registry.register(hotkey: hotkey, eventKind: eventKind) { [weak hotkey, weak appState] in
                guard let hotkey, let appState else {
                    return
                }
                if hotkey.action == .profileApply {
                    guard appState.profileManager.layoutTask == nil else { return }
                    let key = ObjectIdentifier(hotkey)
                    if let profileID = appState.profileManager.hotkeyProfileMap[key],
                       profileID != appState.profileManager.activeProfileID
                    {
                        let profileManager = appState.profileManager
                        Task {
                            // Report failures so the hotkey does not appear unresponsive.
                            do {
                                try profileManager.switchToProfile(id: profileID, on: appState)
                            } catch {
                                Hotkey.diagLog.error("Could not apply profile \(profileID) from a hotkey: \(error)")
                                NSAlert(error: error).runModal()
                            }
                        }
                    }
                } else if hotkey.action == .openMenuBarItem {
                    let key = ObjectIdentifier(hotkey)
                    if let identifier = appState.menuBarManager.hotkeyItemMap[key] {
                        appState.menuBarManager.openItem(withIdentifier: identifier)
                    }
                } else {
                    hotkey.action.perform(appState: appState)
                }
            }
            guard let id else {
                return nil
            }
            self.registry = registry
            self.id = id
        }

        isolated deinit {
            invalidate()
        }

        func invalidate() {
            guard let id else {
                return
            }
            guard let registry else {
                Hotkey.diagLog.error("Error invalidating hotkey: missing HotkeyRegistry")
                return
            }
            defer {
                self.id = nil
            }
            registry.unregister(id)
        }
    }
}

// MARK: Hotkey: Equatable

extension Hotkey: @MainActor Equatable {
    static func == (lhs: Hotkey, rhs: Hotkey) -> Bool {
        lhs.keyCombination == rhs.keyCombination &&
            lhs.action == rhs.action
    }
}

// MARK: Hotkey: Hashable

extension Hotkey: @MainActor Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(keyCombination)
        hasher.combine(action)
    }
}
