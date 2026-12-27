//
//  SettingsLink+LayoutState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import ThawCapture
import ThawLayout

/// What the Layout page shows of the menu bar, in parts that change apart from each other.
/// Lists that come from sets are sorted, because a set's order is not the same from one encoding to the next.
nonisolated enum LayoutState {
    /// The sections as they are saved, and what the engine makes of them.
    struct Sections: Codable, Equatable {
        var isOperational = false
        var isHidingAvailable = false
        var isRestrictionApplied = false
        var revealed: MenuBarSectionName?
        var concealedSections = [MenuBarSectionName]()
        var enabled = [MenuBarSectionName]()
        /// Each section's saved identifiers, by its raw value.
        var order = [String: [String]]()
        var assignment = [String: MenuBarSectionName]()
        var overflowHidden = [String]()
        var concealed = [String]()
    }

    /// The items each section lists, and what each of them can do.
    struct Items: Codable, Equatable {
        /// Each section's items in display order, by its raw value.
        var rows = [String: [String]]()
        /// Items listed otherwise than the item list has them: folded ones, kept folders and retained ones.
        var others = [MenuBarItem]()
        var places = [String: Place]()
        var newItems: NewItemsPlacement?
        var overflows = [Overflow]()
    }

    struct Place: Codable, Equatable {
        var section: MenuBarSectionName
        var authored: MenuBarSectionName
        /// The sections macOS lets the item go to.
        var allowed: [MenuBarSectionName]
        var appWideOverride: AppWideOverride?
        var canBeForgotten: Bool
    }

    /// The system's own overflow on one display.
    struct Overflow: Codable, Equatable {
        var displayID: CGDirectDisplayID
        var isActive: Bool
        var controlBounds: [CGRect]
    }

    /// What the page warns about or explains.
    struct Conditions: Codable, Equatable {
        var areControlItemsMissing = false
        var placementBlock: ControlItem.PlacementBlock?
        var unseenHosts = [String]()
        var notShownOnBar = [MenuBarItemTag]()
        var nativeHiding = NativeHiding()
        /// Why a replacement can't run, by its item's raw value.
        var replacementProblems = [String: String]()
        var hiddenItemsNeedPictures = false
        var isLayoutWindowOpen = false
        var hidesOverrideIndicator = false
        /// The app takes the pictures, so only it knows of a pause.
        var capturePauseMinutes: Int?
    }

    struct NativeHiding: Codable, Equatable {
        var isActive = false
        var recordNeedsAttention = false
        var previousRecoveryFailed = false
        var lastError: String?
        var failedStartNotice: String?
        var untrackedApps = [String]()
        var leftAloneApps = [String]()
    }

    struct Groups: Codable, Equatable {
        var groups = MenuBarItemGroupSet.empty
        var folders = GroupFolderState(folders: [], styles: [:])
        /// The latest of the page's commands these have, as in LayoutCommandReceiver.
        var ran = 0
    }

    struct Spacers: Codable, Equatable {
        var spacers = [MenuBarSpacer]()
        var saveFailure: String?
        var ran = 0
    }

    struct CustomItems: Codable, Equatable {
        var items = [CustomMenuBarItem]()
        var ran = 0
    }

    /// A struct, since a status of nil sends nothing.
    struct Notice: Codable, Equatable {
        var refusal: LayoutBarFeedbackCenter.Refusal?
    }
}

nonisolated extension LayoutState.Items {
    /// The section's items, taken from the item list where it has them as Layout lists them.
    /// One that is in neither yet is left out until the item list arrives.
    func listed(in section: MenuBarSectionName, from cache: MenuBarItemCache) -> [MenuBarItem] {
        let items = Dictionary((others + cache.managedItems).map { ($0.uniqueIdentifier, $0) }) { first, _ in first }
        return (rows[section.rawValue] ?? []).compactMap { items[$0] }
    }
}

// MARK: - Read from the app

extension LayoutState.Sections {
    @MainActor
    init(reading appState: AppState) {
        let controller = appState.menuBarManager.sectionController
        let hasAlwaysHidden = appState.settings.layout.isAlwaysHiddenSectionEnabled
        self.init(
            isOperational: controller.isOperational,
            isHidingAvailable: controller.isHidingAvailable,
            isRestrictionApplied: controller.isRestrictionApplied,
            revealed: controller.revealedSection,
            concealedSections: MenuBarSectionName.allCases.filter(controller.isSectionHidden),
            enabled: MenuBarSectionName.allCases.filter { $0 != .alwaysHidden || hasAlwaysHidden },
            order: Dictionary(uniqueKeysWithValues: controller.sectionItemOrder.map { ($0.key.rawValue, $0.value) }),
            assignment: controller.sectionAssignment,
            overflowHidden: controller.overflowHiddenIdentifiers.sorted(),
            concealed: controller.effectivelyConcealedIdentifiers.sorted()
        )
    }
}

