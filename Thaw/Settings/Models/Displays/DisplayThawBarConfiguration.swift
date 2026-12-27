//
//  DisplayThawBarConfiguration.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Per-display configuration for the Thaw Bar.
nonisolated struct DisplayThawBarConfiguration: Codable, Equatable {
    /// Whether the Thaw Bar is enabled on this display.
    private(set) var useThawBar: Bool

    /// The location where the Thaw Bar appears on this display.
    private(set) var thawBarLocation: ThawBarLocation

    /// Whether to always show hidden menu bar items on this display.
    ///
    /// This setting is only applicable when useThawBar is false.
    private(set) var alwaysShowHiddenItems: Bool

    /// The layout mode for the Thaw Bar on this display.
    private(set) var thawBarLayout: ThawBarLayout

    /// The maximum number of items per row when the Thaw Bar is in grid layout.
    ///
    /// Valid range is 2 through 10.
    private(set) var gridColumns: Int

    /// The menu bar item spacing offset to apply when this display is the
    /// active menu bar display. Range is -16 to +16. The OS reads
    /// NSStatusItemSpacing as a single system-wide value, so this is the
    /// value that gets written + relaunched whenever this display becomes
    /// (or remains) the active menu bar display.
    private(set) var itemSpacingOffset: Double

    /// How large the Thaw Bar draws items on this display; 1 is the menu bar's
    /// size. See ThawBarItemSize for the range.
    private(set) var thawBarItemScale: Double

    /// The gap between items in the Thaw Bar on this display, in points before
    /// the item size scales it. Unlike itemSpacingOffset it leaves the menu bar
    /// alone. See ThawBarItemSize.itemSpacingRange.
    private(set) var thawBarItemSpacing = ThawBarItemSize.defaultItemSpacing

    /// Whether the Thaw Bar trims the empty space at the sides of each item's
    /// picture on this display, so every gap is thawBarItemSpacing. When off, a
    /// picture keeps the space macOS and its app leave around the item.
    private(set) var thawBarTrimsItemMargins = false

    /// Whether the Thaw Bar shows each item's name under it on this display.
    private(set) var thawBarShowsItemNames = false

    /// Whether only Always Hidden opens in the Thaw Bar on this display, as in
    /// Thaw 2: reaching it inline would also open Hidden. Ignored while useThawBar is on.
    var useThawBarForAlwaysHidden = false

    /// Default configuration (disabled, dynamic location, horizontal layout).
    static let defaultConfiguration = DisplayThawBarConfiguration(
        useThawBar: false,
        thawBarLocation: .dynamic,
        alwaysShowHiddenItems: false,
        thawBarLayout: .horizontal,
        gridColumns: 4,
        itemSpacingOffset: 0,
        thawBarItemScale: ThawBarItemSize.defaultScale,
        thawBarItemSpacing: ThawBarItemSize.defaultItemSpacing,
        thawBarTrimsItemMargins: false,
        thawBarShowsItemNames: false,
        useThawBarForAlwaysHidden: false
    )

    func withUseThawBar(_ value: Bool) -> DisplayThawBarConfiguration {
        with { $0.useThawBar = value }
    }

    func withThawBarLocation(_ value: ThawBarLocation) -> DisplayThawBarConfiguration {
        with { $0.thawBarLocation = value }
    }

    func withAlwaysShowHiddenItems(_ value: Bool) -> DisplayThawBarConfiguration {
        with { $0.alwaysShowHiddenItems = value }
    }

    func withThawBarLayout(_ value: ThawBarLayout) -> DisplayThawBarConfiguration {
        with { $0.thawBarLayout = value }
    }

    /// Values are clamped to ThawBarArrangement.gridColumnRange, 2 through 10.
    func withGridColumns(_ value: Int) -> DisplayThawBarConfiguration {
        with { $0.gridColumns = ThawBarArrangement.clampedGridColumns(value) }
    }

    /// Values are clamped to the range -16 through 16.
    func withItemSpacingOffset(_ value: Double) -> DisplayThawBarConfiguration {
        with { $0.itemSpacingOffset = Swift.max(-16, Swift.min(value, 16)) }
    }

    /// Values are clamped to ThawBarItemSize.scaleRange.
    func withThawBarItemScale(_ value: Double) -> DisplayThawBarConfiguration {
        with { $0.thawBarItemScale = ThawBarItemSize.clampedScale(value) }
    }

    /// Values are clamped to ThawBarItemSize.itemSpacingRange, in whole points.
    func withThawBarItemSpacing(_ value: Double) -> DisplayThawBarConfiguration {
        with { $0.thawBarItemSpacing = ThawBarItemSize.clampedItemSpacing(value) }
    }

    func withThawBarTrimsItemMargins(_ value: Bool) -> DisplayThawBarConfiguration {
        with { $0.thawBarTrimsItemMargins = value }
    }

    func withThawBarShowsItemNames(_ value: Bool) -> DisplayThawBarConfiguration {
        with { $0.thawBarShowsItemNames = value }
    }

    func withUseThawBarForAlwaysHidden(_ value: Bool) -> DisplayThawBarConfiguration {
        with { $0.useThawBarForAlwaysHidden = value }
    }

    /// A copy with one change applied, so a new field never has to be threaded through every builder.
    private func with(_ change: (inout DisplayThawBarConfiguration) -> Void) -> DisplayThawBarConfiguration {
        var copy = self
        change(&copy)
        return copy
    }

    /// Builds per-display configurations for all connected screens.
    @MainActor
    static func buildConfigurations(
        onlyOnNotched: Bool,
        location: ThawBarLocation
    ) -> [String: DisplayThawBarConfiguration] {
        var configs = [String: DisplayThawBarConfiguration]()
        for screen in NSScreen.managedScreens {
            guard let uuid = Bridging.getDisplayUUIDString(for: screen.displayID) else {
                continue
            }
            let enabled = onlyOnNotched ? screen.hasNotch : true
            configs[uuid] = defaultConfiguration.withUseThawBar(enabled).withThawBarLocation(location)
        }
        return configs
    }
}

