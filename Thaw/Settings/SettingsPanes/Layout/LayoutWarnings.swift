//
//  LayoutWarnings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawCapture
import ThawUI

/// What Layout's warning is worked out from, kept by the surface that shows it:
/// Settings › Layout or the Layout window.
struct LayoutWarningState: Equatable {
    /// Set while macOS has Thaw itself switched off in its menu bar settings.
    var isDeniedBySystem = false
    /// Set when Thaw itself runs from outside /Applications.
    var runsOutsideApplications = false
    /// Set while macOS is not drawing some Visible items on the display the bars show.
    var shortfall = BarShortfall()
    /// While editing, what does not fit goes to the Thaw Bar on Done, so running out of room is no warning.
    var isEditingNativeLayout = false
    /// The minutes left before Thaw asks macOS for captures again, or nil when it is not waiting.
    var capturePauseMinutes: Int?

    var barsAreOutOfRoom: Bool {
        shortfall.isOutOfRoom && !isEditingNativeLayout
    }

    /// The one warning to show, or nil when nothing is wrong.
    @MainActor
    func banner(itemManager: MenuBarItemManager) -> LayoutBanner? {
        banner(
            hasItemsOutOfReach: !itemManager.unseenHostBundleIDs.isEmpty,
            hasScreenRecording: ScreenCapture.hasCachedScreenRecordingPermission
        )
    }

    func banner(hasItemsOutOfReach: Bool, hasScreenRecording: Bool) -> LayoutBanner? {
        LayoutBanner.mostSerious(
            isDeniedBySystem: isDeniedBySystem,
            runsOutsideApplications: runsOutsideApplications,
            hasItemsOutOfReach: hasItemsOutOfReach,
            isOutOfRoom: barsAreOutOfRoom,
            hasItemsMacOSHides: !shortfall.hiddenByMacOS.isEmpty && !isEditingNativeLayout,
            hasScreenRecording: hasScreenRecording,
            isCapturePaused: capturePauseMinutes != nil
        )
    }

    /// Whole minutes, rounded up so the last one never reads as zero.
    static func minutes(of pause: Duration) -> Int {
        Int((pause / .seconds(60)).rounded(.up))
    }
}

/// Layout's warning, drawn for the banner its state gives.
struct LayoutWarningView: View {
    @Environment(AppState.self) private var appState
    let banner: LayoutBanner?
    @Binding var state: LayoutWarningState
    let itemManager: MenuBarItemManager
    /// How the warning reaches the running app from its settings process. Nil in the app.
    var remote = SettingsRemote.current

    var body: some View {
        switch banner {
        case .deniedBySystem:
            ThawPlacementWarning(block: .deniedBySystem)
        case .outsideApplications:
            ThawPlacementWarning(block: .outsideApplications)
        case .outOfReach:
            SettingsWarningPill(
                title: "Some menu bar items are out of reach",
                message: Self.outOfReachMessage(for: itemManager.unseenHostBundleIDs),
                systemImage: "eye.trianglebadge.exclamationmark",
                actionTitle: "Relaunch \(Constants.displayName)",
                action: { ToolsTasks.relaunch(appState, remote: remote) }
            )
        case .outOfRoom:
            OutOfRoomWarning(hiddenItemNames: state.shortfall.namesNotDrawn)
        case .hiddenByMacOS:
            HiddenByMacOSWarning(items: state.shortfall.hiddenByMacOS)
        case .noScreenRecording:
            SettingsWarningPill(
                title: "Showing app icons",
                message: "Add Screen Recording to see your real menu bar icons instead.",
                systemImage: "eye.slash",
                actionTitle: "Grant Access",
                action: { appState.permissions.screenRecording.performRequest() }
            )
        case .capturePaused:
            SettingsWarningPill(
                title: "macOS stopped answering screen captures",
                message: Self.capturePausedMessage(minutes: state.capturePauseMinutes ?? 1),
                systemImage: "exclamationmark.triangle.fill",
                tint: .orange
            )
        case nil:
            EmptyView()
        }
    }

    static func capturePausedMessage(minutes: Int) -> LocalizedStringResource {
        let wait = Duration.seconds(minutes * 60).formatted(.units(allowed: [.minutes], width: .wide))
        return "\(Constants.displayName) will try again in \(wait)."
    }

    /// Format warning names as a localized list with singular/plural sentences for subject agreement.
    static func outOfReachMessage(for bundleIDs: Set<String>) -> LocalizedStringResource {
        let names = appNames(for: bundleIDs)
        return bundleIDs.count == 1
            ? "\(names) is running, but \(Constants.displayName) can't see its menu bar items, so it can't hide or arrange them. If its icon is missing from the menu bar too, quit and reopen \(names). Otherwise, relaunch \(Constants.displayName)."
            : "\(names) are running, but \(Constants.displayName) can't see their menu bar items, so it can't hide or arrange them. If their icons are missing from the menu bar too, quit and reopen them. Otherwise, relaunch \(Constants.displayName)."
    }

    private static func appNames(for bundleIDs: Set<String>) -> String {
        let names = bundleIDs.sorted().map { bundleID in
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first?.localizedName ?? bundleID
        }
        return names.formatted(.list(type: .and))
    }
}

/// Keeps a LayoutWarningState current. It goes on the surface and not on the warning,
/// which is no view at all while there is nothing to warn about.
struct LayoutWarningSync: ViewModifier {
    @Environment(AppState.self) private var appState
    @Binding var state: LayoutWarningState
    let itemManager: MenuBarItemManager
    var runsOutsideApplications = ControlItem.runsOutsideApplications
    var capturePause: () -> Duration? = { ScreenCapture.pauseRemaining }

    private static let capturePauseInterval: Duration = .seconds(10)

    func body(content: Content) -> some View {
        content
            .modifier(
                OutOfRoomSync(
                    itemInventory: itemManager.inventory,
                    presence: appState.nativeOverflowPresence,
                    usesNativeHiding: appState.settings.layout.enableNativeAppHiding
                ) { state.shortfall = $0 }
            )
            .onChange(of: appState.mirroredLayout?.conditions.placementBlock, initial: true) { _, block in
                if appState.mirroredLayout != nil {
                    state.isDeniedBySystem = block == .deniedBySystem
                }
            }
            .onChange(of: appState.mirroredLayout?.conditions.capturePauseMinutes, initial: true) { _, minutes in
                if appState.mirroredLayout != nil {
                    state.capturePauseMinutes = minutes
                }
            }
            .task {
                state.runsOutsideApplications = runsOutsideApplications
                guard appState.mirroredLayout == nil, let item = appState.menuBarManager.controlItem(withName: .visible) else { return }
                for await block in item.$placementBlock.values {
                    state.isDeniedBySystem = block == .deniedBySystem
                }
            }
            .task {
                guard appState.mirroredLayout == nil else { return }
                while !Task.isCancelled {
                    let minutes = capturePause().map(LayoutWarningState.minutes)
                    if state.capturePauseMinutes != minutes { state.capturePauseMinutes = minutes }
                    try? await Task.sleep(for: Self.capturePauseInterval)
                }
            }
    }
}
