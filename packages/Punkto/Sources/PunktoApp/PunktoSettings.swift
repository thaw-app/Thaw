//
//  PunktoSettings.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Where Punkto keeps the apps it hides, and the one-time import of Thaw's Reduced mode choice.
nonisolated enum PunktoSettings {
    /// Stored format: an array of bundle identifiers. Don't rename.
    static let hiddenKey = "HiddenBundleIDs"
    /// The key Thaw's Reduced mode saved its choice under, as Thaw wrote it.
    static let thawHiddenKey = "reducedModeHiddenBundleIDs"
    /// Seconds after showing the hidden apps before Punkto hides them again; 0 for never.
    static let rehideKey = "RehideSeconds"
    /// The choices the panel offers for rehideKey.
    static let rehideChoices = [0, 5, 10]
    static let hidingMethodKey = "HidingMethod"
    static let iconStyleKey = "IconStyle"
    /// How the panel lists the apps. One per row unless set.
    static let appListLayoutKey = "AppListLayout"
    /// Where the panel opens: under Punkto's item unless set to the sidebar.
    static let panelPlacementKey = "PanelPlacement"
    /// Whether the panel stays open through clicks elsewhere, as its pin was last left.
    static let panelPinnedKey = "PanelPinned"
    /// Whether the panel and the access guide are glass. On unless set; off, they are solid.
    static let usesGlassKey = "UsesLiquidGlass"
    /// The sidebar's folded cards, as PanelFolds writes them. None unless set.
    static let panelFoldedCardsKey = "PanelFoldedCards"
    /// Hiding the override indicator is what moved it to Hidden.
    static let movedOverrideIndicatorKey = "MovedOverrideIndicator"
    /// Set once the panel's note about what Punkto can access was opened or closed.
    static let trustNoteSeenKey = "TrustNoteSeen"
    /// A click on Punkto's item opens the Punkto Bar instead of showing the hidden apps. Off unless set.
    static let showsBarKey = "ShowsBar"
    /// Runs the order engine, with the Hidden divider it needs. Off unless set.
    static let useOrderEngineKey = "UseOrderEngine"
    /// The hidden apps left to right, which the panel keeps because macOS forgets it while they're hidden.
    static let hiddenOrderKey = "HiddenOrder"
    /// The shown apps left to right as the panel last ordered them, for the menu bar process to place.
    static let visibleOrderKey = "VisibleOrder"
    /// The rows the panel's last reorder moved, so the bar can tell them from the neighbours they passed.
    static let movedRowsKey = "MovedRows"
    /// Set by the menu bar process while its last hide didn't reach the bar, for the panel to say so.
    static let hidingFailedKey = "HidingFailed"
    /// Set once the system prompt for Accessibility has been shown. macOS shows it only once, so
    /// after that the request opens System Settings, as Thaw's does.
    static let accessibilityAskedKey = "AccessibilityAsked"
    /// Thaw and Thaw Debug, which hide items themselves.
    static let thawBundleIDs = ["com.stonerl.Thaw", "com.stonerl.Thaw.debug"]

    static func hidden(in defaults: UserDefaults) -> Set<String> {
        Set(defaults.stringArray(forKey: hiddenKey) ?? [])
    }

    /// Native unless Full was chosen. Without Full, Native is the method whatever an older version or Thaw stored.
    static func hidingMethod(in defaults: UserDefaults, fullAvailable: Bool = PunktoHidingMethod.isFullAvailable) -> PunktoHidingMethod {
        guard fullAvailable else { return .native }
        return defaults.string(forKey: hidingMethodKey).flatMap(PunktoHidingMethod.init(rawValue:)) ?? .native
    }

    /// What a launch sets up before the settings are read. The hiding method goes first: importThawChoice
    /// marks the first launch as done, and an updater is told apart from a new install by that mark.
    static func prepareLaunch(
        in defaults: UserDefaults,
        thaw: @autoclosure () -> UserDefaults?,
        fullAvailable: Bool = PunktoHidingMethod.isFullAvailable
    ) {
        storeStartingHidingMethod(in: defaults, fullAvailable: fullAvailable)
        importThawChoice(into: defaults, from: thaw())
    }

    /// Stores the method once where Full is available: Full for someone updating from a version that defaulted to it,
    /// Native for a new install, so its next launch isn't taken for an update.
    static func storeStartingHidingMethod(in defaults: UserDefaults, fullAvailable: Bool = PunktoHidingMethod.isFullAvailable) {
        guard fullAvailable, defaults.object(forKey: hidingMethodKey) == nil else { return }
        let updating = defaults.object(forKey: hiddenKey) != nil
        defaults.set((updating ? PunktoHidingMethod.full : .native).rawValue, forKey: hidingMethodKey)
    }

    static func hiddenOrder(in defaults: UserDefaults) -> [String] {
        defaults.stringArray(forKey: hiddenOrderKey) ?? []
    }

    static func visibleOrder(in defaults: UserDefaults) -> [String] {
        defaults.stringArray(forKey: visibleOrderKey) ?? []
    }

    static func movedRows(in defaults: UserDefaults) -> Set<String> {
        Set(defaults.stringArray(forKey: movedRowsKey) ?? [])
    }

    static func hidingFailed(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: hidingFailedKey)
    }

    static func showsBar(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: showsBarKey)
    }

    static func usesOrderEngine(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: useOrderEngineKey)
    }

    static func appListLayout(in defaults: UserDefaults) -> PanelAppListLayout {
        defaults.string(forKey: appListLayoutKey).flatMap(PanelAppListLayout.init(rawValue:)) ?? .list
    }

    static func panelPlacement(in defaults: UserDefaults) -> PanelPlacement {
        defaults.string(forKey: panelPlacementKey).flatMap(PanelPlacement.init(rawValue:)) ?? .underIcon
    }

    static func panelPinned(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: panelPinnedKey)
    }

    static func usesGlass(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: usesGlassKey) == nil || defaults.bool(forKey: usesGlassKey)
    }

    static func panelFolds(in defaults: UserDefaults) -> PanelFolds<PunktoPanelCard> {
        PanelFolds(stored: defaults.string(forKey: panelFoldedCardsKey))
    }

    /// The cards folded now, or none under the item, where the panel has no cards.
    static func foldedCards(in defaults: UserDefaults) -> Set<PunktoPanelCard> {
        guard panelPlacement(in: defaults) == .sidebar else { return [] }
        let folds = panelFolds(in: defaults)
        return Set(PunktoPanelCard.allCases.filter(folds.isFolded))
    }

    static func iconStyle(in defaults: UserDefaults) -> PunktoIconStyle {
        defaults.string(forKey: iconStyleKey).flatMap(PunktoIconStyle.init(rawValue:)) ?? .dot
    }

    /// A delay saved before the choices were cut to three reads as the longest one left.
    static func rehideSeconds(in defaults: UserDefaults) -> Int {
        let saved = defaults.integer(forKey: rehideKey)
        guard !rehideChoices.contains(saved) else { return saved }
        return saved > 0 ? rehideChoices.max() ?? 0 : 0
    }

    static func save(_ hidden: Set<String>, in defaults: UserDefaults) {
        defaults.set(hidden.sorted(), forKey: hiddenKey)
    }

    /// On first launch, takes the apps Thaw's Reduced mode hid. After that Punkto has its own choice,
    /// even an empty one, and never opens Thaw's settings, which would keep the parsed file in memory.
    static func importThawChoice(into defaults: UserDefaults, from thaw: @autoclosure () -> UserDefaults?) {
        guard defaults.object(forKey: hiddenKey) == nil else { return }
        let choice = thaw()?.stringArray(forKey: thawHiddenKey) ?? []
        defaults.set(Set(choice).sorted(), forKey: hiddenKey)
    }

    /// The Thaw build whose settings Punkto reads: Punkto Debug pairs with Thaw Debug.
    static func thawSuiteName(forOwnBundleID own: String?) -> String {
        own?.hasSuffix(".debug") == true ? "com.stonerl.Thaw.debug" : "com.stonerl.Thaw"
    }
}

