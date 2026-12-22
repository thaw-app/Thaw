//
//  Profile.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import ThawModuleKit

// MARK: - ProfileMetadata

/// Lightweight struct for listing profiles without loading full data.
nonisolated struct ProfileMetadata: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    /// The display UUID this profile auto-activates for, or nil for manual-only.
    var associatedDisplayUUID: String?
    /// The cached display name, used when the display is disconnected.
    var associatedDisplayName: String?
    /// The reboot-stable key of the Space this profile auto-activates for,
    /// or nil if manual-only. See Bridging.getSpacePersistentKeys().
    var associatedSpaceKey: String?
    /// The user-facing label for the associated Space. Spaces have no system
    /// name, so this is the label current when the association was made.
    var associatedSpaceName: String?
    /// Whether drags and Layout edits are saved into this profile while it is
    /// active. Nil in manifests written before the switch, which reads as on.
    var keepsLayoutChangesSetting: Bool?
    /// Whether Thaw applies this profile's layout again when it starts with
    /// the profile already active. Nil reads as off.
    var reappliesAtLaunchSetting: Bool?

    var keepsLayoutChanges: Bool {
        keepsLayoutChangesSetting ?? true
    }

    var reappliesAtLaunch: Bool {
        reappliesAtLaunchSetting ?? false
    }
}

// MARK: - MenuBarLayoutSnapshot

/// A codable snapshot of the menu bar item layout.
nonisolated struct MenuBarLayoutSnapshot: Codable, Equatable {
    var savedSectionOrder: [String: [String]]
    var pinnedHiddenBundleIDs: [String]
    var pinnedAlwaysHiddenBundleIDs: [String]
    var customNames: [String: String]

    /// Section key ("visible", "hidden", "alwaysHidden") per uniqueIdentifier.
    /// The source of truth on restore, since apps like Control Center share
    /// one bundle ID across many items.
    var itemSectionMap: [String: String]?

    /// Per-section order of uniqueIdentifiers at save time.
    var itemOrder: [String: [String]]?

    /// Nil in older profiles.
    var newItemsPlacement: MenuBarItemManager.NewItemsPlacement?

    /// Encoded KeyCombination per uniqueIdentifier, as in the menuBarItemHotkeys default. Nil in older profiles.
    var itemHotkeys: [String: Data]?

    /// Nil in older profiles: no groups, and folders left as they are.
    var itemGroups: MenuBarItemGroupSet?
    var folders: GroupFolderState?
}

// MARK: - ProfileContent

/// Groups all settings data for a profile, used to reduce init parameter count.
nonisolated struct ProfileContent {
    var generalSettings: GeneralSettingsSnapshot
    var advancedSettings: AdvancedSettingsSnapshot
    /// Whether the file this content came from stores the Always Hidden switch. A capture always does; content from an older file does not.
    var storesAlwaysHiddenSection = true
    var hotkeys: [String: Data]
    /// The shortcut actions that existed at save, so apply leaves newer ones alone. Nil in older profiles.
    var hotkeyActions: [String]?
    var displayConfigurations: [String: DisplayThawBarConfiguration]
    var globalDisplayConfiguration: DisplayThawBarConfiguration = Defaults.DefaultValue.globalDisplayConfiguration
    var confirmSpacingRelaunch: Bool = Defaults.DefaultValue.confirmSpacingRelaunch
    var unconfirmedSpacingProfileScope: SpacingProfileSaveScope = Defaults.DefaultValue.unconfirmedSpacingProfileScope
    /// Nil in older profiles, which leave the current mode alone when applied.
    var spacingApplyMode: SpacingApplyMode?
    var appearanceConfiguration: MenuBarAppearanceConfigurationV2
    var menuBarLayout: MenuBarLayoutSnapshot
    var automation: ProfileAutomation?
}

// MARK: - Profile

