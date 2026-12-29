//
//  HIDEventManager+SoundItem.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension HIDEventManager {
    // MARK: Handle Sound Item Volume

    /// Changes the volume for a scroll that started on the Sound item. Returns whether the scroll was the
    /// item's, so it doesn't also show or hide items.
    func handleSoundItemScroll(with event: NSEvent, appState: AppState) -> Bool {
        let steps = soundItemScroll.steps(
            for: ScrollSample(event),
            isEnabled: configuration.changeVolumeOnSoundItem,
            isOverSoundItem: { isMouseOnSoundItem(appState: appState) }
        )
        guard let steps else { return false }
        SoundItemVolume().change(by: steps)
        return true
    }

    /// Mutes or unmutes for a middle click on the Sound item.
    func handleSoundItemMiddleClick(with event: NSEvent, appState: AppState) {
        guard
            configuration.changeVolumeOnSoundItem,
            event.buttonNumber == CGMouseButton.center.rawValue,
            isMouseOnSoundItem(appState: appState)
        else {
            return
        }
        SoundItemVolume().toggleMute()
    }

    private func isMouseOnSoundItem(appState: AppState) -> Bool {
        guard let screen = NSScreen.screenWithMouse, isMouseInsideMenuBar(screen: screen) else { return false }
        return managedItem(appState: appState, at: MouseHelpers.locationCoreGraphics)?.tag.isSoundItem ?? false
    }
}
