//
//  SingleInstanceRule.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Thaw's side of the single-instance rule: its bundle identifiers, how a launch started, and the
/// restart argument.
nonisolated extension SingleInstanceRule {
    /// Thaw passes its own process identifier to the copy it starts when it restarts itself.
    static let relaunchArgument = "--relaunched-from"

    /// The release bundle identifier. Other builds append one component, such as `.debug`.
    static let baseBundleIdentifier = "com.stonerl.Thaw"

    /// Bundles under Thaw's identifier that are parts of Thaw, not copies of the app.
    private static let componentSuffixes: Set = ["MenuBarCaptureService", "ThawControls", "tests"]

    /// How this process was started.
    enum LaunchMode: Equatable {
        case app
        case settingsProcess
        case visibilityRecovery
        case testHost
    }

    /// True for the main app of any Thaw build, or for this build's own bundle when it was renamed.
    static func isThawApp(bundleIdentifier: String?, ownBundleIdentifier: String? = nil) -> Bool {
        isCopy(
            bundleIdentifier: bundleIdentifier,
            of: baseBundleIdentifier,
            componentSuffixes: componentSuffixes,
            ownBundleIdentifier: ownBundleIdentifier
        )
    }

    static func launchMode(arguments: [String], environment: [String: String]) -> LaunchMode {
        if TestHosting.isActive(environment: environment) {
            return .testHost
        }
        if arguments.contains(SettingsProcessRoute.launchArgument) {
            return .settingsProcess
        }
        if arguments.contains(NativeVisibilityRecoveryLaunch.argument) {
            return .visibilityRecovery
        }
        return .app
    }

    /// The launch arguments that tell the new copy which process it replaces.
    static func relaunchArguments(replacing processIdentifier: pid_t) -> [String] {
        [relaunchArgument, String(processIdentifier)]
    }

    /// The process this copy replaces, when it was started by a restart.
    static func relaunchedFrom(arguments: [String]) -> pid_t? {
        guard let index = arguments.firstIndex(of: relaunchArgument), arguments.indices.contains(index + 1) else {
            return nil
        }
        return pid_t(arguments[index + 1])
    }

    /// The shared rule with Thaw's launch modes and bundle identifiers.
    static func decide(
        ownProcessIdentifier: pid_t,
        ownBundleIdentifier: String?,
        launchMode: LaunchMode,
        lock: LockState,
        relaunchedFrom: pid_t?,
        running: [RunningProcess]
    ) -> Decision {
        decide(
            ownProcessIdentifier: ownProcessIdentifier,
            isAppLaunch: launchMode == .app,
            lock: lock,
            relaunchedFrom: relaunchedFrom,
            running: running,
            isCopy: { isThawApp(bundleIdentifier: $0, ownBundleIdentifier: ownBundleIdentifier) }
        )
    }
}
