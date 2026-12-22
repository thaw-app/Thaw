//
//  PermissionTestSupport.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
@testable import Thaw

/// Answers a test permission's checks and records what the permission asks for.
final class PermissionProbe {
    var granted = false
    var asyncGranted = false
    var requests = 0
    var changes = 0
    var opened: [URL] = []
}

/// A permission answered by probe. Its settings pane is recorded rather than opened,
/// and it hears activation only from center.
@MainActor
func makePermission(
    probe: PermissionProbe,
    summary: String? = nil,
    isRequired: Bool = true,
    settingsURL: URL? = nil,
    asyncCheck: Bool = false,
    declinedHint: String? = nil,
    pendingHint: (() -> String?)? = nil,
    reply: (granted: Bool, prompted: Bool) = (false, true),
    budget: Int = 10,
    center: NotificationCenter = NotificationCenter()
) -> Permission {
    let permission = Permission(
        title: "Stub",
        iconName: "star",
        iconColor: .orange,
        details: ["Long detail"],
        summary: summary,
        declinedHint: declinedHint,
        pendingHint: pendingHint,
        isRequired: isRequired,
        settingsURL: settingsURL,
        check: { probe.granted },
        asyncCheck: asyncCheck ? { probe.asyncGranted } : nil,
        request: { completion in
            probe.requests += 1
            completion(reply.granted, reply.prompted)
        },
        pollInterval: 3600,
        ungrantedPollBudget: budget,
        activationCenter: center,
        openURL: { probe.opened.append($0) }
    )
    permission.onChange = { probe.changes += 1 }
    return permission
}
