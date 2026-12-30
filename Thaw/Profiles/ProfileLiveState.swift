//
//  ProfileLiveState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Carries a profile's settings into the running app, and captures the app's current state for one.
@MainActor
enum ProfileLiveState {
    private static let diagLog = DiagLog(category: "ProfileManager")

    /// Returns whether the apply may restart apps for its spacing.
    static func applySnapshot(_ profile: Profile, to appState: AppState, relaunchesApps: Bool, spacingRelaunchApproved: Bool) -> Bool {
        profile.generalSettings.apply(to: appState.settings)
        profile.advancedSettings.merged(onto: .capture(from: appState.settings), storesAlwaysHiddenSection: profile.storesAlwaysHiddenSection)
            .apply(to: appState.settings)

        let hotkeys = ProfileHotkeyMerge.merged(
            current: HotkeyBindingStore.actions.rawBindings(), profile: profile.hotkeys, knownActions: profile.hotkeyActions
        )
        HotkeyBindingStore.actions.setRawBindings(hotkeys)
        for hotkey in appState.settings.hotkeys.hotkeys {
            guard let data = hotkeys[hotkey.action.rawValue] else {
                hotkey.keyCombination = nil
                continue
            }
            do {
                hotkey.keyCombination = try HotkeyBindingStore.combination(from: data)
            } catch {
                diagLog.error(
                    "Failed to decode hotkey for \(hotkey.action.rawValue): \(error)"
                )
            }
        }

        // Install the fallback template before per-display entries. Profiles
        // created on another machine may not contain this display's UUID.
        appState.settings.displaySettings.globalConfiguration = profile.globalDisplayConfiguration

        // Set before the configurations, whose change applies spacing under these settings.
        let relaunchSettings = ProfileRelaunchSafety.apply(profile, to: appState.settings.displaySettings)
        let mayRelaunch = ProfileRelaunchSafety.relaunchesApps(requested: relaunchesApps, settings: relaunchSettings, approved: spacingRelaunchApproved)
        if relaunchesApps, !mayRelaunch, relaunchSettings.applyMode == .relaunchApps {
            diagLog.info("Profile \(profile.name): restarting apps needs confirmation; saving spacing without relaunching")
        }
        appState.settings.displaySettings.assignConfigurations(profile.displayConfigurations, writeOnly: !mayRelaunch)
        appState.settings.displaySettings.unconfirmedSpacingProfileScope = profile.unconfirmedSpacingProfileScope
        appState.appearanceManager.configuration = profile.appearanceConfiguration

        Defaults.set(
            profile.menuBarLayout.customNames,
            forKey: .menuBarItemCustomNames
        )

        // Apply per-item hotkeys to UserDefaults, then rebuild the live hotkey
        // objects so the restored bindings register immediately.
        HotkeyBindingStore.items.setRawBindings(profile.menuBarLayout.itemHotkeys ?? [:])
        appState.menuBarManager.rebuildItemHotkeys()

        // Resolve layout against this profile's groups, not the outgoing profile's.
        appState.groupFolders.apply(profile.menuBarLayout, to: appState.itemGroupManager)

        // Set badge placement before layout so late arrivals use the profile-defined spot.
        if let placement = profile.menuBarLayout.newItemsPlacement {
            appState.itemManager.applyNewItemsPlacement(placement)
        }
        return mayRelaunch
    }

    /// Everything a profile captures from the running app, with menuBarLayout in place of the live
    /// layout when given. The one list of captured fields, so every kind of update saves the same ones.
    static func capturedContent(from appState: AppState, menuBarLayout: MenuBarLayoutSnapshot? = nil) -> ProfileContent {
        ProfileContent(
            generalSettings: GeneralSettingsSnapshot.capture(from: appState.settings),
            advancedSettings: AdvancedSettingsSnapshot.capture(from: appState.settings),
            hotkeys: HotkeyBindingStore.actions.rawBindings(),
            hotkeyActions: ProfileHotkeyMerge.currentActions,
            displayConfigurations: appState.settings.displaySettings.configurations,
            globalDisplayConfiguration: appState.settings.displaySettings.globalConfiguration,
            confirmSpacingRelaunch: appState.settings.displaySettings.confirmSpacingRelaunch,
            unconfirmedSpacingProfileScope: appState.settings.displaySettings.unconfirmedSpacingProfileScope,
            spacingApplyMode: appState.settings.displaySettings.spacingApplyMode,
            appearanceConfiguration: appState.appearanceManager.configuration,
            menuBarLayout: menuBarLayout ?? captureCurrentLayout(
                from: appState.itemManager,
                groups: appState.itemGroupManager.snapshot()
            )
        )
    }

    /// Share profile capture with preview diffs so closed apps and transient widgets do not produce promised but unapplied moves.
    static func currentLayoutSnapshot(from appState: AppState) -> MenuBarLayoutSnapshot {
        captureCurrentLayout(
            from: appState.itemManager,
            groups: appState.itemGroupManager.snapshot()
        )
    }

    /// Depend only on the item manager and defaults so capture and rearm tests need no AppState.
    static func captureCurrentLayout(
        from itemManager: MenuBarItemManager,
        groups: MenuBarItemGroupSet
    ) -> MenuBarLayoutSnapshot {
        let computedItemOrder = itemManager.computeSectionOrder(
            from: itemManager.itemCache
        )
        let persistedSectionOrder = MenuBarEngineDefaults.store.dictionary(
            forKey: SavedSectionOrderDefaults.key
        ) as? [String: [String]] ?? [:]

        // An empty cache without a display ID is not meaningful; preserve mirrored assignments rather than erase the profile.
        let itemOrder: [String: [String]] = if computedItemOrder.isEmpty,
                                               itemManager.itemDisplayID == nil,
                                               !persistedSectionOrder.isEmpty
        {
            persistedSectionOrder
        } else {
            computedItemOrder
        }
        // macOS 27 membership lives in RuntimeSectionController; mirror curated cache order for complete visible/hidden profile snapshots.
        let savedSectionOrder: [String: [String]] = itemOrder
        let pinnedHiddenBundleIDs = MenuBarEngineDefaults.store.array(
            forKey: "MenuBarItemManager.pinnedHiddenBundleIDs"
        ) as? [String] ?? []
        let pinnedAlwaysHiddenBundleIDs = MenuBarEngineDefaults.store.array(
            forKey: "MenuBarItemManager.pinnedAlwaysHiddenBundleIDs"
        ) as? [String] ?? []
        let customNames = Defaults.dictionary(
            forKey: .menuBarItemCustomNames
        ) as? [String: String] ?? [:]
        let itemHotkeys = HotkeyBindingStore.items.rawBindings()

        // Apply requires itemOrder and savedSectionOrder to agree; computeSectionOrder preserves closed apps and filters transient widgets.
        // Direct cache iteration would route closed saved apps through unmanaged placement instead of their saved section.
        var itemSectionMap = [String: String]()
        for (sectionKey, uids) in itemOrder {
            for uid in uids {
                itemSectionMap[uid] = sectionKey
            }
        }

        return MenuBarLayoutSnapshot(
            savedSectionOrder: savedSectionOrder,
            pinnedHiddenBundleIDs: pinnedHiddenBundleIDs,
            pinnedAlwaysHiddenBundleIDs: pinnedAlwaysHiddenBundleIDs,
            customNames: customNames,
            itemSectionMap: itemSectionMap,
            itemOrder: itemOrder,
            newItemsPlacement: itemManager.newItemsPlacement,
            itemHotkeys: itemHotkeys,
            itemGroups: groups
        ).including(.saved())
    }
}
