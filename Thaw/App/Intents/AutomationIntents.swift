//
//  AutomationIntents.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppIntents

/// Sets Zen Mode to a state, so an automation gets the same result however often it runs.
struct SetZenModeIntent: AppIntent {
    static nonisolated(unsafe) var title: LocalizedStringResource = "Set Zen Mode"
    static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Turn Zen Mode on or off. It stays that way if it already is.",
        categoryName: "Menu Bar"
    )

    @Parameter(title: "Zen Mode", default: true)
    var isOn: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Turn Zen Mode \(\.$isOn)")
    }

    init() {
        // AppIntents creates the action, then fills in its parameter.
    }

    init(isOn: Bool) {
        self.isOn = isOn
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let menuBarManager = thawAppState()?.menuBarManager else {
            throw ThawIntentError.appNotReady
        }
        if menuBarManager.isZenModeActive == isOn {
            // Otherwise Zen Mode turned on by a recording would still end with it.
            menuBarManager.automaticZenRequests.takeManualOwnership(turningOn: isOn)
        } else {
            menuBarManager.toggleZenMode()
        }
        return .result()
    }
}

struct SearchMenuBarItemsIntent: AppIntent {
    static nonisolated(unsafe) var title: LocalizedStringResource = "Search Menu Bar Items"
    static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Open Thaw's search for menu bar items.",
        categoryName: "Menu Bar"
    )

    @MainActor
    func perform() async throws -> some IntentResult {
        // Search opens nothing until the menu bar manager is set up.
        guard let appState = thawAppState(), appState.menuBarManager.appState != nil else {
            throw ThawIntentError.appNotReady
        }
        appState.menuBarManager.searchPanel.show()
        return .result()
    }
}

struct ToggleThawBarIntent: AppIntent {
    static nonisolated(unsafe) var title: LocalizedStringResource = "Toggle Thaw Bar"
    static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Turn the Thaw Bar on or off for the display with the active menu bar.",
        categoryName: "Menu Bar"
    )

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let appState = thawAppState() else {
            throw ThawIntentError.appNotReady
        }
        HotkeyAction.enableThawBar.perform(appState: appState)
        return .result()
    }
}

/// Returns no value when no profile is active, which Shortcuts can test for with If. With profiles off it
/// throws instead, so the person learns why there is never one.
struct GetActiveProfileIntent: AppIntent {
    static nonisolated(unsafe) var title: LocalizedStringResource = "Get Active Menu Bar Profile"
    static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Get the Thaw menu bar profile in use.",
        categoryName: "Profiles"
    )

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ProfileEntity?> {
        guard let appState = thawAppState() else {
            throw ThawIntentError.appNotReady
        }
        guard appState.profilesFeature.isOn else {
            throw ThawIntentError.profilesOff
        }
        let manager = appState.profileManager
        let active = manager.profiles.first { $0.id == manager.activeProfileID }
        return .result(value: active.map { ProfileEntity(id: $0.id.uuidString, name: $0.name) })
    }
}
