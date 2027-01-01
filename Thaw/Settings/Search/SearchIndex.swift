//
//  SearchIndex.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

// MARK: - SettingsProperty

/// Links a search entry to the property it represents on a page's settings
/// model, so the drift-guard test can assert every user-facing property has
/// a matching entry.
nonisolated enum SettingsProperty: Hashable {
    case general(String)
    case layout(String)
    case visibility(String)
    case thawBar(String)
    case appearance(String)
    case spaces(String)
    case privacy(String)
    case tools(String)
}

// MARK: - SearchEntry

/// One searchable row in the settings search index.
///
/// The title and section keys reuse the panes' literals.
/// Fuzzy matching uses the localized title, and titleText as well where it differs.
///
/// Unchecked Sendable because LocalizedStringKey is not Sendable; every
/// field is an immutable let, except the flags a row is filtered by.
nonisolated struct SearchEntry: Identifiable, @unchecked Sendable {
    let id: String
    let titleKey: LocalizedStringResource
    /// The English text the title is matched by; for some rows fuller than the title the page shows.
    let titleText: String
    let descriptionText: String?
    let pane: SettingsNavigationIdentifier
    let sectionKey: LocalizedStringKey?
    let sectionText: String?
    /// Other words someone might type to find the row, translated as one list.
    let keywords: [String]
    let property: SettingsProperty?
    /// The row only exists while diagnostic logging is on, so search hides the
    /// entry with the row rather than jumping to nothing.
    var needsDiagnosticLogging = false
    /// The row only exists where Settings offers Built-in display only, so
    /// search hides the entry with the row.
    var needsBuiltInDisplayOffer = false
    /// The row only exists where macOS still allows the Full hiding method, so
    /// search hides the entry with the row.
    var needsFullHiding = false

    /// The title as the page shows it, in locale's language.
    func localizedTitle(in locale: Locale = .current) -> String {
        var title = titleKey
        title.locale = locale
        return String(localized: title)
    }

    var disclosure: AppNavigationState.SettingsDisclosure? {
        switch id {
        case "layout.spacers":
            .layoutSpacers
        // Layout's Options tab.
        case "advanced.menuBarArrangementMode", "advanced.enableAlwaysHiddenSection", "advanced.sectionDividerStyle", "layout.showAllSectionsOnUserDrag",
             "layout.captureHiddenItemsAutomatically", "advanced.enableNativeAppHiding", "advanced.hideOverrideIndicator", "advanced.enableMenuBarItemOverflow",
             "advanced.alwaysUseAppIconForMenuBarItems", "layout.resetMenuBarLayout", "layout.leadingBar":
            .layoutOptions
        case "layout.replaceControlCenterItems":
            .layoutAppleItems
        case "layout.yourItems", "layout.yourItemsPanel":
            .layoutYourItems
        case "appearance.shapeFill", "appearance.beam":
            .appearanceInsideShape
        case "appearance.background":
            .appearanceBehindShape
        default:
            nil
        }
    }
}

nonisolated extension SearchEntry {
    /// Creates an entry whose title and section double as their localization
    /// keys.
    ///
    /// Pass each as a literal so Xcode extracts it into the catalog. Use the
    /// memberwise initializer when the key and matching text differ.
    init(
        id: String,
        title: String.LocalizationValue,
        descriptionText: String?,
        pane: SettingsNavigationIdentifier,
        section: String.LocalizationValue? = nil,
        keywords: [String],
        property: SettingsProperty?,
        needsDiagnosticLogging: Bool = false,
        needsBuiltInDisplayOffer: Bool = false,
        needsFullHiding: Bool = false
    ) {
        let titleResource = LocalizedStringResource(title)
        self.init(
            id: id,
            titleKey: titleResource,
            titleText: titleResource.key,
            descriptionText: descriptionText,
            pane: pane,
            sectionKey: section.map { LocalizedStringKey(LocalizedStringResource($0).key) },
            sectionText: section.map { LocalizedStringResource($0).key },
            keywords: keywords,
            property: property,
            needsDiagnosticLogging: needsDiagnosticLogging,
            needsBuiltInDisplayOffer: needsBuiltInDisplayOffer,
            needsFullHiding: needsFullHiding
        )
    }
}

