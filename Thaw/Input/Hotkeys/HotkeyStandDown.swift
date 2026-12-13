//
//  HotkeyStandDown.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Stands every Thaw hotkey down while a recorder listens and puts them back when the last one stops.
/// A registered combination never reaches the window in front, so the recorder would not see those keys.
@MainActor
final class HotkeyStandDown {
    /// A recorder that listens: one in the app, named by its hotkey, or one in the settings process, by its target.
    enum Recorder: Hashable {
        case app(ObjectIdentifier)
        case settings(HotkeysSettingsLink.Target)
    }

    private let isRegistered: (Hotkey) -> Bool
    private let setRegistered: (Hotkey, Bool) -> Void
    /// Every hotkey that has claimed a combination: the app's own, each profile's and each item's.
    private let hotkeys = NSHashTable<Hotkey>.weakObjects()
    private var listening = Set<Recorder>()
    /// The hotkeys released for the recorders. Settings keeps showing them as set.
    private var standingDown = Set<ObjectIdentifier>()

    init(
        isRegistered: @escaping (Hotkey) -> Bool = { $0.isEnabled },
        setRegistered: @escaping (Hotkey, Bool) -> Void = { hotkey, isRegistered in
            if isRegistered {
                hotkey.enable()
            } else {
                hotkey.standDown()
            }
        }
    ) {
        self.isRegistered = isRegistered
        self.setRegistered = setRegistered
    }

    func isStandingDown(_ hotkey: Hotkey) -> Bool {
        standingDown.contains(ObjectIdentifier(hotkey))
    }

    func recorder(_ recorder: Recorder, isListening: Bool) {
        if isListening {
            listening.insert(recorder)
        } else {
            listening.remove(recorder)
        }
        settle()
    }

    /// A settings process that ended can't say its recorders stopped. The app's own may still listen.
    func settingsProcessEnded() {
        listening = listening.filter {
            if case .settings = $0 { false } else { true }
        }
        settle()
    }

    /// A hotkey that claims its combination while a recorder listens, such as one just recorded, is released like the rest.
    func didRegister(_ hotkey: Hotkey) {
        hotkeys.add(hotkey)
        if !listening.isEmpty {
            release(hotkey)
        }
    }

    /// A hotkey switched off while it stood down stays off when the recorders stop.
    func didDisable(_ hotkey: Hotkey) {
        standingDown.remove(ObjectIdentifier(hotkey))
    }

    private func settle() {
        guard listening.isEmpty else {
            for hotkey in hotkeys.allObjects where isRegistered(hotkey) && !hotkey.isStandingDown {
                release(hotkey)
            }
            return
        }
        let released = standingDown
        standingDown = []
        for hotkey in hotkeys.allObjects where released.contains(ObjectIdentifier(hotkey)) {
            setRegistered(hotkey, true)
        }
    }

    private func release(_ hotkey: Hotkey) {
        standingDown.insert(ObjectIdentifier(hotkey))
        setRegistered(hotkey, false)
    }
}
