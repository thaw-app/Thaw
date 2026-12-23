//
//  DisplaySettingComparison.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// A setting each display keeps, in the order Compare lists them.
nonisolated enum DisplaySetting: CaseIterable, Hashable {
    case spacing
    case hiddenItems
    case alwaysShowHiddenItems
    case alwaysHiddenInThawBar
    case thawBar(DisplayThawBarLook)
    case profile

    static var allCases: [DisplaySetting] {
        [.spacing, .hiddenItems, .alwaysShowHiddenItems, .alwaysHiddenInThawBar]
            + DisplayThawBarLook.allCases.map(thawBar)
            + [.profile]
    }

    /// The settings worth comparing. The Always Hidden switch only shows while that section is on.
    static func compared(alwaysHiddenSectionIsOn: Bool) -> [DisplaySetting] {
        alwaysHiddenSectionIsOn ? allCases : allCases.filter { $0 != .alwaysHiddenInThawBar }
    }

    var title: LocalizedStringResource {
        switch self {
        case .spacing: "Menu bar item spacing"
        case .hiddenItems: "Where hidden items appear"
        case .alwaysShowHiddenItems: "Always show hidden items"
        case .alwaysHiddenInThawBar: "Open Always Hidden in the \(Constants.displayName) Bar"
        case let .thawBar(look): look.title
        case .profile: "Switches to profile"
        }
    }

    /// The setting's saved value on a display, with the profile that display switches to.
    func value(in configuration: DisplayThawBarConfiguration, profile: String?) -> DisplaySettingValue {
        switch self {
        case .spacing: .spacing(configuration.itemSpacingOffset)
        case .hiddenItems: .hiddenItems(configuration.useThawBar ? .thawBar : .menuBar)
        case .alwaysShowHiddenItems: .onOff(configuration.alwaysShowHiddenItems)
        case .alwaysHiddenInThawBar: .onOff(configuration.useThawBarForAlwaysHidden)
        case let .thawBar(look): look.value(in: configuration)
        case .profile: .profile(profile)
        }
    }
}

/// A display's settings for how its Thaw Bar looks.
nonisolated enum DisplayThawBarLook: CaseIterable, Hashable {
    case location
    case layout
    case gridColumns
    case itemSize
    case itemSpacing
    case trimsItemMargins
    case showsItemNames

    var title: LocalizedStringResource {
        switch self {
        case .location: "\(Constants.displayName) Bar location"
        case .layout: "\(Constants.displayName) Bar arrangement"
        case .gridColumns: "\(Constants.displayName) Bar grid columns"
        case .itemSize: "\(Constants.displayName) Bar item size"
        case .itemSpacing: "\(Constants.displayName) Bar item spacing"
        case .trimsItemMargins: "Trim space around items"
        case .showsItemNames: "Show names below icons"
        }
    }

    func value(in configuration: DisplayThawBarConfiguration) -> DisplaySettingValue {
        switch self {
        case .location: .location(configuration.thawBarLocation)
        case .layout: .layout(configuration.thawBarLayout)
        case .gridColumns: .count(configuration.gridColumns)
        case .itemSize: .percent(configuration.thawBarItemScale)
        case .itemSpacing: .points(configuration.thawBarItemSpacing)
        case .trimsItemMargins: .onOff(configuration.thawBarTrimsItemMargins)
        case .showsItemNames: .onOff(configuration.thawBarShowsItemNames)
        }
    }
}

/// Where a display's hidden items appear.
nonisolated enum DisplayHiddenItems: Hashable {
    case menuBar
    /// Shown all the time, by the display's own switch or the wide display rule.
    case alwaysInMenuBar
    case thawBar
}

/// A display setting's value, as the overview and Compare show it.
nonisolated enum DisplaySettingValue: Hashable {
    case spacing(Double)
    case hiddenItems(DisplayHiddenItems)
    case onOff(Bool)
    case location(ThawBarLocation)
    case layout(ThawBarLayout)
    case count(Int)
    case percent(Double)
    case points(Double)
    /// The profile a display switches to; nil for none.
    case profile(String?)
    /// Whether the look from Appearance is drawn on the display.
    case look(isShown: Bool)

    /// Main actor because the names of the Thaw Bar's choices are.
    @MainActor var text: String {
        switch self {
        case let .spacing(offset): DisplaySpacingTitle.text(for: offset)
        case let .hiddenItems(place): Self.text(for: place)
        case let .onOff(isOn): Self.onOffText(isOn)
        case let .location(location): String(localized: location.localized)
        case let .layout(layout): String(localized: layout.localized)
        case let .count(count): count.formatted()
        case let .percent(scale): scale.formatted(.percent.precision(.fractionLength(0)))
        case let .points(points): "\(Int(points)) pt"
        case let .profile(name): name ?? String(localized: "None")
        case let .look(isShown): Self.lookText(isShown)
        }
    }

    private static func onOffText(_ isOn: Bool) -> String {
        if isOn {
            return String(localized: "On")
        }
        return String(localized: "Off")
    }

    private static func lookText(_ isShown: Bool) -> String {
        if isShown {
            return String(localized: "From Appearance")
        }
        return String(localized: "Standard menu bar")
    }

    @MainActor private static func text(for place: DisplayHiddenItems) -> String {
        switch place {
        case .menuBar: String(localized: ThawBarPlacementPicker.cardTitle(usesThawBar: false))
        case .alwaysInMenuBar: String(localized: "Always in the menu bar")
        case .thawBar: String(localized: ThawBarPlacementPicker.cardTitle(usesThawBar: true))
        }
    }
}

/// The spacing slider's words for its ends and its middle, shared by every place that shows a spacing.
nonisolated enum DisplaySpacingTitle {
    static func text(for offset: Double) -> String {
        switch offset {
        case -16: String(localized: "None")
        case 0: String(localized: "Default")
        case 16: String(localized: "Max")
        default: offset.formatted()
        }
    }
}

/// One setting two displays have set differently.
nonisolated struct DisplaySettingDifference: Hashable {
    let setting: DisplaySetting
    let first: DisplaySettingValue
    let second: DisplaySettingValue
}

nonisolated enum DisplayComparison {
    /// The settings that differ between two displays, in settings order. Empty when they match.
    static func differences(
        _ first: DisplayThawBarConfiguration,
        profile firstProfile: String?,
        _ second: DisplayThawBarConfiguration,
        profile secondProfile: String?,
        settings: [DisplaySetting] = DisplaySetting.allCases
    ) -> [DisplaySettingDifference] {
        settings.compactMap { setting in
            let firstValue = setting.value(in: first, profile: firstProfile)
            let secondValue = setting.value(in: second, profile: secondProfile)
            return firstValue == secondValue ? nil : DisplaySettingDifference(setting: setting, first: firstValue, second: secondValue)
        }
    }
}
