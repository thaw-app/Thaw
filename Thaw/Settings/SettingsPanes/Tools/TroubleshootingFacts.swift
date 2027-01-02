//
//  TroubleshootingFacts.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import AppKit

/// What the checks read, taken from the running app at one moment. Nothing here is changed by reading it.
nonisolated struct TroubleshootingFacts: Codable, Equatable, Sendable {
    /// The Thaw icon as macOS has it.
    enum IconPlacement: String, Codable, Sendable {
        case inMenuBar
        case turnedOff
        case deniedBySystem
        case menuBarFull
        case notPlaced
        case outsideApplications
    }

    /// The icon gesture that shows Always Hidden, the first one that does.
    enum AlwaysHiddenGesture: String, Codable, Sendable {
        case doubleClick
        case optionClick
    }

    /// The active profile and why it is active, when the app recorded why.
    struct ActiveProfile: Codable, Equatable, Sendable {
        var name: String
        var activation: ProfileActivation?
    }

    /// A connected display and what decides whether its hidden items show in the Thaw Bar.
    struct Display: Codable, Equatable, Sendable {
        var name: String
        var uuid: String?
        var usesThawBar = false
        var usesThawBarForAlwaysHidden = false
        var fallback: ThawBarFallback?
    }

    var hasAccessibility = true
    var hasLayoutAccess = true
    var itemCount = 0
    /// Running apps whose items Thaw expected and cannot see.
    var appsOutOfReach: [String] = []

    var icon = IconPlacement.inMenuBar
    var iconClick = ThawIconClickChoice.showHiddenItems
    var alwaysHiddenGesture: AlwaysHiddenGesture?

    var isOutOfRoom = false
    /// Visible items macOS is not drawing, by name.
    var notDrawn: [String] = []
    /// The undrawn Visible items macOS leaves off under the Standard hiding method.
    var hiddenByMacOS: [HiddenByMacOSWarning.Item] = []
    /// Apps switched off in System Settings › Menu Bar, or nil when Thaw can't read that list.
    var switchedOffApps: [String]? = []

    var hiddenItemCount = 0
    var isAlwaysHiddenSectionEnabled = false
    var alwaysHiddenItems: [String] = []
    var revealsFromMenuBar = true
    var zenCause: ZenModeCause?

    var isManualArrangement = false
    var activeProfile: ActiveProfile?
    var displays: [Display] = []

    var drawsOwnLook = false
    var activeSpaceHasOwnLook = false
    var otherSpacesHaveOwnLook = false
}

extension TroubleshootingFacts {
    /// How long the page waits for the app. Gathering takes no time unless the app is stuck.
    static let patience = Duration.seconds(10)

    /// The facts as the page reads them: itself in the app, and from the app in the settings process.
    @MainActor
    static func read(_ appState: AppState, remote: SettingsRemote?) async throws -> TroubleshootingFacts {
        guard let remote else { return live(appState) }
        return try await remote.request(ToolsLink.checks, Data(), patience: patience)
    }

