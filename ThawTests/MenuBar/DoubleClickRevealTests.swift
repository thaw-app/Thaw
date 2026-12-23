//
//  DoubleClickRevealTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// Keeps a double-click on empty menu bar space showing every item, also when
/// the hidden section is already open over an app with long menus.
@MainActor
@Suite("Double-click reveal")
struct DoubleClickRevealTests {
    // MARK: - shouldGuardSecondClick

    @Test("The second click is caught until always-hidden items are shown", arguments: [false, true])
    func secondClickIsCaughtUntilAllIsShown(isAlwaysHiddenShown: Bool) {
        #expect(MenuBarSection.shouldGuardSecondClick(
            showOnDoubleClick: true,
            isAlwaysHiddenEnabled: true,
            isAlwaysHiddenShown: isAlwaysHiddenShown
        ) == !isAlwaysHiddenShown)
    }

    @Test("The second click is left alone when a double-click shows nothing more")
    func secondClickIsLeftAlone() {
        #expect(!MenuBarSection.shouldGuardSecondClick(
            showOnDoubleClick: false,
            isAlwaysHiddenEnabled: true,
            isAlwaysHiddenShown: false
        ))
        #expect(!MenuBarSection.shouldGuardSecondClick(
            showOnDoubleClick: true,
            isAlwaysHiddenEnabled: false,
            isAlwaysHiddenShown: false
        ))
    }

    // MARK: - needsApplicationMenusHidden

    private func needsMenusHidden(
        _ mode: MenuBarSection.PresentationMode,
        hideApplicationMenus: Bool = true,
        isThawFrontmost: Bool = false,
        isSettingsPresented: Bool = false
    ) -> Bool {
        MenuBarSection.needsApplicationMenusHidden(
            mode: mode,
            hideApplicationMenus: hideApplicationMenus,
            isThawFrontmost: isThawFrontmost,
            isSettingsPresented: isSettingsPresented
        )
    }

    @Test("Items that fit beside an app's menus leave them alone")
    func fittingItemsLeaveMenus() {
        #expect(!needsMenusHidden(.inline))
        #expect(needsMenusHidden(.inlineHidingApplicationMenus))
        #expect(!needsMenusHidden(.iceBar, isThawFrontmost: true))
    }

    /// The second click can come before the app is in front again.
    @Test("A fit measured against Thaw's own menus isn't trusted")
    func thawsOwnMenusAreNotTrusted() {
        #expect(needsMenusHidden(.inline, isThawFrontmost: true))
        #expect(!needsMenusHidden(.inline, isThawFrontmost: true, isSettingsPresented: true))
    }

    @Test("The application menus stay when hiding them is turned off")
    func turnedOffSettingIsRespected() {
        #expect(!needsMenusHidden(.inline, hideApplicationMenus: false, isThawFrontmost: true))
    }
}
