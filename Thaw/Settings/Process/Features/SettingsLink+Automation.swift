//
//  SettingsLink+Automation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The Modules page's Recently list. Only the app sees what Thaw does on its own, so it sends its log.
@MainActor
enum AutomationLink {
    /// Sent by the app: what it did on its own since it started, newest first.
    static let recent = "automation.recent"

    static func app(_ log: AutomationLog) -> SettingsAppFeature {
        SettingsAppFeature(statuses: [recent: { SettingsLinkPayload.encode(log.events) }])
    }

    static func child(_ log: AutomationLog) -> SettingsChildFeature {
        SettingsChildFeature(statuses: [
            recent: { payload in
                SettingsLinkPayload.decode([AutomationEvent].self, from: payload).map(log.mirror)
            },
        ])
    }
}
