//
//  ThawIconGestureRows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// One row per gesture on the Thaw icon, each with the one thing it does, under an icon to try them on.
struct ThawIconGestureRows: View {
    @Environment(AppState.self) private var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    @Bindable var general: GeneralSettings
    @Bindable var visibility: VisibilitySettings

    /// The gesture last tried on the tile, which it keeps naming.
    @State private var lastTried: ThawIconGesture?
    /// The row lit for the gesture just tried, until the light fades.
    @State private var lit: ThawIconGesture?
    @State private var tries = 0

    private var setup: ThawIconGestureSetup {
        ThawIconGestureSetup(settings: appState.settings)
    }

    var body: some View {
        let setup = setup
        Group {
            ThawIconTryTile(
                imageSet: general.thawIcon,
                gestures: ThawIconGesture.allCases,
                result: lastTried.map { ($0, setup.action(for: $0)) },
                onTry: tryGesture
            )
            .task(id: tries) {
                guard lit != nil else { return }
                try? await Task.sleep(for: SettingsSearchFlash.duration)
                guard !Task.isCancelled else { return }
                lit = nil
            }
            clickRow
                .gestureRowLit(lit == .click)
            doubleClickRow
                .fullModeOnly()
            if setup.isAlwaysHiddenSectionEnabled {
                readOnlyRow(.optionClick, setup: setup)
            }
            rightClickRow
                .gestureRowLit(lit == .rightClick)
        }
        .thawAnimation(ThawMotion.quick, value: lit, reduced: .fade)
    }

    private func tryGesture(_ gesture: ThawIconGesture) {
        lastTried = gesture
        lit = gesture
        tries += 1
        AccessibilityAnnouncements.post(String(localized: setup.action(for: gesture).sentence))
    }

    // MARK: Rows

    private var clickRow: some View {
        let choice = ThawIconClickChoice(swapsOnClick: visibility.swapOnThawIconClick, searchesOnClick: visibility.searchOnThawIconClick)
        return ThawPicker("Click", selection: Binding(get: { choice }, set: { $0.save(to: visibility) })) {
            ForEach(ThawIconClickChoice.options(simpleMode: isSimpleMode, including: choice)) { option in
                Text(option.title).tag(option)
            }
        }
        .settingsSearchAnchor("general.searchOnThawIconClick")
        // One row holds both click settings, and an anchor names one row, so swap's sits behind it.
        .background {
            Color.clear.settingsSearchAnchor("visibility.swapOnThawIconClick")
        }
        .annotation(Self.clickExplanation(choice))
    }

    private static func clickExplanation(_ choice: ThawIconClickChoice) -> LocalizedStringResource {
        switch choice {
        case .showHiddenItems: "A second click hides them again."
        case .swap: "Your shown and hidden items trade places until you click again."
        case .search: "Search Menu Bar Items opens instead of the hidden items."
        }
    }

    /// Double-click only reaches Always Hidden, so without that section the row says how to turn it on.
    @ViewBuilder
    private var doubleClickRow: some View {
        if appState.settings.layout.isAlwaysHiddenSectionEnabled {
            ThawPicker("Double-click", selection: $visibility.showAlwaysHiddenOnIconDoubleClick) {
                Text("Show Always Hidden").tag(true)
                Text("Nothing").tag(false)
            }
            .settingsSearchAnchor("advanced.showAlwaysHiddenOnIconDoubleClick")
            .annotation(
                visibility.showAlwaysHiddenOnIconDoubleClick
                    ? "The first of the two clicks does what a click does."
                    : "A double-click counts as two clicks."
            )
            .gestureRowLit(lit == .doubleClick)
        } else {
            LabeledContent("Always Hidden is off") {
                Button("Open Layout") {
                    SettingsSearchNavigation.selectSidebarPane(.menuBarLayout, navigationState: appState.navigationState)
                }
                .buttonStyle(.settingsGlass)
            }
            .settingsSearchAnchor("advanced.showAlwaysHiddenOnIconDoubleClick")
            .annotation("Turn on Always Hidden in Layout to show it with a double-click or an Option-click.")
        }
    }

    private var rightClickRow: some View {
        ThawPicker("Right-click", selection: $general.iconPanePlacement) {
            Text("Open the pane under the icon").tag(PanelPlacement.underIcon)
            Text("Open the pane as a sidebar").tag(PanelPlacement.sidebar)
        }
        .settingsSearchAnchor("general.iconPanePlacement")
        .annotation("The pane holds your menu bar's apps by section. A Control-click opens it too.")
    }

    /// A gesture with nothing to choose, shown with what it does.
    private func readOnlyRow(_ gesture: ThawIconGesture, setup: ThawIconGestureSetup) -> some View {
        LabeledContent {
            Text(setup.action(for: gesture).sentence)
                .foregroundStyle(ThawInk.supporting)
        } label: {
            Text(gesture.title)
        }
        .gestureRowLit(lit == gesture)
    }
}

// MARK: - Lit row

private extension View {
    /// Lights the row for the gesture just tried on the tile, as a search result's row flashes.
    func gestureRowLit(_ isLit: Bool) -> some View {
        background {
            RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
                .fill(Color.accentColor.opacity(isLit ? SettingsSearchFlash.opacity : 0))
                .padding(-SettingsSearchFlash.outset)
                .allowsHitTesting(false)
        }
        .thawSelectionCue(isSelected: isLit)
    }
}

#if DEBUG
    #Preview("Thaw icon gestures") {
        GeneralSettingsPreview { appState in
            ThawIconGestureRows(general: appState.settings.general, visibility: appState.settings.visibility)
        }
    }

    #Preview("With Always Hidden") {
        GeneralSettingsPreview(
            prepare: { $0.settings.layout.enableAlwaysHiddenSection = true },
            content: { appState in
                ThawIconGestureRows(general: appState.settings.general, visibility: appState.settings.visibility)
            }
        )
    }

    #Preview("Simple Mode") {
        GeneralSettingsPreview { appState in
            ThawIconGestureRows(general: appState.settings.general, visibility: appState.settings.visibility)
                .environment(\.settingsSimpleMode, true)
        }
    }
#endif
