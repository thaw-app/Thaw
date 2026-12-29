//
//  MenuBarAccessPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The Visibility pane: where hidden items appear, revealing and rehiding, Zen Mode, the Swap Bar, search and hover.
struct MenuBarAccessPane: View {
    @Environment(AppState.self) private var appState
    @Bindable var settings: VisibilitySettings
    /// Set in the settings process, where the app turns Zen Mode off.
    var remote = SettingsRemote.current
    @AppStorage(Defaults.Key.showSearchShortcutBar.rawValue) private var showSearchShortcutBar = Defaults.DefaultValue.showSearchShortcutBar
    @AppStorage(Defaults.Key.rememberSearchQuery.rawValue) private var rememberSearchQuery = Defaults.DefaultValue.rememberSearchQuery

    var body: some View {
        SettingsPageForm {
            ThawSection("Reveal hidden items") {
                HiddenItemsPlacementRow()
                ShowHiddenItemsOnRow(settings: settings)
                HoverDelayRow(settings: settings)
                ModuleOfferRow.showWhileAppRuns(moduleHost: appState.moduleHost, navigationState: appState.navigationState)
            }
            .thawAnimation(ThawMotion.settle, value: settings.showOnHover)
            .thawAnimation(ThawMotion.settle, value: appState.moduleHost.isEnabled(.triggers))

            ThawSection("After revealing") {
                RehideChoiceRow(settings: settings)
                RehideDelayRow(settings: settings)
                tempShowIntervalRow
            }
            .thawAnimation(ThawMotion.settle, value: settings.autoRehide)
            .thawAnimation(ThawMotion.settle, value: settings.rehideStrategy)

            ThawSection("Zen Mode") {
                ZenModeNotice(requests: appState.menuBarManager.automaticZenRequests) {
                    VisibilitySettingsLink.turnOffZenMode(appState.menuBarManager, remote: remote)
                }
                ZenModeWhileRow(settings: settings)
                RecordingAlertRows(settings: settings)
            }
            .thawAnimation(ThawMotion.settle, value: settings.enableRecordingWatch)
            .thawAnimation(ThawMotion.settle, value: appState.menuBarManager.automaticZenRequests.cause)
            .fullModeOnly()

            ThawSection("Swap shown and hidden") {
                swapBarToggle
            }
            .fullModeOnly()

            ThawSection("Menu bar search") {
                searchPresentationPicker
                Toggle("Show shortcut bar", isOn: $showSearchShortcutBar)
                    .settingsSearchAnchor("general.showSearchShortcutBar")
                    .annotation("The bar under the results with Settings, Rename, Actions and their keyboard shortcuts. The shortcuts work either way.")
                Toggle("Remember last search", isOn: $rememberSearchQuery)
                    .settingsSearchAnchor("general.rememberSearchQuery")
                    .annotation("Open search with the text you last typed.")
            }
            .fullModeOnly()

            ThawSection("On hover") {
                HoverReadoutsRow(settings: settings)
                TooltipDelayRow(settings: settings)
            }
            .thawAnimation(ThawMotion.settle, value: settings.showMenuBarTooltips)
            .fullModeOnly()

            ThawSection("On scroll") {
                soundItemVolumeToggle
            }
            .fullModeOnly()
        } chrome: {
            $0.sliderLabelAlignment()
        }
    }

    // MARK: - Swap

    /// The Swap Bar makes swapping one click; the note names the other ways so the toggle doesn't read as the only one.
    private var swapBarToggle: some View {
        Toggle("Show Swap Bar", isOn: $settings.enableSwapBar)
            .settingsSearchAnchor("advanced.enableSwapBar")
            .annotation(
                "A strip under the menu bar that trades your shown and hidden items in one click.",
                more: """
                The hidden items move onto the menu bar and the shown ones move off, each group \
                in its own order. It's a real layout change, so it lasts through a relaunch until \
                you swap back. The Swap Bar also holds the active profile, the section toggles \
                and Zen Mode, and never takes focus from your app. Without it, swap with a \
                keyboard shortcut, a Shortcuts action, or the More menu in Settings.
                """
            )
    }

    // MARK: - Sound

    private var soundItemVolumeToggle: some View {
        Toggle(isOn: $settings.changeVolumeOnSoundItem) { NewFeatureLabel("Change volume over the Sound item") }
            .settingsSearchAnchor("visibility.changeVolumeOnSoundItem")
            .annotation("Scroll up or down over Sound in the menu bar, and middle-click it to mute. Works with Apple's item and the \(Constants.displayName) one.")
    }

    // MARK: - Rehide

    private var tempShowIntervalRow: some View {
        SecondsSliderRow(
            "Keep opened items in the menu bar for",
            value: $settings.tempShowInterval,
            in: 0 ... 30,
            step: 1
        )
        .settingsSearchAnchor("general.tempShowInterval")
        .annotation("How long a hidden menu bar item you open from search or the Thaw Bar stays in the menu bar before it hides again.")
    }

    // MARK: - Search

    private var searchPresentationPicker: some View {
        ThawPicker("Panel layout", selection: $settings.menuBarSearchPresentation) {
            ForEach(SearchPresentation.allCases) { presentation in
                Text(presentation.localized).tag(presentation)
            }
        }
        .settingsSearchAnchor("general.menuBarSearchPresentation")
        .annotation {
            Text(settings.menuBarSearchPresentation.summary)
        }
    }
}

#if DEBUG
    /// The settings change only the preview's preferences: the app state is never started, so nothing
    /// watches them, and Turn Off Zen Mode goes over the preview link, which drops it.
    #Preview("Visibility") {
        SettingsPagePreview { appState in
            MenuBarAccessPane(settings: appState.settings.visibility)
        }
    }

    /// Simple Mode leaves out Zen Mode, the Swap Bar, search and hover.
    #Preview("Visibility in Simple Mode") {
        SettingsPagePreview { appState in
            MenuBarAccessPane(settings: appState.settings.visibility)
                .environment(\.settingsSimpleMode, true)
        }
    }
#endif