/// A complete settings profile that can be saved to and restored from disk.
nonisolated struct Profile: Codable, Identifiable {
    let id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var generalSettings: GeneralSettingsSnapshot
    var advancedSettings: AdvancedSettingsSnapshot
    var hotkeys: [String: Data]
    var hotkeyActions: [String]?
    var displayConfigurations: [String: DisplayThawBarConfiguration]
    var globalDisplayConfiguration: DisplayThawBarConfiguration = Defaults.DefaultValue.globalDisplayConfiguration
    var confirmSpacingRelaunch: Bool = Defaults.DefaultValue.confirmSpacingRelaunch
    var unconfirmedSpacingProfileScope: SpacingProfileSaveScope = Defaults.DefaultValue.unconfirmedSpacingProfileScope
    /// Nil in older profiles, which leave the current mode alone when applied.
    var spacingApplyMode: SpacingApplyMode?
    var appearanceConfiguration: MenuBarAppearanceConfigurationV2
    var menuBarLayout: MenuBarLayoutSnapshot
    var automation: ProfileAutomation?
    /// Whether the saved file stores the Always Hidden switch; older ones read it as off. Encoded, so a rewrite such as a rename keeps the fact.
    var storesAlwaysHiddenSection = true

    /// Returns lightweight metadata for this profile.
    var metadata: ProfileMetadata {
        ProfileMetadata(
            id: id,
            name: name,
            createdAt: createdAt,
            modifiedAt: modifiedAt
        )
    }

    /// Returns the settings content of this profile.
    var content: ProfileContent {
        ProfileContent(
            generalSettings: generalSettings,
            advancedSettings: advancedSettings,
            storesAlwaysHiddenSection: storesAlwaysHiddenSection,
            hotkeys: hotkeys,
            hotkeyActions: hotkeyActions,
            displayConfigurations: displayConfigurations,
            globalDisplayConfiguration: globalDisplayConfiguration,
            confirmSpacingRelaunch: confirmSpacingRelaunch,
            unconfirmedSpacingProfileScope: unconfirmedSpacingProfileScope,
            spacingApplyMode: spacingApplyMode,
            appearanceConfiguration: appearanceConfiguration,
            menuBarLayout: menuBarLayout,
            automation: automation
        )
    }

    // MARK: - Forward-Compatible Decoding

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case createdAt
        case modifiedAt
        case generalSettings
        case advancedSettings
        case storesAlwaysHiddenSection
        case hotkeys
        case hotkeyActions
        case displayConfigurations
        case globalDisplayConfiguration
        case confirmSpacingRelaunch
        case unconfirmedSpacingProfileScope
        case spacingApplyMode
        case appearanceConfiguration
        case menuBarLayout
        case automation
    }

    init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        content: ProfileContent
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.generalSettings = content.generalSettings
        self.advancedSettings = content.advancedSettings
        self.storesAlwaysHiddenSection = content.storesAlwaysHiddenSection
        self.hotkeys = content.hotkeys
        self.hotkeyActions = content.hotkeyActions
        self.displayConfigurations = content.displayConfigurations
        self.globalDisplayConfiguration = content.globalDisplayConfiguration
        self.confirmSpacingRelaunch = content.confirmSpacingRelaunch
        self.unconfirmedSpacingProfileScope = content.unconfirmedSpacingProfileScope
        self.spacingApplyMode = content.spacingApplyMode
        self.appearanceConfiguration = content.appearanceConfiguration
        self.menuBarLayout = content.menuBarLayout
        self.automation = content.automation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? String(localized: "Untitled")
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        modifiedAt = try container.decodeIfPresent(Date.self, forKey: .modifiedAt) ?? Date()

        generalSettings = try container.decodeIfPresent(
            GeneralSettingsSnapshot.self,
            forKey: .generalSettings
        ) ?? .defaults

        advancedSettings = try container.decodeIfPresent(
            AdvancedSettingsSnapshot.self,
            forKey: .advancedSettings
        ) ?? .defaults
        storesAlwaysHiddenSection = try Self.readsStoredAlwaysHiddenSwitch(from: container)

        hotkeys = try container.decodeIfPresent([String: Data].self, forKey: .hotkeys) ?? [:]
        hotkeyActions = try container.decodeIfPresent([String].self, forKey: .hotkeyActions)

        displayConfigurations = try container.decodeIfPresent(
            [String: DisplayThawBarConfiguration].self,
            forKey: .displayConfigurations
        ) ?? Defaults.DefaultValue.displayThawBarConfigurations

        globalDisplayConfiguration = try container.decodeIfPresent(
            DisplayThawBarConfiguration.self,
            forKey: .globalDisplayConfiguration
        ) ?? Defaults.DefaultValue.globalDisplayConfiguration

        confirmSpacingRelaunch = try container.decodeIfPresent(Bool.self, forKey: .confirmSpacingRelaunch) ?? Defaults.DefaultValue.confirmSpacingRelaunch

        unconfirmedSpacingProfileScope = try container.decodeIfPresent(
            SpacingProfileSaveScope.self,
            forKey: .unconfirmedSpacingProfileScope
        ) ?? Defaults.DefaultValue.unconfirmedSpacingProfileScope

        spacingApplyMode = try container.decodeIfPresent(SpacingApplyMode.self, forKey: .spacingApplyMode)

        appearanceConfiguration = try container.decodeIfPresent(
            MenuBarAppearanceConfigurationV2.self,
            forKey: .appearanceConfiguration
        ) ?? Defaults.DefaultValue.menuBarAppearanceConfigurationV2

        menuBarLayout = try container.decodeIfPresent(
            MenuBarLayoutSnapshot.self,
            forKey: .menuBarLayout
        ) ?? MenuBarLayoutSnapshot(
            savedSectionOrder: [:],
            pinnedHiddenBundleIDs: [],
            pinnedAlwaysHiddenBundleIDs: [],
            customNames: [:]
        )

        automation = try container.decodeIfPresent(ProfileAutomation.self, forKey: .automation)
    }
}

// MARK: - Default-backed decoding

nonisolated extension KeyedDecodingContainer {
    /// Decodes a value when the key is present and falls back to default
    /// when it is absent, which is how every profile snapshot field tolerates
    /// profiles written before the field existed.
    func decode<T: Decodable>(_ key: Key, default defaultValue: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? defaultValue
    }
}
