//
//  VisibilitySettings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import Observation
import ThawUI

/// Model for the Visibility page's settings.
@MainActor
@Observable
final class VisibilitySettings: SettingsURIHandling {
    var showOnHoverDelay = Defaults.DefaultValue.showOnHoverDelay {
        didSet { Defaults.save(showOnHoverDelay, replacing: oldValue, for: .showOnHoverDelay) }
    }

    var tooltipDelay = Defaults.DefaultValue.tooltipDelay {
        didSet { Defaults.save(tooltipDelay, replacing: oldValue, for: .tooltipDelay) }
    }

    /// Enables tooltips in the actual menu bar, not just panels and settings.
    var showMenuBarTooltips = Defaults.DefaultValue.showMenuBarTooltips {
        didSet { Defaults.save(showMenuBarTooltips, replacing: oldValue, for: .showMenuBarTooltips) }
    }

    /// Automatic zen mode for mirroring or sharing; see PresentationMonitor for detection limits.
    var autoZenWhileSharingScreen = Defaults.DefaultValue.autoZenWhileSharingScreen {
        didSet { Defaults.save(autoZenWhileSharingScreen, replacing: oldValue, for: .autoZenWhileSharingScreen) }
    }

    /// Readouts show item text below the bar on hover; no reads or drawing while disabled, and no polling without a visible readout.
    var enableMenuBarItemDescenders = Defaults.DefaultValue.enableMenuBarItemDescenders {
        didSet { Defaults.save(enableMenuBarItemDescenders, replacing: oldValue, for: .enableMenuBarItemDescenders) }
    }

    var enableSwapBar = Defaults.DefaultValue.enableSwapBar {
        didSet { Defaults.save(enableSwapBar, replacing: oldValue, for: .enableSwapBar) }
    }

    /// Whether a plain click on the Thaw icon swaps Visible and Hidden instead
    /// of revealing the hidden section. A click does one thing, so this and
    /// searchOnThawIconClick turn each other off.
    var swapOnThawIconClick = Defaults.DefaultValue.swapOnThawIconClick {
        didSet {
            guard oldValue != swapOnThawIconClick else { return }
            Defaults.set(swapOnThawIconClick, forKey: .swapOnThawIconClick)
            if swapOnThawIconClick {
                searchOnThawIconClick = false
            }
        }
    }

    /// Whether a plain click on the Thaw icon opens Search Menu Bar Items
    /// instead of revealing the hidden section.
    var searchOnThawIconClick = Defaults.DefaultValue.searchOnThawIconClick {
        didSet {
            guard oldValue != searchOnThawIconClick else { return }
            Defaults.set(searchOnThawIconClick, forKey: .searchOnThawIconClick)
            if searchOnThawIconClick {
                swapOnThawIconClick = false
            }
        }
    }

    var showAlwaysHiddenOnIconDoubleClick = Defaults.DefaultValue.showAlwaysHiddenOnIconDoubleClick {
        didSet { Defaults.save(showAlwaysHiddenOnIconDoubleClick, replacing: oldValue, for: .showAlwaysHiddenOnIconDoubleClick) }
    }

    /// Samples camera presence and per-app microphone activity only while enabled.
    var enableRecordingWatch = Defaults.DefaultValue.enableRecordingWatch {
        didSet { Defaults.save(enableRecordingWatch, replacing: oldValue, for: .enableRecordingWatch) }
    }

    /// Presenter mode: collapse the menu bar to zen mode while the camera or
    /// microphone is in use. Rides the recording watch's detector.
    var zenModeWhileRecording = Defaults.DefaultValue.zenModeWhileRecording {
        didSet { Defaults.save(zenModeWhileRecording, replacing: oldValue, for: .zenModeWhileRecording) }
    }

    /// Pointer-following announcements can be pinned for visibility away from the desk.
    /// Resolve each event so changes apply immediately; disconnected targets fall back to the primary display.
    var recordingWatchScreen = Defaults.DefaultValue.recordingWatchScreen {
        didSet { Defaults.save(recordingWatchScreen.storageKey, replacing: oldValue.storageKey, for: .recordingWatchScreen) }
    }

