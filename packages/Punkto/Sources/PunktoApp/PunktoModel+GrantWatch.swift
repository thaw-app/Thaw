//
//  PunktoModel+GrantWatch.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension PunktoModel {
    /// Reads the panel again when the menu bar process reports the Accessibility grant.
    func refreshPanelOnAccessibilityGrant(
        from center: NotificationCenter = DistributedNotificationCenter.default()
    ) -> any NSObjectProtocol {
        center.addObserver(forName: PunktoSignal.accessibilityGranted.name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.refreshPanel() }
        }
    }
}
