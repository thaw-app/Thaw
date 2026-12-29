//
//  ThawBarSettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The Thaw Bar page: per-display fields, the look, and the app-wide options.
///
/// Spacing and the template for new displays live on the Displays pane, which owns the relaunch-guarded apply.
struct ThawBarSettingsPane: View {
    @Environment(AppState.self) private var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    @Bindable var displaySettings: DisplaySettingsManager

    /// The display the controls below edit. Nil until the page first appears,
    /// and whenever the chosen display drops out of the known displays.
    @State private var selectedDisplayUUID: String?

    @State private var tab = ThawBarTab.display

    var body: some View {
        ThawForm {
            ThawSection {
                let configuration = displaySettings.configuration(for: previewTarget)
                ThawBarPreview(
                    itemManager: appState.itemManager,
                    layout: configuration.thawBarLayout,
                    gridColumns: configuration.gridColumns,
                    useThawBar: configuration.useThawBar,
                    displayID: previewDisplayID,
                    itemSpacing: configuration.thawBarItemSpacing,
                    trimsItemMargins: configuration.thawBarTrimsItemMargins,
                    itemScale: configuration.thawBarItemScale,
                    showsItemNames: configuration.thawBarShowsItemNames && configuration.thawBarLocation != .menuBar,
                    useThawBarForAlwaysHidden: configuration.useThawBarForAlwaysHidden
                )
            }

            SettingsTabbedRows(
                selection: $tab,
                tabs: ThawBarTab.allCases,
                tabForSection: ThawBarTab.init(section:)
            ) { tab in
                switch tab {
                case .display:
                    displayPicker
                    if let uuid = editedDisplayUUID {
                        roomSection(for: uuid)
                        configurationControls(for: uuid)
                    }
                case .look:
                    // The look sits under the preview it changes; it applies on every display.
                    ThawSection {
                        Text("These choices apply to the \(Constants.displayName) Bar on every display.")
                            .font(ThawType.detail)
                            .foregroundStyle(ThawInk.supporting)
                    }
                    ThawBarAppearanceEditor(configuration: Bindable(appState.appearanceManager).configuration)
                case .allDisplays:
                    ThawSection("Options for all displays") {
                        appWideOptions
                    }
                }
            }
        }
        .onAppear {
            // Open on the first connected display, so the page shows something the user can act on.
            if selectedDisplayUUID == nil {
                selectedDisplayUUID = displaySettings.displays.first(where: { $0.isConnected })?.id
            }
        }
        // The Displays overview opens this page on the display it shows.
        .onChange(of: appState.navigationState.requestedSettingsSelection, initial: true) {
            let requested = SettingsSearchNavigation.consumeSelection(navigationState: appState.navigationState) { selection in
                if case let .display(uuid) = selection { uuid } else { nil }
            }
            if let requested {
                selectedDisplayUUID = requested
                tab = .display
            }
        }
    }

    // MARK: - Display choice

    /// The chosen display, or the first known one when the choice is unset or no longer known.
    private var editedDisplayUUID: String? {
        let displays = displaySettings.displays
        if let selectedDisplayUUID, displays.contains(where: { $0.id == selectedDisplayUUID }) {
            return selectedDisplayUUID
        }
        return displays.first?.id
    }

    /// With no display known yet, the preview shows the template new displays start from.
    private var previewTarget: DisplaySettingsManager.ConfigurationTarget {
        editedDisplayUUID.map { .display($0) } ?? .template
    }

    /// The display ID for the previewed display when it is connected; nil otherwise.
    private var previewDisplayID: CGDirectDisplayID? {
        displaySettings.displays.first { $0.id == editedDisplayUUID && $0.isConnected }?.displayID
    }

    /// Which display the controls below edit.
    @ViewBuilder
    private var displayPicker: some View {
        let displays = displaySettings.displays

        ThawSection {
            Text("Applies to")
        } content: {
            if displays.isEmpty {
                Text(Self.noDisplaysNote(simpleMode: isSimpleMode))
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
            } else {
                DisplaySpatialSelector(
                    displays: displays,
                    selectedDisplayID: Binding(
                        get: { editedDisplayUUID },
                        set: { selectedDisplayUUID = $0 }
                    )
                )
                if let display = displays.first(where: { $0.id == editedDisplayUUID }) {
                    Text(verbatim: display.name)
                        .annotation { displayAnnotation }
                }
            }
        }
    }

    /// Simple Mode has no Template tab in Displays, so it doesn't point there.
    static func noDisplaysNote(simpleMode: Bool) -> LocalizedStringResource {
        simpleMode ? "No displays are known yet." : "No displays are known yet. Settings for new displays are in Displays, under Template."
    }

    @ViewBuilder
    private var displayAnnotation: some View {
        if let display = displaySettings.displays.first(where: { $0.id == editedDisplayUUID }),
           !display.isConnected
        {
            Text("\(display.name) is disconnected. You can still edit its saved configuration; it applies when this display reconnects.")
        }
    }