    /// Defaults to the shared HUD center, with alternatives to keep announcements out of the work area.
    /// Read per event so placement changes need no relaunch.
    var recordingWatchPlacement = Defaults.DefaultValue.recordingWatchPlacement {
        didSet { Defaults.save(recordingWatchPlacement.rawValue, replacing: oldValue.rawValue, for: .recordingWatchPlacement) }
    }

    /// Search opens at its saved location, centered, or at the pointer; defaults to inspector.
    /// Read on each opening rather than watched because Settings focus closes the panel.
    var menuBarSearchPresentation = Defaults.DefaultValue.menuBarSearchPresentation {
        didSet { Defaults.save(menuBarSearchPresentation.rawValue, replacing: oldValue.rawValue, for: .menuBarSearchPresentation) }
    }

    /// A Boolean value that indicates whether the hidden section
    /// should be shown when the mouse pointer clicks in an empty
    /// area of the menu bar.
    var showOnClick = Defaults.DefaultValue.showOnClick {
        didSet { Defaults.save(showOnClick, replacing: oldValue, for: .showOnClick) }
    }

    /// A Boolean value that indicates whether the hidden section
    /// should be shown when the mouse pointer hovers over an
    /// empty area of the menu bar.
    var showOnHover = Defaults.DefaultValue.showOnHover {
        didSet { Defaults.save(showOnHover, replacing: oldValue, for: .showOnHover) }
    }

    /// A Boolean value that indicates whether the hidden section
    /// should be shown or hidden when the user scrolls in the
    /// menu bar.
    var showOnScroll = Defaults.DefaultValue.showOnScroll {
        didSet { Defaults.save(showOnScroll, replacing: oldValue, for: .showOnScroll) }
    }

    /// Whether scrolling over the Sound item changes the volume and a
    /// middle click on it mutes.
    var changeVolumeOnSoundItem = Defaults.DefaultValue.changeVolumeOnSoundItem {
        didSet { Defaults.save(changeVolumeOnSoundItem, replacing: oldValue, for: .changeVolumeOnSoundItem) }
    }

    /// A Boolean value that indicates whether the hidden section
    /// should automatically rehide.
    var autoRehide = Defaults.DefaultValue.autoRehide {
        didSet { Defaults.save(autoRehide, replacing: oldValue, for: .autoRehide) }
    }

    /// A strategy that determines how the auto-rehide feature works.
    var rehideStrategy = Defaults.DefaultValue.rehideStrategy {
        didSet { Defaults.save(rehideStrategy.rawValue, replacing: oldValue.rawValue, for: .rehideStrategy) }
    }

    /// How long the auto-rehide feature waits before hiding, under every RehideStrategy.
    var rehideInterval = Defaults.DefaultValue.rehideInterval {
        didSet { Defaults.save(rehideInterval, replacing: oldValue, for: .rehideInterval) }
    }

    /// Time interval temporarily shown menu bar items remain visible.
    var tempShowInterval = Defaults.DefaultValue.tempShowInterval {
        didSet { Defaults.save(tempShowInterval, replacing: oldValue, for: .tempShowInterval) }
    }

    @ObservationIgnored
    private var settingsURIChanges: AnyCancellable?

    func performSetup() {
        loadInitialState()
        settingsURIChanges = subscribeToSettingsURIChanges()
    }