extension String {
    /// The search terms in one translated list. A translator writes as many as the language needs, with commas between them.
    nonisolated var searchTerms: [String] {
        split { ",，、،".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

// MARK: - SearchIndex

nonisolated enum SearchIndex {
    /// Entries indexed on every supported macOS release.
    private static let sharedEntries: [SearchEntry] = paneEntries + generalEntries + revealEntries + advancedEntries
        + toolsEntries + displayEntries + hotkeyEntries + layoutEntries + appearanceEntries + aboutEntries + privacyEntries

    /// macOS 27-only settings rows, appended when the sidebar search UI is available.
    private static let platformEntries: [SearchEntry] = [
        SearchEntry(
            id: "advanced.menuBarArrangementMode",
            title: "Item arrangement",
            descriptionText: String(localized: "Let \(Constants.displayName) keep items in your Layout order, or arrange them yourself by ⌘-dragging in the menu bar."),
            pane: .menuBarLayout,
            section: "Sections",
            keywords: String(
                localized: "arrangement, arrange, manual, automatic, who, order, layout",
                comment: "Words that find the Item arrangement setting in Settings search, separated by commas."
            ).searchTerms,
            property: .layout("menuBarArrangementMode")
        ),
        SearchEntry(
            id: "advanced.alwaysUseAppIconForMenuBarItems",
            title: "Use app icons instead of live previews",
            descriptionText: String(localized: "Show each item's app icon in the Thaw Bar and Layout instead of a live screenshot."),
            pane: .menuBarLayout,
            section: "Sections",
            keywords: String(
                localized: "app icon, live preview, screenshot, capture, overflow, notch, advanced layout controls",
                comment: "Words that find the Use app icons instead of live previews setting in Settings search, separated by commas."
            ).searchTerms,
            property: .layout("alwaysUseAppIconForMenuBarItems")
        ),
        SearchEntry(
            id: "layout.captureHiddenItems",
            title: "Capture hidden items",
            descriptionText: String(localized: "Takes new pictures of your Hidden and Always Hidden items, for example when they show app icons instead."),
            pane: .menuBarLayout,
            section: "Layout",
            keywords: String(
                localized: "capture, screenshot, picture, sync, images, hidden, always hidden, icons, app icon",
                comment: "Words that find the Capture hidden items setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        // Displays › Spaces rows: stored by SpaceMenuBarKeeper rather than a
        // settings property, indexed so the pane's controls are findable.
        SearchEntry(
            id: "spaces.hideInThisSpace",
            title: "Hide the menu bar",
            descriptionText: String(localized: "Hides the system menu bar while this Space is showing, or in every Space."),
            pane: .displays,
            section: "This Space",
            keywords: String(
                localized: "hide, space, menu bar, per-space, desktop, global, every space, everywhere",
                comment: "Words that find the Hide the menu bar setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "spaces.disableHoverReveal",
            title: "Disable hover reveal in this Space",
            descriptionText: String(localized: "Stops a hidden menu bar from sliding down when the pointer reaches the top edge of the screen in this Space."),
            pane: .displays,
            section: "This Space",
            keywords: String(
                localized: "hover, reveal, auto show, space, top edge",
                comment: "Words that find the Disable hover reveal in this Space setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "spaces.revealStripHeight",
            title: "Reveal strip height",
            descriptionText: String(localized: "How tall the invisible strip at the top of the screen is before a hidden menu bar reveals itself."),
            pane: .displays,
            section: "This Space",
            keywords: String(
                localized: "reveal, strip, height, edge, hidden, autohide",
                comment: "Words that find the Reveal strip height setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "spaces.showSpaceIndicator",
            title: "Show the current Space in the menu bar",
            descriptionText: String(localized: "Adds a menu bar item with the name of the Space you're in. Its menu lists the Spaces on each display."),
            pane: .displays,
            section: "Space indicator",
            keywords: String(
                localized: "space, desktop, indicator, current space, mission control, number",
                comment: "Words that find the Show the current Space in the menu bar setting in Settings search, separated by commas."
            ).searchTerms,
            property: .spaces("showSpaceIndicator")
        ),
        SearchEntry(
            id: "spaces.fullScreenAppearanceEverywhere",
            title: "Use the full-screen menu bar appearance everywhere",
            descriptionText: String(localized: "Gives ordinary desktop Spaces the menu bar appearance macOS normally reserves for full-screen apps."),
            pane: .displays,
            section: "All Spaces",
            keywords: String(
                localized: "fullscreen, appearance, everywhere, spaces",
                comment: "Words that find the Use the full-screen menu bar appearance everywhere setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
    ]

    /// All searchable settings entries, in pane order.
    ///
    /// Resolved once, since search reads it per keystroke.
    static let entries: [SearchEntry] = sharedEntries + platformEntries

    /// Rows Simple Mode hides on the pages it keeps, page by page in sidebar order: settings
    /// added since Thaw 1.0.0 that macOS 27 doesn't need, their shortcuts, and every Displays
    /// tab but spacing.
    static let fullModeOnlyIDs: Set<String> = [
        "general.showDockIconWithSettings", "general.showSettingDescriptions", "general.iconLibrary", "lab.enableDesktopMenuHiding",
        "visibility.swapOnThawIconClick", "advanced.showAlwaysHiddenOnIconDoubleClick",
        "layout.spacers", "layout.yourItems", "layout.yourItemsPanel", "layout.leadingBar", "advanced.enableMenuBarItemOverflow", "advanced.alwaysUseAppIconForMenuBarItems",
        "advanced.autoZenWhileSharingScreen", "lab.zenModeWhileRecording", "visibility.enableRecordingWatch",
        "advanced.enableSwapBar",
        "general.menuBarSearchPresentation", "general.showSearchShortcutBar", "general.rememberSearchQuery",
        "general.showMenuBarTooltips", "lab.enableMenuBarItemDescenders", "visibility.tooltipDelay",
        "visibility.changeVolumeOnSoundItem",
        "appearance.beam", "appearance.roundScreenCorners", "appearance.showLookOnBuiltInDisplayOnly",
        "displays.alwaysShowHiddenItems", "displays.useThawBarForAlwaysHidden", "general.useThawBarOnNotchOverflow",
        "general.thawBarHandOff",
        "displays.spacingApplyMode", "displays.template", "displays.wideDisplayRule", "pane.spaces",
        "spaces.hideInThisSpace", "spaces.disableHoverReveal", "spaces.revealStripHeight",
        "spaces.showSpaceIndicator", "spaces.fullScreenAppearanceEverywhere",
        "hotkeys.toggleSwap", "hotkeys.toggleZenMode", "hotkeys.showItemHints", "hotkeys.toggleItemsPanel", "hotkeys.openMenuBarItems",
        "hotkeys.revealSystemMenuBar", "hotkeys.toggleAutoRehide", "hotkeys.toggleLayoutEditor", "hotkeys.toggleLayoutWindow",
        "privacy.otherApps",
        "tools.diagnosticLogMaxSizeMB", "tools.diagnosticLogRetentionDays", "tools.diagnosticLogRotationInterval",
        "tools.saveItemList",
    ]

    static func entry(withID id: String) -> SearchEntry? {
        entries.first { $0.id == id }
    }

    /// @Published property names that are intentionally absent from the
    /// index because they are deprecated, internal, or currently commented out
    /// of the UI. The drift-guard test allows these.
    static let nonSearchableProperties: Set<SettingsProperty> = [
        .general("lastCustomThawIcon"),
        .thawBar("useThawBar"),
        .thawBar("useThawBarOnlyOnNotchedDisplay"),
        .thawBar("thawBarLocation"),
        // An error channel, not a setting.
        .general("thawIconPersistenceError"),
        // One of the Right-click row's choices; search finds the row through iconPanePlacement.
        .general("rightClickOpensMenu"),
        // The radius slider shows only under Round screen corners.
        .appearance("screenCornerRadius"),
        // Shown under Section divider style only while Custom is chosen; search finds that.
        .layout("customSectionDividerImage"),
        .layout("customSectionDividerIsTemplate"),
        // Its row is commented out of Layout: the timeout has no effect on macOS 27.
        .layout("menuBarOrderFulfillmentTimeout"),
        // Set by Replace Control Center items, indexed under layout.enableModuleStandIns.
        .layout("enableTimeMachineTakeover"),
        .layout("enableTextInputTakeover"),
        .layout("optInStandIns"),
        .layout("skippedModuleStandIns"),
        // Experimental toggles with no Settings UI.
        .layout("enableExperimentalOverflowPrevention"),
        .layout("enableTimerTakeover"),
        // Set by Hide items again, indexed under visibility.autoRehide.
        .visibility("rehideStrategy"),
        .visibility("rehideInterval"),
        // Tuning kept out of Settings on purpose; settings URIs still reach it.
        .layout("iconRefreshInterval"),
        // Shown under the alerts switch, which search finds.
        .visibility("recordingWatchScreen"),
        .visibility("recordingWatchPlacement"),
        // Under Apps that change settings, which the pane entry finds; the
        // allowed apps are a list, not a setting.
        .privacy("isSettingsURIEnabled"),
        .privacy("whitelistedApps"),
    ]

    /// Returns the entries that belong to the given pane.
    static func entries(for pane: SettingsNavigationIdentifier) -> [SearchEntry] {
        entries.filter { $0.pane == pane }
    }
}
