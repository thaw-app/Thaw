//
//  MenuBarAppearanceManager+WindowContact.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AsyncAlgorithms
import Combine
import CoreGraphics
import Observation

extension MenuBarAppearanceManager {
    func lookVisibility(on displayID: CGDirectDisplayID) -> MenuBarLookVisibility {
        .resolve(
            needsWindow: effectiveConfiguration.showsOnlyWhenWindowTouches,
            isPreviewing: previewConfiguration != nil,
            isTouched: windowContact.touches[displayID]
        )
    }

    /// Runs body for the display's current visibility and each later change, until the token is released.
    func observeLookVisibility(on displayID: CGDirectDisplayID, perform body: @escaping @MainActor () -> Void) -> AnyCancellable {
        let changes = Observations { [weak self] in self?.lookVisibility(on: displayID) }.removeDuplicates()
        let task = Task { @MainActor in
            for await _ in changes {
                body()
            }
        }
        return AnyCancellable { task.cancel() }
    }

    /// Watches windows only while a look on screen depends on them.
    func followWindowContactIfNeeded() {
        windowContact.update(wanted: effectiveConfiguration.showsOnlyWhenWindowTouches && !overlayPanels.isEmpty)
    }
}
