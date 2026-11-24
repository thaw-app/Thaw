//
//  AXProviderConfiguration.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Synchronization

/// What the walk reads from the host app's settings. The defaults read the standard defaults
/// under the keys Thaw uses; an app that keeps its settings elsewhere installs its own.
public struct AXProviderConfiguration: Sendable {
    /// Whether the walk runs in the AX helper process. On unless switched off.
    public var subprocessEnabled: @Sendable () -> Bool = {
        UserDefaults.standard.object(forKey: "AXEnumerationViaSubprocess") as? Bool ?? true
    }

    /// Whether hosts get the extra scene probe during a walk.
    public var sceneProbesEnabled: @Sendable () -> Bool = {
        UserDefaults.standard.bool(forKey: "Thaw.diagnosticRestrictionSceneProbes")
    }

    /// The saved section order, identifiers by section name.
    public var savedOrder: @Sendable () -> [String: [String]] = { SavedSectionOrderDefaults.read() }

    /// The bundles that had menu bar items when the app last ran.
    public var formerHosts: @Sendable () -> Set<String> = { UnseenMenuBarHosts.formerHosts() }

    /// The tallest live menu bar height known, or nil until one has been read.
    public var menuBarHeight: @Sendable () -> CGFloat? = { nil }

    /// Whether a child's frame is worth comparing against its descendants' for diagnostics.
    public var shouldCompareFrame: @Sendable (_ ownerPID: pid_t, _ identity: String) -> Bool = { _, _ in false }

    public init() {}

    private static let installed = Mutex(AXProviderConfiguration())

    public static var current: AXProviderConfiguration {
        installed.withLock { $0 }
    }

    public static func install(_ configuration: AXProviderConfiguration) {
        installed.withLock { $0 = configuration }
    }
}
