//
//  PunktoEngineState.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Observation
import PlatformRuntimeKit

/// Punkto's state, trimmed to what the vendored engine reads as `appState`. Every value comes
/// from Punkto's real state; none is a constant standing in for it.
@MainActor @Observable
final class PunktoEngineState {
    /// The two windows the engine reads. Either is nil until Punkto owns that status item.
    struct ControlWindows {
        var visible: NSWindow?
        var hidden: NSWindow?
    }

    let settings: PunktoEngineSettings
    /// The suite every engine read and write of saved state goes to. Never `.standard`, so Punkto
    /// and Thaw don't share saved section order, known identifiers or failure ledgers.
    let defaults: UserDefaults
    let ownBundleID: String
    let menuBarManager: MenuBarManager
    let itemManager: MenuBarItemManager
    let barSettlingObservers: BarSettlingObservers

    /// The kit's controller, the one Punkto already builds for hiding.
    @ObservationIgnored var sectionController: RuntimeSectionController?

    /// The apps Punkto hides, as Punkto's model has them right now.
    @ObservationIgnored let hiddenBundleIDs: () -> Set<String>
    /// Whether Punkto hides with macOS's per-app switch, under which hidden apps publish no items.
    @ObservationIgnored let usesNativeHiding: () -> Bool
    /// The Visible icon's and the Hidden divider's windows. Either is nil while Punkto's order engine is off.
    @ObservationIgnored let controlWindows: () -> ControlWindows

    @ObservationIgnored var onRequestMenuBarAgentPositionRefresh: () -> Bool = { false }

    /// Set while the user ⌘-drags a menu bar item, through `userDragBegan` and `userDragEnded`.
    var isDraggingMenuBarItem = false

    let hidEventManager = HIDEventManager()
    let layoutFeedback = LayoutFeedback()
    let imageCache = ImageCache()
    let spacerManager = MenuBarSpacerManager()
    let groupFolders = GroupFolders()
    let itemGroupManager = MenuBarItemGroupManager()
    let navigationState = AppNavigationState()
    let profileManager = ProfileManager()

    init(
        settings: PunktoEngineSettings = PunktoEngineSettings(),
        defaults: UserDefaults,
        ownBundleID: String,
        sectionController: RuntimeSectionController? = nil,
        hiddenBundleIDs: @escaping () -> Set<String> = { [] },
        usesNativeHiding: @escaping () -> Bool = { false },
        controlWindows: @escaping () -> ControlWindows = { ControlWindows() }
    ) {
        self.settings = settings
        settings.hidesAppleItems = { !usesNativeHiding() }
        self.defaults = defaults
        self.ownBundleID = ownBundleID
        self.sectionController = sectionController
        self.hiddenBundleIDs = hiddenBundleIDs
        self.usesNativeHiding = usesNativeHiding
        self.controlWindows = controlWindows
        Defaults.store = defaults
        let itemManager = MenuBarItemManager()
        self.itemManager = itemManager
        barSettlingObservers = BarSettlingObservers(settling: itemManager.barSettling)
        menuBarManager = MenuBarManager(barSettling: itemManager.barSettling)
        menuBarManager.state = self
    }

    /// Never reached: the SingleInstanceRule seam answers that this launch was the restart.
    func restartSelf() {}

    nonisolated static let fallbackSuiteName = "org.thaw.punkto.engine"

    /// The suite name Punkto's engine state lives in, apart from Thaw's.
    nonisolated static func defaultsSuiteName(forOwnBundleID own: String?) -> String {
        guard let own, !own.isEmpty else { return fallbackSuiteName }
        return own + ".engine"
    }

    /// Opens that suite. Both names differ from any bundle ID, so neither opens the app's own domain.
    nonisolated static func makeDefaults(forOwnBundleID own: String?) -> UserDefaults {
        UserDefaults(suiteName: defaultsSuiteName(forOwnBundleID: own))
            ?? UserDefaults(suiteName: fallbackSuiteName)
            ?? Defaults.store
    }
}

/// Inside this module `UserDefaults.standard` is the engine's suite, so `MenuBarEngineDefaults`, which
/// starts on it, never starts on the app's own domain. Internal, so Punkto's own code never sees it.
extension UserDefaults {
    nonisolated static var standard: UserDefaults { Defaults.store }
}