extension LayoutState.Items {
    @MainActor
    init(reading appState: AppState) {
        let controller = appState.menuBarManager.sectionController
        let experimental = appState.settings.layout.enableExperimentalSystemItemHiding
        let inventory = DisplayedItemInventory.cache(appState: appState)
        let cached = Dictionary(appState.itemManager.managedItems.map { ($0.uniqueIdentifier, $0) }) { first, _ in first }
        for section in MenuBarSectionName.allCases {
            let items = LayoutDisplayedItems.items(in: section, from: inventory, appState: appState)
            rows[section.rawValue] = items.map(\.uniqueIdentifier)
            others += items.filter { cached[$0.uniqueIdentifier] != $0 }
            for item in items where places[item.uniqueIdentifier] == nil {
                places[item.uniqueIdentifier] = LayoutState.Place(
                    section: controller.section(for: item),
                    authored: controller.authoredSection(for: item.uniqueIdentifier),
                    allowed: MenuBarSectionName.allCases.filter {
                        MenuBarBackendProvider.current.canAssign(item, to: $0, experimentalSystemItemHiding: experimental)
                    },
                    appWideOverride: appState.itemManager.appWideOverride(for: item, appState: appState),
                    canBeForgotten: LayoutAbsentItems.isStandIn(item) && LayoutStandInForget.isOffered(for: item, appState: appState)
                )
            }
        }
        newItems = appState.itemManager.newItemsPlacement
        // The engine doesn't publish its overflow, but its observable copy changes with it.
        _ = appState.nativeOverflowPresence.displayIDs
        overflows = NSScreen.screens.map(\.displayID).map {
            LayoutState.Overflow(
                displayID: $0,
                isActive: controller.isNativeOverflowActive(on: $0),
                controlBounds: controller.nativeOverflowControlBounds(on: $0)
            )
        }
    }
}

extension LayoutState.Conditions {
    @MainActor
    init(reading appState: AppState) {
        let (itemManager, menuBarManager) = (appState.itemManager, appState.menuBarManager)
        areControlItemsMissing = itemManager.areControlItemsMissing
        placementBlock = menuBarManager.controlItem(withName: .visible)?.placementBlock
        unseenHosts = itemManager.unseenHostBundleIDs.sorted()
        notShownOnBar = itemManager.itemsNotShownOnBarTags.sorted { $0.tagIdentifier < $1.tagIdentifier }
        nativeHiding = LayoutState.NativeHiding(reading: menuBarManager)
        hiddenItemsNeedPictures = appState.imageCache.hiddenItemsNeedPictures
        isLayoutWindowOpen = appState.navigationState.isLayoutEditorPresented
        hidesOverrideIndicator = appState.settings.layout.hideOverrideIndicator
        capturePauseMinutes = ScreenCapture.pauseRemaining.map(LayoutWarningState.minutes)
        for item in SystemExtraItem.allCases {
            switch menuBarManager.systemExtraTakeover.status(for: item).phase {
            case .off, .ready, .active: break
            case let .unavailable(reason), let .failed(reason): replacementProblems[item.rawValue] = reason
            }
        }
    }
}

extension LayoutState.NativeHiding {
    @MainActor
    init(reading menuBarManager: MenuBarManager) {
        let experiment = menuBarManager.nativeAppHidingExperiment
        // The controller behind isActive isn't observable; isRunning is set each time it starts or stops.
        _ = experiment.isRunning
        self.init(
            isActive: experiment.isActive,
            recordNeedsAttention: experiment.journalNeedsAttention,
            previousRecoveryFailed: experiment.previousSessionRecoveryFailed,
            lastError: experiment.lastError,
            failedStartNotice: experiment.failedStartNotice,
            untrackedApps: menuBarManager.nativeUntrackedBundleIDs.sorted(),
            leftAloneApps: menuBarManager.nativeLeftAloneBundleIDs.sorted()
        )
    }
}
