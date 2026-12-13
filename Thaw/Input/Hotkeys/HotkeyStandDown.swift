//
//  HotkeyStandDown.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Stands every Thaw hotkey down while a recorder listens and puts them back when the last one stops.
/// A registered combination never reaches the window in front, so the recorder would not see those keys.
@MainActor
final class HotkeyStandDown<Key: Hashable> {
    private let hotkeys: () -> [Key: Hotkey]
    private let isRegistered: (Hotkey) -> Bool
    private let setRegistered: (Hotkey, Bool) -> Void
    private var listening = Set<Key>()
    /// The hotkeys released for the recorders. Settings keeps showing them as set.
    private(set) var standingDown = Set<Key>()

    init(
        hotkeys: @escaping () -> [Key: Hotkey],
        isRegistered: @escaping (Hotkey) -> Bool,
        setRegistered: @escaping (Hotkey, Bool) -> Void
    ) {
        self.hotkeys = hotkeys
        self.isRegistered = isRegistered
        self.setRegistered = setRegistered
    }

    /// A recorder, named by key, started or stopped listening.
    func recorder(_ key: Key, isListening: Bool) {
        if isListening {
            listening.insert(key)
        } else {
            listening.remove(key)
        }
        if listening.isEmpty {
            resumeAll()
        } else {
            // The app's recorders and the settings process's each have one of these; each puts back only its own.
            // A hotkey that was just given a new combination is registered again, so it is released again here.
            for (key, hotkey) in hotkeys() where !hotkey.isStandingDown && isRegistered(hotkey) {
                standingDown.insert(key)
                setRegistered(hotkey, false)
            }
        }
    }

    /// Puts every hotkey back to work, also when the recorders went away without saying they stopped.
    func resumeAll() {
        listening = []
        let all = hotkeys()
        for key in standingDown {
            if let hotkey = all[key] {
                setRegistered(hotkey, true)
            }
        }
        standingDown = []
    }
}
