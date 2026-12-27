//
//  SearchIndex+Reveal.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: Reveal Settings

    /// Reveal and rehide controls live on the Visibility pane, so their search
    /// entries route to .visibility. The property: links are unchanged.
    static let revealEntries: [SearchEntry] = [
        SearchEntry(
            id: "displays.useThawBar",
            title: "Where hidden items appear",
            descriptionText: String(localized: "Choose whether hidden items appear in the menu bar or in the \(Constants.displayName) Bar below it."),
            pane: .visibility,
            section: "Reveal hidden items",
            keywords: String(
                localized: "ice bar, thaw bar, use thaw bar, separate bar, hidden, turn on, turn off, off, in the menu bar, inline, don't fit, no room",
                comment: "Words that find the Where hidden items appear setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "visibility.showOnHoverDelay",
            title: "Hover delay",
            descriptionText: String(localized: "How long the pointer rests on the menu bar before hidden items show."),
            pane: .visibility,
            section: "Reveal hidden items",
            keywords: String(
                localized: "hover, delay, wait, pointer",
                comment: "Words that find the Hover delay setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("showOnHoverDelay")
        ),
        SearchEntry(
            id: "visibility.tooltipDelay",
            title: "Name delay",
            descriptionText: String(localized: "How long the pointer rests on an item before its name shows."),
            pane: .visibility,
            section: "On hover",
            keywords: String(
                localized: "tooltip, name, delay, hover",
                comment: "Words that find the Name delay setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("tooltipDelay")
        ),
        SearchEntry(
            id: "visibility.enableRecordingWatch",
            title: "Camera and microphone alerts",
            descriptionText: String(localized: "A short notice when the camera or microphone turns on."),
            pane: .visibility,
            section: "Zen Mode",
            keywords: String(
                localized: "camera, microphone, alert, notice, recording, call",
                comment: "Words that find the Camera and microphone alerts setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("enableRecordingWatch")
        ),
        SearchEntry(
            id: "general.showOnClick",
            title: "Show on click",
            descriptionText: String(localized: "Click an empty area of the menu bar to show hidden menu bar items."),
            pane: .visibility,
            section: "Reveal hidden items",
            keywords: String(
                localized: "click, show, hidden",
                comment: "Words that find the Show on click setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("showOnClick")
        ),
        SearchEntry(
            id: "advanced.enableSwapBar",
            title: "Show Swap Bar",
            descriptionText: String(localized: "A strip under the menu bar that trades your shown and hidden items in one click."),
            pane: .visibility,
            section: "Swap shown and hidden",
            keywords: String(
                localized: "swap, switch, exchange, groups, shown, hidden, bar, strip, floating, controls, profile, zen, toggle, top, menu bar, right-click, transport",
                comment: "Words that find the Show Swap Bar setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("enableSwapBar")
        ),
        SearchEntry(
            id: "general.showOnHover",
            title: "Show on hover",
            descriptionText: String(localized: "Hover over an empty area of the menu bar or the \(Constants.displayName) icon to show hidden menu bar items."),
            pane: .visibility,
            section: "Reveal hidden items",
            keywords: String(
                localized: "hover, show, hidden, mouse",
                comment: "Words that find the Show on hover setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("showOnHover")
        ),
        SearchEntry(
            id: "general.showOnScroll",
            title: "Show on scroll",
            descriptionText: String(localized: "Scroll or swipe in the menu bar to show hidden menu bar items."),
            pane: .visibility,
            section: "Reveal hidden items",
            keywords: String(
                localized: "scroll, swipe, show, hidden, gesture",
                comment: "Words that find the Show on scroll setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("showOnScroll")
        ),
        SearchEntry(
            id: "visibility.changeVolumeOnSoundItem",
            title: "Change volume over the Sound item",
            descriptionText: String(localized: "Scroll up or down over Sound in the menu bar, and middle-click it to mute. Works with Apple's item and the \(Constants.displayName) one."),
            pane: .visibility,
            section: "On scroll",
            keywords: String(
                localized: "scroll, volume, sound, mute, unmute, middle-click, wheel, louder, quieter, speaker",
                comment: "Words that find the Change volume over the Sound item setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("changeVolumeOnSoundItem")
        ),
        SearchEntry(
            id: "general.autoRehide",
            title: "Hide items again",
            descriptionText: String(localized: "Choose when hidden items you showed go away again: never, when you click elsewhere, when you switch apps, or after a delay."),
            pane: .visibility,
            section: "After revealing",
            keywords: String(
                localized: "rehide, auto, automatic, automatically rehide, hide, never, click elsewhere, switch apps, focus, timed, delay, seconds, minute, strategy, interval",
                comment: "Words that find the Hide items again setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("autoRehide")
        ),
        SearchEntry(
            id: "general.tempShowInterval",
            title: "Keep opened items in the menu bar for",
            descriptionText: String(localized: "How long a hidden menu bar item you open from search or the Thaw Bar stays in the menu bar before it hides again."),
            pane: .visibility,
            section: "After revealing",
            keywords: String(
                localized: "temp, temporary, temporarily shown, show, delay, seconds, hide again",
                comment: "Words that find the Keep opened items in the menu bar for setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("tempShowInterval")
        ),
    ]
}
