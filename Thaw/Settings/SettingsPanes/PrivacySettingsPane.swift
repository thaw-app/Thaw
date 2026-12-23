//
//  PrivacySettingsPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawModuleKit
import ThawUI

/// What the app may see and where anything goes: the permissions it holds,
/// the apps it lets change its settings, the pixels it reads, and the
/// network calls it makes. The move record lives on Troubleshooting, beside
/// the diagnostic log it mirrors.
struct PrivacySettingsPane: View {
    @Environment(AppState.self) private var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    @Bindable var updatesManager: UpdatesManager
    @Bindable var privacySettings: PrivacySettings

    var body: some View {
        SettingsPageForm {
            SettingsPrivacyNotice(
                title: "No analytics or tracking",
                message: "\(Constants.displayName) collects no analytics or usage data. Permission checks stay on your Mac. The only network calls are the ones listed below, and each has a switch."
            )

            ThawSection("Network access") {
                networkAccess
            }

            OtherAppsSection(settings: appState.settings.privacy)
                .fullModeOnly()

            ThawSection("Questions about privacy?") {
                PrivacyQuestionsDisclaimer()
            }

            ThawSection("Permissions") {
                ForEach(appState.permissions.allPermissions) { permission in
                    permissionRow(permission)
                        .settingsSearchAnchor(Self.searchAnchor(for: permission))
                }
                notificationsRow(appState.userNotificationManager.permission)
                    .settingsSearchAnchor("privacy.notifications")
            }

            CaptureInspectorSection()

            // Only while the status icon is on: with it off nothing reads the
            // connection, so there is nothing to account for.
            if appState.moduleHost.isEnabled(.widgets) {
                ThawSection("Local connection status") {
                    Text(Self.connectionNote(simpleMode: isSimpleMode))
                        .foregroundStyle(ThawInk.supporting)
                }
            }
        }
    }

    /// Simple Mode has no Modules page, so it doesn't say Widgets is turned off there.
    static func connectionNote(simpleMode: Bool) -> LocalizedStringResource {
        if simpleMode {
            return "The widget icon reads the connection type from macOS on this Mac. It does not contact a server or send network details."
        }
        return "The widget icon reads the connection type from macOS on this Mac. It does not contact a server or send network details, and it stops reading when you turn Widgets off in Modules."
    }

    // MARK: Permissions

    /// One permission: what it is, why the app asks, and the control that
    /// changes it.
    private func permissionRow(_ permission: Permission) -> some View {
        HStack(alignment: .firstTextBaseline) {
            PermissionLabel(permission: permission)
            Spacer()
            PermissionStatusControl(permission: permission)
        }
        .annotation {
            Text(permission.details.joined(separator: " "))
        }
    }

    /// Asked for only when Thaw first notifies, so a refusal would otherwise never show.
    /// The search entry for a permission's row.
    /// The settings search anchor for a permission's row. Each permission has its
    /// own: a shared anchor scrolls and flashes whichever row comes first.
    private static func searchAnchor(for permission: Permission) -> String {
        switch permission {
        case is AccessibilityPermission: "privacy.accessibility"
        case is ScreenRecordingPermission: "privacy.screenRecording"
        case is FullDiskAccessPermission: "privacy.fullDiskAccess"
        case is ControlCenterAppListPermission: "privacy.controlCenterAppList"
        default: "privacy.\(permission.iconName)"
        }
    }

    private func notificationsRow(_ permission: NotificationPermission) -> some View {
        HStack(alignment: .firstTextBaseline) {
            PermissionLabel(permission: permission)
            Spacer()
            PermissionStatusControl(permission: permission)
        }
        .annotation {
            Text(Self.notificationsNote(permission.authorization))
        }
    }

    static func notificationsNote(_ authorization: NotificationAuthorization) -> LocalizedStringResource {
        switch authorization {
        case .allowed: "\(Constants.displayName) tells you when an update is ready and when a shortcut changes a setting."
        case .off: "Notifications are off. \(Constants.displayName) can't tell you about updates or shortcut changes."
        case .notAsked: "\(Constants.displayName) asks the first time it has something to tell you."
        }
    }

    // MARK: Network access

    @ViewBuilder
    private var networkAccess: some View {
        if Constants.supportsSparkleUpdates {
            // One picker, not two switches: downloading implies checking.
            ThawPicker("Automatic updates", selection: $updatesManager.automaticUpdates) {
                ForEach(AutomaticUpdates.allCases) { mode in
                    Text(mode.localized).tag(mode)
                }
            }
            .settingsSearchAnchor("privacy.automaticUpdates")
            .annotation {
                Text("Checking asks \(updateHost) whether a newer version exists. Downloading also fetches it in the background; without it, the download starts only after you accept an update. The release notes shown with an update come from the same server.")
            }

            Toggle(isOn: $privacySettings.fetchReleaseNotes) {
                Text("What’s New notes")
                    .settingsSearchAnchor("privacy.fetchReleaseNotes")
            }
            .annotation {
                Text("Fetches the latest release notes from \(changelogHost) when you open What’s New and keeps a copy for offline use. When this is off, What’s New shows the last copy it fetched, if there is one.")
            }

            Toggle("Show release notes after an update", isOn: $privacySettings.showReleaseNotesAfterUpdate)
                .settingsSearchAnchor("privacy.showReleaseNotesAfterUpdate")
                .annotation {
                    Text("Opens What’s New the first time \(Constants.displayName) starts after an update. You can still open it from \(Constants.displayName)’s menu or About.")
                }
        } else {
            Text("This build of \(Constants.displayName) makes no network calls.")
                .foregroundStyle(ThawInk.supporting)
        }
    }

    /// Read from the updater's own Info.plist key so the row cannot name a
    /// different server. NetworkAccessInventoryTests keeps the list complete.
    private var updateHost: String {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
        return feed.flatMap(URL.init(string:))?.host ?? String(localized: "the update server")
    }

    private var changelogHost: String {
        Constants.changelogURL.host ?? String(localized: "the repository")
    }
}
