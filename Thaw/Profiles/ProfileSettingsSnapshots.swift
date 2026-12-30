//
//  ProfileSettingsSnapshots.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

// MARK: - GeneralSettingsSnapshot

/// A codable snapshot of all General settings properties.
nonisolated struct GeneralSettingsSnapshot: Codable {
    var showThawIcon: Bool
    var thawIcon: ControlItemImageSet
    var lastCustomThawIcon: ControlItemImageSet?
    var customThawIconIsTemplate: Bool
    var useThawBar: Bool
    var useThawBarOnlyOnNotchedDisplay: Bool
    var thawBarLocation: ThawBarLocation
    var thawBarLocationOnHotkey: Bool
    var showOnClick: Bool
    var showOnHover: Bool
    var showOnScroll: Bool
    var autoRehide: Bool
    var rehideStrategyRawValue: Int
    var rehideInterval: TimeInterval
    var tempShowInterval: TimeInterval

    /// The value every field takes when a profile predates it.
    static let defaults = GeneralSettingsSnapshot(
        showThawIcon: Defaults.DefaultValue.showThawIcon,
        thawIcon: Defaults.DefaultValue.thawIcon,
        lastCustomThawIcon: nil,
        customThawIconIsTemplate: Defaults.DefaultValue.customThawIconIsTemplate,
        useThawBar: Defaults.DefaultValue.useThawBar,
        useThawBarOnlyOnNotchedDisplay: Defaults.DefaultValue.useThawBarOnlyOnNotchedDisplay,
        thawBarLocation: Defaults.DefaultValue.thawBarLocation,
        thawBarLocationOnHotkey: Defaults.DefaultValue.thawBarLocationOnHotkey,
        showOnClick: Defaults.DefaultValue.showOnClick,
        showOnHover: Defaults.DefaultValue.showOnHover,
        showOnScroll: Defaults.DefaultValue.showOnScroll,
        autoRehide: Defaults.DefaultValue.autoRehide,
        rehideStrategyRawValue: Defaults.DefaultValue.rehideStrategy.rawValue,
        rehideInterval: Defaults.DefaultValue.rehideInterval,
        tempShowInterval: Defaults.DefaultValue.tempShowInterval
    )

    @MainActor
    static func capture(from settings: AppSettings) -> GeneralSettingsSnapshot {
        GeneralSettingsSnapshot(
            showThawIcon: settings.general.showThawIcon,
            thawIcon: settings.general.thawIcon,
            lastCustomThawIcon: settings.general.lastCustomThawIcon,
            customThawIconIsTemplate: settings.general.customThawIconIsTemplate,
            useThawBar: settings.thawBar.useThawBar,
            useThawBarOnlyOnNotchedDisplay: settings.thawBar.useThawBarOnlyOnNotchedDisplay,
            thawBarLocation: settings.thawBar.thawBarLocation,
            thawBarLocationOnHotkey: settings.thawBar.thawBarLocationOnHotkey,
            showOnClick: settings.visibility.showOnClick,
            showOnHover: settings.visibility.showOnHover,
            showOnScroll: settings.visibility.showOnScroll,
            autoRehide: settings.visibility.autoRehide,
            rehideStrategyRawValue: settings.visibility.rehideStrategy.rawValue,
            rehideInterval: settings.visibility.rehideInterval,
            tempShowInterval: settings.visibility.tempShowInterval
        )
    }

    @MainActor
    func apply(to settings: AppSettings) {
        settings.general.showThawIcon = showThawIcon
        settings.general.lastCustomThawIcon = lastCustomThawIcon
        settings.general.customThawIconIsTemplate = customThawIconIsTemplate
        settings.general.thawIcon = thawIcon
        settings.thawBar.useThawBar = useThawBar
        settings.thawBar.useThawBarOnlyOnNotchedDisplay = useThawBarOnlyOnNotchedDisplay
        settings.thawBar.thawBarLocation = thawBarLocation
        settings.thawBar.thawBarLocationOnHotkey = thawBarLocationOnHotkey
        settings.visibility.showOnClick = showOnClick
        settings.visibility.showOnHover = showOnHover
        settings.visibility.showOnScroll = showOnScroll
        settings.visibility.autoRehide = autoRehide
        if let strategy = RehideStrategy(rawValue: rehideStrategyRawValue) {
            settings.visibility.rehideStrategy = strategy
        }
        settings.visibility.rehideInterval = rehideInterval
        settings.visibility.tempShowInterval = tempShowInterval
    }

    enum CodingKeys: String, CodingKey {
        // The Ice-era key strings are pinned: profiles already written to
        // disk use them, and changing them would silently drop settings.
        case showThawIcon = "showIceIcon"
        case thawIcon = "iceIcon"
        case lastCustomThawIcon = "lastCustomIceIcon"
        case customThawIconIsTemplate = "customIceIconIsTemplate"
        case useThawBar = "useIceBar"
        case useThawBarOnlyOnNotchedDisplay = "useIceBarOnlyOnNotchedDisplay"
        case thawBarLocation = "iceBarLocation"
        case thawBarLocationOnHotkey = "iceBarLocationOnHotkey"
        case showOnClick
        case showOnHover
        case showOnScroll
        case autoRehide
        case rehideStrategyRawValue
        case rehideInterval
        case tempShowInterval
    }
}

