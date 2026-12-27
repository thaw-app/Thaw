//
//  ModuleOpenRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawModuleKit
import ThawUI

/// A module's own controls: its on/off switch, and Open… while it is on.
/// A module that isn't installed says so instead of offering a switch that
/// can do nothing.
struct ModuleControls: View {
    @Bindable var moduleHost: ModuleHost
    let identifier: String
    let name: String
    /// Off on a page that shows all the module offers.
    var showsOpen = true

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            if let url = moduleHost.url(ofModule: identifier) {
                if showsOpen, moduleHost.isEnabled(identifier) {
                    Button("Open…") { Task { await moduleHost.start(url, showingWindow: true) } }
                        .buttonStyle(.settingsGlass)
                }
                Toggle(isOn: Binding(
                    get: { moduleHost.isEnabled(identifier) },
                    set: { enabled in Task { await moduleHost.setEnabled(enabled, identifier: identifier) } }
                )) {
                    Text(verbatim: name)
                }
                .labelsHidden()
                .toggleStyle(.switch)
            } else if !moduleHost.awaitsModules {
                Text("Not installed")
                    .foregroundStyle(ThawInk.supporting)
            }
        }
    }
}

/// One quiet line on a page whose feature a module adds, while the module is off and could run,
/// with the button that turns it on and opens its page. It goes once the module is on, and
/// Simple Mode, which leaves the modules out, never shows it.
struct ModuleOfferRow: View {
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    @Bindable var moduleHost: ModuleHost
    let navigationState: AppNavigationState
    let module: ModuleIdentifier
    let text: LocalizedStringResource
    let button: LocalizedStringResource

    /// Visibility's line under the ways to reveal hidden items.
    static func showWhileAppRuns(moduleHost: ModuleHost, navigationState: AppNavigationState) -> Self {
        Self(
            moduleHost: moduleHost,
            navigationState: navigationState,
            module: .triggers,
            text: "To show items while an app runs, turn on Triggers.",
            button: "Turn On Triggers"
        )
    }

    var body: some View {
        if !isSimpleMode, !moduleHost.isEnabled(module), ModuleOffer.canTurnOn(module, in: moduleHost) {
            LabeledContent {
                Button(button) {
                    ModuleOffer.turnOn(module, moduleHost: moduleHost)
                    SettingsSearchNavigation.selectSidebarPane(ModulesSettingsPane.pane(for: module.rawValue), navigationState: navigationState)
                }
                .buttonStyle(.settingsGlass)
            } label: {
                Text(text)
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A row for a feature that lives in a module, with the module's switch
/// right there, so the feature turns on where it is described.
struct ModuleOpenRow: View {
    @Environment(AppState.self) private var appState
    let module: ModuleIdentifier
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    var showsOpen = true

    var body: some View {
        LabeledContent {
            ModuleControls(
                moduleHost: appState.moduleHost,
                identifier: module.rawValue,
                name: appState.moduleHost.url(ofModule: module).flatMap { appState.moduleHost.modules[$0]?.manifest?.name } ?? module.rawValue,
                showsOpen: showsOpen
            )
        } label: {
            ThawRowLabel(title, detail: detail)
        }
    }
}