    /// Reads the facts from the running app. Only the app has the permissions, the item walk and the menu bar,
    /// so the settings process asks it for these over the link.
    @MainActor
    static func live(_ appState: AppState, now: ContinuousClock.Instant = .now) -> TroubleshootingFacts {
        let settings = appState.settings
        let items = appState.itemManager
        let menuBar = appState.menuBarManager
        let appearance = appState.appearanceManager
        let visible = items.managedItems(for: .visible)
        let shortfall = BarShortfall.current(
            since: appState.nativeOverflowPresence.since(on: items.itemDisplayID),
            itemInventory: items.inventory,
            usesNativeHiding: settings.layout.enableNativeAppHiding,
            now: now
        )
        let gestures = ThawIconGestureSetup(settings: settings)
        let otherSpaceLooks = appearance.spaceOverrides.count - (appearance.activeSpaceHasOverride ? 1 : 0)

        let optionClick: AlwaysHiddenGesture? = gestures.action(for: .optionClick) == .toggleAlwaysHidden ? .optionClick : nil
        let alwaysHiddenGesture = gestures.action(for: .doubleClick) == .showAlwaysHidden ? .doubleClick : optionClick

        return TroubleshootingFacts(
            hasAccessibility: appState.permissions.accessibility.hasPermission,
            hasLayoutAccess: appState.permissions.fullDiskAccess.hasPermission,
            itemCount: items.inventory.managedItemTags.count,
            appsOutOfReach: items.unseenHostBundleIDs.sorted().map(appName),
            icon: iconPlacement(appState),
            iconClick: ThawIconClickChoice(
                swapsOnClick: settings.visibility.swapOnThawIconClick,
                searchesOnClick: settings.visibility.searchOnThawIconClick
            ),
            alwaysHiddenGesture: alwaysHiddenGesture,
            isOutOfRoom: shortfall.isOutOfRoom,
            notDrawn: LayoutBanner.namesNotDrawn(visibleItems: visible, notDrawnTags: items.itemsNotShownOnBarTags),
            hiddenByMacOS: shortfall.hiddenByMacOS,
            switchedOffApps: MenuBarAllowState.canReadList
                ? menuBar.nativeAppHidingExperiment.userSwitchedOffBundleIDs.sorted().map(appName)
                : nil,
            hiddenItemCount: items.managedItems(for: .hidden).count,
            isAlwaysHiddenSectionEnabled: settings.layout.isAlwaysHiddenSectionEnabled,
            alwaysHiddenItems: Array(items.managedItems(for: .alwaysHidden).map(\.displayName).uniqued()),
            revealsFromMenuBar: settings.visibility.showOnClick || settings.visibility.showOnHover || settings.visibility.showOnScroll,
            zenCause: menuBar.automaticZenRequests.cause,
            isManualArrangement: settings.layout.menuBarArrangementMode == .manual,
            activeProfile: activeProfile(appState),
            displays: displays(appState),
            drawsOwnLook: appearance.needsOverlayPanels(for: appearance.effectiveConfiguration),
            activeSpaceHasOwnLook: appearance.activeSpaceHasOverride,
            otherSpacesHaveOwnLook: otherSpaceLooks > 0
        )
    }

    @MainActor
    private static func iconPlacement(_ appState: AppState) -> IconPlacement {
        guard appState.settings.general.showThawIcon else { return .turnedOff }
        guard let item = appState.menuBarManager.controlItem(withName: .visible) else { return .notPlaced }
        return switch ControlItem.blockToShow(item.placementBlock, runsOutsideApplications: ControlItem.runsOutsideApplications) {
        case .deniedBySystem: .deniedBySystem
        case .menuBarFull: .menuBarFull
        case .unknown: .notPlaced
        case .outsideApplications: .outsideApplications
        case nil: item.isAddedToMenuBar ? .inMenuBar : .notPlaced
        }
    }

    @MainActor
    private static func displays(_ appState: AppState) -> [Display] {
        let displaySettings = appState.settings.displaySettings
        let usesAlwaysHidden = appState.settings.layout.isAlwaysHiddenSectionEnabled
        return displaySettings.displays.filter(\.isConnected).map { display in
            let configuration = displaySettings.configuration(forUUID: display.id)
            return Display(
                name: display.name,
                uuid: display.id,
                usesThawBar: configuration.useThawBar,
                usesThawBarForAlwaysHidden: configuration.useThawBarForAlwaysHidden && usesAlwaysHidden,
                fallback: display.displayID.flatMap { appState.menuBarManager.thawBarFallbacks.last(on: $0) }
            )
        }
    }

    @MainActor
    private static func activeProfile(_ appState: AppState) -> ActiveProfile? {
        let manager = appState.profileManager
        guard appState.profilesFeature.isOn, let active = manager.profiles.first(where: { $0.id == manager.activeProfileID }) else {
            return nil
        }
        return ActiveProfile(name: active.name, activation: manager.activationState.activation.flatMap { $0.profileID == active.id ? $0 : nil })
    }

    @MainActor
    private static func appName(_ bundleID: String) -> String {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName ?? bundleID
    }
}