nonisolated extension GeneralSettingsSnapshot {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        showThawIcon = try container.decode(.showThawIcon, default: Self.defaults.showThawIcon)
        thawIcon = try container.decode(.thawIcon, default: Self.defaults.thawIcon)
        lastCustomThawIcon = try container.decodeIfPresent(
            ControlItemImageSet.self, forKey: .lastCustomThawIcon
        )
        customThawIconIsTemplate = try container.decode(
            .customThawIconIsTemplate, default: Self.defaults.customThawIconIsTemplate
        )
        useThawBar = try container.decode(.useThawBar, default: Self.defaults.useThawBar)
        useThawBarOnlyOnNotchedDisplay = try container.decode(
            .useThawBarOnlyOnNotchedDisplay, default: Self.defaults.useThawBarOnlyOnNotchedDisplay
        )
        thawBarLocation = try container.decode(
            .thawBarLocation, default: Self.defaults.thawBarLocation
        )
        thawBarLocationOnHotkey = try container.decode(
            .thawBarLocationOnHotkey, default: Self.defaults.thawBarLocationOnHotkey
        )
        showOnClick = try container.decode(.showOnClick, default: Self.defaults.showOnClick)
        showOnHover = try container.decode(.showOnHover, default: Self.defaults.showOnHover)
        showOnScroll = try container.decode(.showOnScroll, default: Self.defaults.showOnScroll)
        autoRehide = try container.decode(.autoRehide, default: Self.defaults.autoRehide)
        rehideStrategyRawValue = try container.decode(
            .rehideStrategyRawValue, default: Self.defaults.rehideStrategyRawValue
        )
        rehideInterval = try container.decode(.rehideInterval, default: Self.defaults.rehideInterval)
        tempShowInterval = try container.decode(
            .tempShowInterval, default: Self.defaults.tempShowInterval
        )
    }
}

// MARK: - AdvancedSettingsSnapshot