    /// What Thaw does when hidden items don't fit, why it last did it here, and the notch switch.
    private func roomSection(for uuid: String) -> some View {
        let notice = ThawBarFallbackNotice.content(
            for: appState.menuBarManager.thawBarFallbacks.last(on: previewDisplayID),
            settingIsOn: displaySettings.configuration(forUUID: uuid).useThawBar,
            simpleMode: isSimpleMode
        )
        return ThawSection {
            Text("When there isn't room")
        } content: {
            Text("When hidden items don't fit in the menu bar, \(Constants.displayName) shows them in the \(Constants.displayName) Bar instead, so none are lost.")
                .font(ThawType.detail)
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)

            if let notice {
                ThawBarFallbackNotice(content: notice)
            }

            Toggle(
                "Open items the notch pushes out in the Thaw Bar",
                isOn: Binding(
                    get: { appState.settings.thawBar.useThawBarOnNotchOverflow },
                    set: { appState.settings.thawBar.useThawBarOnNotchOverflow = $0 }
                )
            )
            .annotation("When items don't fit beside the notch, the \(Constants.displayName) Bar shows the ones macOS pushed out. Turn off to reveal inline only; pushed-out items stay hidden until there's room. This applies on every display.")
            .settingsSearchAnchor("general.useThawBarOnNotchOverflow")
            .fullModeOnly()
        }
    }

    // MARK: - Per-display controls

    private func configurationControls(for uuid: String) -> some View {
        let target = DisplaySettingsManager.ConfigurationTarget.display(uuid)
        return ThawSection {
            Text("Behavior")
        } content: {
            ThawBarConfigurationControls(
                bindings: displaySettings.thawBarBindings(for: target),
                useThawBarForAlwaysHidden: displaySettings.configuration(forUUID: uuid).useThawBarForAlwaysHidden
                    && appState.settings.layout.isAlwaysHiddenSectionEnabled,
                context: .display
            ) {
                // Only matters while the bar is off here and Always Hidden is on.
                if !displaySettings.configuration(forUUID: uuid).useThawBar,
                   appState.settings.layout.isAlwaysHiddenSectionEnabled
                {
                    Toggle(
                        "Open Always Hidden in the \(Constants.displayName) Bar",
                        isOn: displaySettings.binding(for: target, \.useThawBarForAlwaysHidden) { $0.withUseThawBarForAlwaysHidden($1) }
                    )
                    .annotation("Hidden items still show in the menu bar. Showing Always Hidden there would open Hidden too.")
                    .settingsSearchAnchor("displays.useThawBarForAlwaysHidden")
                    .fullModeOnly()
                }
            }
        }
    }

    // MARK: - App-wide options

    /// The notch switch, app-wide too, sits with what happens when there isn't room.
    @ViewBuilder
    private var appWideOptions: some View {
        let placement = ThawBarShortcutPlacement(opensAtPointer: appState.settings.thawBar.thawBarLocationOnHotkey)
        ThawPicker("When opened by a shortcut", selection: Binding(
            get: { placement },
            set: { appState.settings.thawBar.thawBarLocationOnHotkey = $0.opensAtPointer }
        )) {
            ForEach(ThawBarShortcutPlacement.allCases) { placement in
                Text(placement.localized).tag(placement)
            }
        }
        .settingsSearchAnchor("general.thawBarLocationOnHotkey")
        .annotation(Self.shortcutNote(placement))

        Toggle(
            "Lock \(Constants.displayName) Bar position",
            isOn: Binding(
                get: { appState.settings.thawBar.lockThawBarPosition },
                set: { appState.settings.thawBar.lockThawBarPosition = $0 }
            )
        )
        .settingsSearchAnchor("general.lockThawBarPosition")
        .annotation("Keeps the \(Constants.displayName) Bar where it opens. Turn off to drag it by its background; it opens in its usual place again next time.")

        Toggle(isOn: Binding(
            get: { appState.settings.thawBar.thawBarHandOff },
            set: { appState.settings.thawBar.thawBarHandOff = $0 }
        )) {
            NewFeatureLabel("Show hidden items in an approved app")
        }
        .annotation("An app you approved in Privacy can show these items itself, in the notch for example. \(Constants.displayName) asks it to, and opens the \(Constants.displayName) Bar if the app doesn't answer.")
        .settingsSearchAnchor("general.thawBarHandOff")
        .fullModeOnly()
    }

    private static func shortcutNote(_ placement: ThawBarShortcutPlacement) -> LocalizedStringResource {
        switch placement {
        case .location:
            "Keyboard shortcuts, the Shortcuts app and Control Center open the \(Constants.displayName) Bar where Location says. This applies on every display."
        case .pointer:
            "Keyboard shortcuts, the Shortcuts app and Control Center open the \(Constants.displayName) Bar centered on the pointer, wherever it is on the screen. This applies on every display."
        }
    }
}

nonisolated enum ThawBarTab: CaseIterable, ThawTab {
    case display
    case look
    case allDisplays

    /// The tab holding a search result's section.
    init?(section: String) {
        guard section == "Options for all displays" else { return nil }
        self = .allDisplays
    }

    var title: LocalizedStringResource {
        switch self {
        case .display: "Display"
        case .look: "Look"
        case .allDisplays: "All Displays"
        }
    }

    var systemImage: String {
        switch self {
        case .display: "display"
        case .look: "paintbrush"
        case .allDisplays: NewFeatures.areTagged ? "sparkles" : "rectangle.on.rectangle"
        }
    }
}

#if DEBUG
    #Preview("Thaw Bar") {
        SettingsPagePreview(
            prepare: { $0.settings.displaySettings.addPreviewSavedDisplay() },
            page: { ThawBarSettingsPane(displaySettings: $0.settings.displaySettings) }
        )
    }
#endif
