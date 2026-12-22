//
//  DisplayChangeFixtures.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
@testable import Thaw

extension DisplayArrangement {
    /// The built-in display alone.
    static let single = DisplayArrangement(frames: [1: CGRect(x: 0, y: 0, width: 1512, height: 982)], mainDisplayID: 1)

    /// The built-in display with an external one to its right.
    static let docked = DisplayArrangement(
        frames: [1: CGRect(x: 0, y: 0, width: 1512, height: 982), 2: CGRect(x: 1512, y: 0, width: 2560, height: 1440)],
        mainDisplayID: 1
    )
}

extension MenuBarDisplayChangeEffects {
    /// Effects on fresh managers, except the ones a test passes in to watch.
    convenience init(
        itemManager: MenuBarItemManager = MenuBarItemManager(),
        imageCache: any DisplayChangeImageCache = MenuBarItemImageCache(),
        displaySettings: any DisplayChangeSpacing = DisplaySettingsManager(),
        profiles: ProfileManager = ProfileManager(),
        presentationMonitor: PresentationMonitor = PresentationMonitor(),
        menuBarManager: MenuBarManager = MenuBarManager()
    ) {
        self.init(
            itemManager: itemManager,
            repairs: itemManager.repairs,
            imageCache: imageCache,
            displaySettings: displaySettings,
            profiles: profiles,
            presentationMonitor: presentationMonitor,
            menuBarManager: menuBarManager
        )
    }
}