    /// Reads the stored values.
    func loadInitialState() {
        Defaults.ifPresent(key: .showOnHoverDelay, assign: &showOnHoverDelay)
        Defaults.ifPresent(key: .tooltipDelay, assign: &tooltipDelay)
        Defaults.ifPresent(key: .showMenuBarTooltips, assign: &showMenuBarTooltips)
        Defaults.ifPresent(key: .autoZenWhileSharingScreen, assign: &autoZenWhileSharingScreen)
        Defaults.ifPresent(key: .enableMenuBarItemDescenders, assign: &enableMenuBarItemDescenders)
        // Read the legacy key only when the current key is absent. Assigning
        // it first would write it over the current key through didSet.
        if Defaults.object(forKey: .enableSwapBar) == nil {
            Defaults.ifPresent(key: .legacyEnableTransportBar, assign: &enableSwapBar)
        }
        Defaults.removeObject(forKey: .legacyEnableTransportBar)
        Defaults.ifPresent(key: .enableSwapBar, assign: &enableSwapBar)
        Defaults.ifPresent(key: .swapOnThawIconClick, assign: &swapOnThawIconClick)
        Defaults.ifPresent(key: .searchOnThawIconClick, assign: &searchOnThawIconClick)
        Defaults.ifPresent(key: .showAlwaysHiddenOnIconDoubleClick, assign: &showAlwaysHiddenOnIconDoubleClick)
        Defaults.ifPresent(key: .enableRecordingWatch, assign: &enableRecordingWatch)
        Defaults.ifPresent(key: .zenModeWhileRecording, assign: &zenModeWhileRecording)
        Defaults.ifPresent(key: .recordingWatchScreen) { (raw: String) in
            if let choice = RecordingWatchScreen.from(storageKey: raw) {
                recordingWatchScreen = choice
            }
        }
        Defaults.ifPresent(key: .recordingWatchPlacement) { (raw: String) in
            if let placement = ThawHUDPlacement(rawValue: raw) {
                recordingWatchPlacement = placement
            }
        }
        Defaults.ifPresent(key: .menuBarSearchPresentation) { (raw: String) in
            if let presentation = SearchPresentation(storedValue: raw) {
                menuBarSearchPresentation = presentation
            }
        }
        Defaults.ifPresent(key: .showOnClick, assign: &showOnClick)
        Defaults.ifPresent(key: .showOnHover, assign: &showOnHover)
        Defaults.ifPresent(key: .showOnScroll, assign: &showOnScroll)
        Defaults.ifPresent(key: .changeVolumeOnSoundItem, assign: &changeVolumeOnSoundItem)
        Defaults.ifPresent(key: .autoRehide, assign: &autoRehide)
        Defaults.ifPresent(key: .rehideInterval, assign: &rehideInterval)
        Defaults.ifPresent(key: .tempShowInterval, assign: &tempShowInterval)
        Defaults.ifPresent(key: .rehideStrategy) { rawValue in
            if let strategy = RehideStrategy(rawValue: rawValue) {
                rehideStrategy = strategy
            }
        }
    }

    /// The thaw:// keys of this page's Bool settings.
    private static let uriBoolKeys: [String: ReferenceWritableKeyPath<VisibilitySettings, Bool>] = [
        "showMenuBarTooltips": \.showMenuBarTooltips,
        "autoZenWhileSharingScreen": \.autoZenWhileSharingScreen,
        "enableMenuBarItemDescenders": \.enableMenuBarItemDescenders,
        "enableSwapBar": \.enableSwapBar,
        "swapOnThawIconClick": \.swapOnThawIconClick,
        "searchOnThawIconClick": \.searchOnThawIconClick,
        "showAlwaysHiddenOnIconDoubleClick": \.showAlwaysHiddenOnIconDoubleClick,
        "enableRecordingWatch": \.enableRecordingWatch,
        "zenModeWhileRecording": \.zenModeWhileRecording,
        "showOnClick": \.showOnClick,
        "showOnHover": \.showOnHover,
        "showOnScroll": \.showOnScroll,
        "changeVolumeOnSoundItem": \.changeVolumeOnSoundItem,
        "autoRehide": \.autoRehide,
    ]

    /// The thaw:// keys of this page's Double settings.
    private static let uriDoubleKeys: [String: ReferenceWritableKeyPath<VisibilitySettings, Double>] = [
        "showOnHoverDelay": \.showOnHoverDelay,
        "tooltipDelay": \.tooltipDelay,
        "rehideInterval": \.rehideInterval,
        "tempShowInterval": \.tempShowInterval,
    ]

    /// Applies a thaw:// settings change for one of this page's keys.
    func handleExternalSettingsChange(_ notification: Notification) {
        if applySettingsURIChange(notification, bools: Self.uriBoolKeys, doubles: Self.uriDoubleKeys) {
            return
        }
        // Enums arrive as raw integers.
        if notification.userInfo?["key"] as? String == "rehideStrategy", let rawEnumValue = notification.userInfo?["rawEnumValue"] as? Int, let strategy = RehideStrategy(rawValue: rawEnumValue), rehideStrategy != strategy {
            rehideStrategy = strategy
        }
    }
}