/// A codable snapshot of all Advanced settings properties.
nonisolated struct AdvancedSettingsSnapshot: Codable {
    var enableAlwaysHiddenSection: Bool
    var showAllSectionsOnUserDrag: Bool
    var sectionDividerStyle: Int
    var hideApplicationMenus: Bool
    var enableSecondaryContextMenu: Bool
    var showOnHoverDelay: TimeInterval
    var tooltipDelay: TimeInterval
    var showMenuBarTooltips: Bool
    var iconRefreshInterval: TimeInterval
    var autoZenWhileSharingScreen: Bool
    var enableDiagnosticLogging: Bool
    var enableMenuBarItemOverflow: Bool
    // Apple-item hiding follows the hiding method, which profiles do not switch, so older profiles' value is ignored.

    /// The value every field takes when a profile predates it.
    static let defaults = AdvancedSettingsSnapshot(
        enableAlwaysHiddenSection: Defaults.DefaultValue.enableAlwaysHiddenSection,
        showAllSectionsOnUserDrag: Defaults.DefaultValue.showAllSectionsOnUserDrag,
        sectionDividerStyle: Defaults.DefaultValue.sectionDividerStyle.rawValue,
        hideApplicationMenus: Defaults.DefaultValue.hideApplicationMenus,
        enableSecondaryContextMenu: Defaults.DefaultValue.enableSecondaryContextMenu,
        showOnHoverDelay: Defaults.DefaultValue.showOnHoverDelay,
        tooltipDelay: Defaults.DefaultValue.tooltipDelay,
        showMenuBarTooltips: Defaults.DefaultValue.showMenuBarTooltips,
        iconRefreshInterval: Defaults.DefaultValue.iconRefreshInterval,
        autoZenWhileSharingScreen: Defaults.DefaultValue.autoZenWhileSharingScreen,
        enableDiagnosticLogging: Defaults.DefaultValue.enableDiagnosticLogging,
        enableMenuBarItemOverflow: Defaults.DefaultValue.enableMenuBarItemOverflow
    )

    @MainActor
    static func capture(from settings: AppSettings) -> AdvancedSettingsSnapshot {
        AdvancedSettingsSnapshot(
            enableAlwaysHiddenSection: settings.layout.enableAlwaysHiddenSection,
            showAllSectionsOnUserDrag: settings.layout.showAllSectionsOnUserDrag,
            sectionDividerStyle: settings.layout.sectionDividerStyle.rawValue,
            hideApplicationMenus: settings.general.hideApplicationMenus,
            enableSecondaryContextMenu: settings.general.enableSecondaryContextMenu,
            showOnHoverDelay: settings.visibility.showOnHoverDelay,
            tooltipDelay: settings.visibility.tooltipDelay,
            showMenuBarTooltips: settings.visibility.showMenuBarTooltips,
            iconRefreshInterval: settings.layout.iconRefreshInterval,
            autoZenWhileSharingScreen: settings.visibility.autoZenWhileSharingScreen,
            enableDiagnosticLogging: settings.tools.enableDiagnosticLogging,
            enableMenuBarItemOverflow: settings.layout.enableMenuBarItemOverflow
        )
    }

    @MainActor
    func apply(to settings: AppSettings) {
        settings.layout.enableAlwaysHiddenSection = enableAlwaysHiddenSection
        settings.layout.showAllSectionsOnUserDrag = showAllSectionsOnUserDrag
        if let style = SectionDividerStyle(rawValue: sectionDividerStyle) {
            settings.layout.sectionDividerStyle = style
        }
        settings.general.hideApplicationMenus = hideApplicationMenus
        settings.general.enableSecondaryContextMenu = enableSecondaryContextMenu
        settings.visibility.showOnHoverDelay = showOnHoverDelay
        settings.visibility.tooltipDelay = tooltipDelay
        settings.visibility.showMenuBarTooltips = showMenuBarTooltips
        settings.layout.iconRefreshInterval = iconRefreshInterval
        settings.visibility.autoZenWhileSharingScreen = autoZenWhileSharingScreen
        settings.tools.enableDiagnosticLogging = enableDiagnosticLogging
        settings.layout.enableMenuBarItemOverflow = enableMenuBarItemOverflow
    }
}

nonisolated extension AdvancedSettingsSnapshot {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enableAlwaysHiddenSection = try container.decode(
            .enableAlwaysHiddenSection, default: Self.defaults.enableAlwaysHiddenSection
        )
        showAllSectionsOnUserDrag = try container.decode(
            .showAllSectionsOnUserDrag, default: Self.defaults.showAllSectionsOnUserDrag
        )
        sectionDividerStyle = try container.decode(
            .sectionDividerStyle, default: Self.defaults.sectionDividerStyle
        )
        hideApplicationMenus = try container.decode(
            .hideApplicationMenus, default: Self.defaults.hideApplicationMenus
        )
        enableSecondaryContextMenu = try container.decode(
            .enableSecondaryContextMenu, default: Self.defaults.enableSecondaryContextMenu
        )
        showOnHoverDelay = try container.decode(
            .showOnHoverDelay, default: Self.defaults.showOnHoverDelay
        )
        tooltipDelay = try container.decode(.tooltipDelay, default: Self.defaults.tooltipDelay)
        showMenuBarTooltips = try container.decode(
            .showMenuBarTooltips, default: Self.defaults.showMenuBarTooltips
        )
        iconRefreshInterval = try container.decode(
            .iconRefreshInterval, default: Self.defaults.iconRefreshInterval
        )
        autoZenWhileSharingScreen = try container.decode(
            .autoZenWhileSharingScreen, default: Self.defaults.autoZenWhileSharingScreen
        )
        enableDiagnosticLogging = try container.decode(
            .enableDiagnosticLogging, default: Self.defaults.enableDiagnosticLogging
        )
        enableMenuBarItemOverflow = try container.decode(
            .enableMenuBarItemOverflow, default: Self.defaults.enableMenuBarItemOverflow
        )
    }
}
