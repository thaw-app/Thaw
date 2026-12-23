//
//  ThawUIWords+Permissions.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

// MARK: - Permissions

extension PermissionStrings {
    static let thaw = PermissionStrings(
        optional: "Optional",
        granted: "Granted",
        grantAccess: "Grant Access",
        openSettings: "Open System Settings"
    )
}

extension PermissionListStrings {
    static let thaw = PermissionListStrings(
        status: .thaw,
        waitingForAccess: "Waiting for access",
        chooseFile: "Choose File…",
        waiting: "Waiting…"
    )
}

extension Permission: PermissionRowPresentable {
    var titleText: Text {
        Text(title)
    }

    func rowSubtitle(grantedWhileShown: Bool) -> Text {
        Text(subtitle(grantedWhileShown: grantedWhileShown))
    }
}

extension PermissionLabel {
    init(permission: any PermissionPresentable, titleFont: ThawFont? = nil, badgePlacement: BadgePlacement = .adjacent) {
        self.init(permission: permission, strings: .thaw, titleFont: titleFont, badgePlacement: badgePlacement)
    }
}

extension PermissionStatusControl {
    init(permission: any PermissionPresentable, layout: Layout = .inline) {
        self.init(permission: permission, strings: .thaw, layout: layout)
    }
}

// MARK: - Onboarding

extension OnboardingQuitButton {
    init(help: LocalizedStringResource) {
        self.init(title: "Quit \(Constants.displayName)", help: help)
    }
}
