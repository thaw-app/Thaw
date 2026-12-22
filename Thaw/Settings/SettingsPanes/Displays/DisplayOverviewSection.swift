//
//  DisplayOverviewSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import SwiftUI
import ThawUI

/// The overview under the display arrangement: what the selected display does, gathered from the pages that
/// set it, each row opening its page on this display. Read-only, so it never duplicates a control.
extension DisplaySettingsPane {
    func overviewSection(for display: DisplaySettingsManager.DisplayInfo) -> some View {
        ThawSection {
            Text(display.name)
        } content: {
            if !display.isConnected {
                Text("Not connected. Its settings apply when it connects again.")
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(overviewRows(for: display)) { row in
                DisplayOverviewRowButton(row: row) {
                    SettingsSearchNavigation.showSetting(
                        row.destination.setting,
                        selecting: row.destination.selection,
                        navigationState: appState.navigationState
                    )
                }
            }
            overviewActions(for: display)
        }
        // Read again as the page opens, as Profiles does, in case a Space came or went.
        .onAppear { appState.spaceDirectory.refresh() }
    }

    func overviewRows(for display: DisplaySettingsManager.DisplayInfo) -> [DisplayOverview.Row] {
        DisplayOverview.rows(
            displayID: display.id,
            configuration: displaySettings.configuration(forUUID: display.id),
            facts: DisplayOverview.Facts(
                showsEveryItemByWidth: display.displayID.map(displaySettings.wideDisplayRule.showsEveryItem(on:)) ?? false,
                lookOnBuiltInDisplayOnly: appState.settings.appearance.showLookOnBuiltInDisplayOnly,
                isBuiltIn: display.displayID.map { CGDisplayIsBuiltin($0) != 0 },
                profile: profileChoice(for: display.id),
                spacesWithSettings: DisplayOverview.spacesWithSettings(
                    on: display.id,
                    knownDisplayIDs: Set(displaySettings.displays.map(\.id)),
                    choices: appState.spaceMenuBarKeeper.choices,
                    spaces: appState.spaceDirectory.spaces
                )
            )
        )
    }

    /// The profile a display switches to. None switches while Profiles is off.
    func profileChoice(for displayID: String) -> DisplayOverview.ProfileChoice? {
        guard appState.profilesFeature.isOn,
              let profile = appState.profileManager.profiles.first(where: { $0.associatedDisplayUUID == displayID })
        else { return nil }
        return DisplayOverview.ProfileChoice(id: profile.id, name: profile.name)
    }

    @ViewBuilder
    private func overviewActions(for display: DisplaySettingsManager.DisplayInfo) -> some View {
        let sources = DisplayOverview.copySources(
            for: display.id,
            in: displaySettings.displays,
            configuration: displaySettings.configuration(forUUID:)
        )
        let canCompare = displaySettings.displays.count > 1
        if !sources.isEmpty || canCompare {
            HStack(spacing: ThawSpacing.compact) {
                Spacer(minLength: 0)
                if !sources.isEmpty {
                    Menu("Copy Settings From") {
                        ForEach(sources) { source in
                            Button(ProfileSwitchesSection.label(for: source)) {
                                copySettings(displaySettings.configuration(forUUID: source.id), to: display)
                            }
                        }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.settingsGlass)
                    .fixedSize()
                    .help(Text("Copy another display’s settings onto \(display.name)"))
                }
                if canCompare {
                    Button("Compare…") {
                        isComparing = true
                    }
                    .buttonStyle(.settingsGlass)
                    .help(Text("See which settings differ between two displays"))
                }
            }
        }
    }

    /// Two displays side by side, starting from the one selected.
    var compareSheet: some View {
        DisplayCompareSheet(
            displays: displaySettings.displays,
            firstID: selectedDisplay?.id ?? "",
            settings: DisplaySetting.compared(alwaysHiddenSectionIsOn: appState.settings.layout.isAlwaysHiddenSectionEnabled),
            configuration: { displaySettings.configuration(forUUID: $0) },
            profileName: { profileChoice(for: $0)?.name }
        )
    }
}

/// One overview row: the setting, its value as it is now and a chevron, opening the page that changes it.
/// No hover or motion of its own, as in System Settings, so a new selection only swaps the words.
struct DisplayOverviewRowButton: View {
    let row: DisplayOverview.Row
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.gutter) {
                Text(row.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: row.value.text)
                    .foregroundStyle(ThawInk.supporting)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.right")
                    .font(ThawType.micro.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape([.interaction, .focusEffect], Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(hint))
        .accessibilityLabel(Text(row.title))
        .accessibilityValue(Text(verbatim: row.value.text))
        .accessibilityHint(Text(hint))
    }

    /// Where the row goes, said for VoiceOver and the pointer.
    private var hint: LocalizedStringResource {
        let pane = SearchIndex.entry(withID: row.destination.setting)?.pane
        guard let pane, pane != .displays else { return "Shows the setting on this page" }
        return "Opens \(String(localized: pane.localized))"
    }
}