nonisolated enum PunktoIconStyle: String, CaseIterable, Equatable {
    /// Thaw's dot: filled while apps are hidden.
    case dot
    /// Thaw's ellipsis, filled while apps are hidden.
    case ellipsis
    /// The cylinder from Punkto's app icon, solid while apps are hidden.
    case puck
    /// An eye, crossed out while apps are hidden.
    case eye
    /// Thaw's chevron: it points left while apps are hidden, right while everything is on the bar.
    case chevron
    /// A picture the user chose.
    case custom
    /// No item at all. Opening Punkto again from Finder or Spotlight brings the panel up.
    case none
}

/// How Punkto takes apps off the bar. Thaw offers the same two.
nonisolated enum PunktoHidingMethod: String, CaseIterable, Equatable {
    /// The restriction macOS applies to the whole bar. Live Activities and the camera indicator
    /// leave the bar while it hides anything.
    case full
    /// macOS's own per-app switch, the one in System Settings > Menu Bar.
    case native

    /// False from macOS 27.4, which refuses Full's restriction to apps outside Apple. Native is the only method there.
    static let isFullAvailable = !ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 27, minorVersion: 4, patchVersion: 0)
    )

    /// Whether the method can hide Apple's own items, Clock, Control Center and Siri among them.
    /// As in Thaw, they need the restriction Native doesn't hold.
    var hidesAppleItems: Bool {
        self == .full
    }
}