// MARK: - Backward-compatible decoding

nonisolated extension DisplayThawBarConfiguration {
    enum CodingKeys: String, CodingKey {
        // The Ice-era key strings are pinned: configurations already written
        // to disk use them, and changing them would silently drop settings.
        case useThawBar = "useIceBar"
        case thawBarLocation = "iceBarLocation"
        /// Written only for the menu bar location. iceBarLocation then says left edge, since a version without
        /// the menu bar location can't read its number and would drop every display's settings.
        case thawBarIsInMenuBar
        case alwaysShowHiddenItems
        case thawBarLayout = "iceBarLayout"
        /// Written only for split and list, which a version without them can't read either. iceBarLayout then has the
        /// closest one it knows.
        case thawBarArrangement
        case gridColumns
        case itemSpacingOffset
        case thawBarItemScale
        case thawBarItemSpacing
        case thawBarTrimsItemMargins
        case thawBarShowsItemNames
        case useThawBarForAlwaysHidden
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.useThawBar = try container.decode(Bool.self, forKey: .useThawBar)
        let isInMenuBar = try container.decodeIfPresent(Bool.self, forKey: .thawBarIsInMenuBar) ?? false
        self.thawBarLocation = try isInMenuBar ? .menuBar : container.decode(ThawBarLocation.self, forKey: .thawBarLocation)
        self.alwaysShowHiddenItems = try container.decode(Bool.self, forKey: .alwaysShowHiddenItems)
        let arrangement = try container.decodeIfPresent(Int.self, forKey: .thawBarArrangement).flatMap(ThawBarLayout.init(rawValue:))
        self.thawBarLayout = try arrangement ?? container.decodeIfPresent(ThawBarLayout.self, forKey: .thawBarLayout) ?? .horizontal
        let decodedGridColumns = try container.decodeIfPresent(Int.self, forKey: .gridColumns) ?? 4
        self.gridColumns = ThawBarArrangement.clampedGridColumns(decodedGridColumns)
        let decodedSpacing = try container.decodeIfPresent(Double.self, forKey: .itemSpacingOffset) ?? 0
        self.itemSpacingOffset = Swift.max(-16, Swift.min(decodedSpacing, 16))
        let decodedItemScale = try container.decodeIfPresent(Double.self, forKey: .thawBarItemScale) ?? ThawBarItemSize.defaultScale
        self.thawBarItemScale = ThawBarItemSize.clampedScale(decodedItemScale)
        // A bar saved before the setting starts with no added gap, so it looks like the menu bar.
        self.thawBarItemSpacing = try container.decodeIfPresent(Double.self, forKey: .thawBarItemSpacing)
            .map(ThawBarItemSize.clampedItemSpacing) ?? ThawBarItemSize.defaultItemSpacing
        self.thawBarTrimsItemMargins = try container.decodeIfPresent(Bool.self, forKey: .thawBarTrimsItemMargins) ?? false
        self.thawBarShowsItemNames = try container.decodeIfPresent(Bool.self, forKey: .thawBarShowsItemNames) ?? false
        // Thaw 2 wrote this key; reading it again restores the choice for configurations Thaw 3 hasn't rewritten.
        self.useThawBarForAlwaysHidden = try container.decodeIfPresent(Bool.self, forKey: .useThawBarForAlwaysHidden) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(useThawBar, forKey: .useThawBar)
        try container.encode(thawBarLocation == .menuBar ? .leftAligned : thawBarLocation, forKey: .thawBarLocation)
        if thawBarLocation == .menuBar {
            try container.encode(true, forKey: .thawBarIsInMenuBar)
        }
        try container.encode(alwaysShowHiddenItems, forKey: .alwaysShowHiddenItems)
        switch thawBarLayout {
        case .horizontal, .vertical, .grid:
            try container.encode(thawBarLayout, forKey: .thawBarLayout)
        case .split, .list:
            try container.encode(thawBarLayout == .split ? ThawBarLayout.horizontal : .vertical, forKey: .thawBarLayout)
            try container.encode(thawBarLayout.rawValue, forKey: .thawBarArrangement)
        }
        try container.encode(gridColumns, forKey: .gridColumns)
        try container.encode(itemSpacingOffset, forKey: .itemSpacingOffset)
        try container.encode(thawBarItemScale, forKey: .thawBarItemScale)
        try container.encode(thawBarItemSpacing, forKey: .thawBarItemSpacing)
        try container.encode(thawBarTrimsItemMargins, forKey: .thawBarTrimsItemMargins)
        try container.encode(thawBarShowsItemNames, forKey: .thawBarShowsItemNames)
        try container.encode(useThawBarForAlwaysHidden, forKey: .useThawBarForAlwaysHidden)
    }
}
