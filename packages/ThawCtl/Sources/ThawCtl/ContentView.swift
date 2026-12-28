//
//  ContentView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// The developer harness for the thaw:// control plane.
///
/// Not product UI and not localized: ThawCtl has no target in
/// Thaw.xcodeproj, is built only by packages/ThawCtl/build.sh, and never reaches a
/// user's machine. The labels here are deliberately terse and speak in the
/// URL scheme's own vocabulary, because the only reader is someone holding
/// SettingsURIHandler.swift open next to it.
struct ContentView: View {
    @State private var engine: ThawCtlEngine

    @State private var setKey = ""
    @State private var setValue = ""
    @State private var toggleKey = ""
    @State private var getKey = ""
    @State private var displayUUID = ""

    init(engine: ThawCtlEngine) {
        self.engine = engine
    }

    var body: some View {
        HSplitView {
            controlPanel
            responsePanel
        }
    }

    // MARK: - Control Panel

    private var controlPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                actionSection
                setSection
                toggleSection
                getSection
                authorizeSection
            }
            .padding()
        }
        .frame(minWidth: 320)
    }

    private var actionSection: some View {
        GroupBox("Quick Actions") {
            VStack(spacing: 6) {
                HStack {
                    actionButton("Toggle Hidden", action: "toggle-hidden")
                    actionButton("Always Hidden", action: "toggle-always-hidden")
                }
                HStack {
                    actionButton("Search", action: "search")
                    actionButton("Toggle Bar", action: "toggle-thawbar")
                }
                HStack {
                    actionButton("App Menus", action: "toggle-application-menus")
                    actionButton("Zen Mode", action: "toggle-zen-mode")
                }
                HStack {
                    actionButton("Settings", action: "open-settings")
                    Button("Dump Item List") { engine.sendDumpItems() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(4)
        }
    }

    private func actionButton(_ label: String, action: String) -> some View {
        Button(label) { engine.sendAction(action) }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .frame(maxWidth: .infinity)
    }

    private var setSection: some View {
        GroupBox("Set Setting (thaw://set)") {
            VStack(spacing: 6) {
                HStack {
                    Text("Setting key:")
                    TextField("Example: autoRehide", text: $setKey)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    Text("Value:")
                    TextField("true or false", text: $setValue)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .frame(width: 70)
                }
                Button("Send Set") { engine.sendSet(key: setKey, value: setValue, display: displayUUID) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(setKey.isEmpty || setValue.isEmpty)
            }
            .padding(4)
        }
    }

    private var toggleSection: some View {
        GroupBox("Toggle Setting (thaw://toggle)") {
            VStack(spacing: 6) {
                Picker("Setting key:", selection: $toggleKey) {
                    Text("Pick a key…").tag("")
                    ForEach(booleanKeys, id: \.self) { key in
                        Text(key).tag(key)
                    }
                }
                .pickerStyle(.menu)
                Button("Send Toggle") { engine.sendToggle(key: toggleKey, display: displayUUID) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(toggleKey.isEmpty)
            }
            .padding(4)
        }
    }

    private var getSection: some View {
        GroupBox("Get Setting (thaw://get → thawctl://callback)") {
            VStack(spacing: 6) {
                Picker("Setting key:", selection: $getKey) {
                    Text("Pick a key…").tag("")
                    ForEach(getKeys, id: \.self) { key in
                        Text(key).tag(key)
                    }
                }
                .pickerStyle(.menu)
                Button("Send Get") { engine.sendGet(key: getKey, display: displayUUID) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(getKey.isEmpty)
            }
            .padding(4)
        }
    }

    private var authorizeSection: some View {
        GroupBox("Authorization") {
            VStack(spacing: 6) {
                Button("Request Authorization") { engine.sendAuthorize() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Text("Asks Thaw to show its approval dialog for this app")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
        }
    }

    /// Keep this list in step with SettingsURIHandler.keyTable in
    /// Thaw/System/SettingsURIHandler.swift, and with the flags in
    /// Thaw/System/PerDisplayURIKeys.swift. ThawCtl is a separate package and
    /// cannot import the app target, so the names are repeated rather than
    /// derived. Only writable keys belong here; getKeys lists the read-only ones.
    private var booleanKeys: [String] {
        [
            "showThawIcon", "showHiddenAppBadges", "customThawIconIsTemplate", "simpleMode",
            "showSettingDescriptions", "showDockIconWithSettings", "blackSettingsBackground",
            "lockThawBarPosition", "useThawBarOnNotchOverflow", "thawBarHandOff",
            "useThawBarOnlyOnNotchedDisplay", "thawBarLocationOnHotkey",
            "showOnClick", "showOnHover", "showOnScroll", "changeVolumeOnSoundItem",
            "autoRehide", "enableAlwaysHiddenSection", "showAllSectionsOnUserDrag",
            "hideApplicationMenus", "enableSecondaryContextMenu", "showMenuBarTooltips",
            "autoZenWhileSharingScreen", "enableDiagnosticLogging",
            "enableMenuBarItemOverflow",
            "enableExperimentalOverflowPrevention", "alwaysUseAppIconForMenuBarItems",
            "captureHiddenItemsAutomatically",
            "enableMenuBarItemDescenders", "enableSwapBar",
            "swapOnThawIconClick", "searchOnThawIconClick", "showAlwaysHiddenOnIconDoubleClick",
            "fetchReleaseNotes", "showReleaseNotesAfterUpdate", "showSpaceIndicator",
            "enableRecordingWatch", "zenModeWhileRecording",
            "enableDesktopMenuHiding",
            // Per display: the Display UUID field names one, and Thaw picks its default displays without it.
            "useThawBar", "alwaysShowHiddenItems", "thawBarTrimsItemMargins", "thawBarShowsItemNames", "useThawBarForAlwaysHidden",
        ]
    }

    private var getKeys: [String] {
        ["all"] + booleanKeys + [
            "enableExperimentalSystemItemHiding",
            "rehideInterval", "tempShowInterval", "showOnHoverDelay", "tooltipDelay",
            "iconRefreshInterval",
            "menuBarOrderFulfillmentTimeout", "rehideStrategy", "settingsAppearance",
            "thawBarLocation", "thawBarLayout", "gridColumns",
            "thawBarItemScale", "thawBarItemSpacing", "itemSpacingOffset",
            "version", "displays",
        ]
    }

    // MARK: - Response Panel

    private var responsePanel: some View {
        VStack(spacing: 0) {
            // Display UUID field
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Display UUID (optional):")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Blank", text: $displayUUID)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .controlSize(.small)
                }
                Text("When blank, Set and Toggle use the setting's default displays and Get reads the active one.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(6)

            Divider()

            // Timeline
            List {
                ForEach(engine.log) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(entry.direction.rawValue)
                                .font(.caption2)
                                .foregroundStyle(entry.direction == .sent ? .blue : .green)
                                .fontWeight(.semibold)
                            Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text(entry.message)
                            .font(.caption)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.plain)
        }
        .frame(minWidth: 280)
    }
}
