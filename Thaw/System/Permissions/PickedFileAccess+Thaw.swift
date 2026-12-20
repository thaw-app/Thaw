//
//  PickedFileAccess+Thaw.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import PlatformRuntimeKit

extension PickedFileAccess {
    /// Control Center's list of apps allowed in the menu bar, which native app
    /// hiding switches apps off in.
    static let controlCenterAppList = PickedFileAccess(
        fileURL: URL(fileURLWithPath: CFPreferencesTrackedApplications.defaultDomain + ".plist"),
        bookmarkKey: "NativeAppHidingAppListBookmark",
        title: String(localized: "Grant Access to Control Center's App List"),
        message: String(localized: "Select “group.com.apple.controlcenter.plist” to let \(Constants.displayName) hide apps the way System Settings does. \(Constants.displayName) is granted access to this one file only."),
        prompt: String(localized: "Grant Access")
    )

    static let controlCenterVisibilityRecovery = PickedFileAccess(
        fileURL: URL(fileURLWithPath: CFPreferencesTrackedApplications.defaultDomain + ".plist"),
        bookmarkKey: "NativeVisibilityRecoveryFileBookmark",
        title: String(localized: "Grant Access to Restore Menu Bar Items"),
        message: String(localized: "Select “group.com.apple.controlcenter.plist” to restore app visibility. Recovery will not change saved item positions."),
        prompt: String(localized: "Grant Access")
    )

    /// The file macOS keeps the override indicator's Live Activity switches in. Anything may
    /// read it; writing takes this grant or Full Disk Access.
    static let overrideIndicatorSwitches = PickedFileAccess(
        fileURL: OverrideIndicatorQuiet.fileURL,
        bookmarkKey: "OverrideIndicatorSwitchesBookmark",
        title: String(localized: "Grant Access to the Override Indicator's Settings"),
        message: String(localized: "Select “com.apple.universalaccess.plist” to let \(Constants.displayName) keep the override indicator hidden. \(Constants.displayName) is granted access to this one file only."),
        prompt: String(localized: "Grant Access")
    )
}
