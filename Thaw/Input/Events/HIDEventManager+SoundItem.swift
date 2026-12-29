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
        guard configuration.changeVolumeOnSoundItem else {
            // A gesture that lasts until the setting is on again isn't the item's.
            soundItemScroll = SoundItemScroll()
            return false
        }
        guard
            let steps = soundItemScroll.steps(for: ScrollSample(event), isOverSoundItem: { isMouseOnSoundItem(appState: appState) })
        else {
            return false
        }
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
