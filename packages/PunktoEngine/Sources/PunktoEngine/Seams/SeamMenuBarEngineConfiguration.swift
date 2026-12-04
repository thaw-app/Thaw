//
//  SeamMenuBarEngineConfiguration.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation

/// Seam: the subset of Thaw's MenuBarEngineConfiguration the vendored engine reads.
/// Same name and member names as upstream so call sites stay verbatim.
@MainActor
protocol MenuBarEngineConfiguration: AnyObject, Observable {
    var isAlwaysHiddenSectionEnabled: Bool { get }
    var tempShowInterval: TimeInterval { get }
    var enableExperimentalSystemItemHiding: Bool { get }
    var enableExperimentalOverflowPrevention: Bool { get }
    var enableMenuBarItemOverflow: Bool { get }
    var menuBarOrderFulfillmentTimeout: TimeInterval { get }
    var menuBarArrangementMode: MenuBarArrangementMode { get }
}

/// Punkto's case: no Always Hidden, automatic arrangement, no experiments.
@MainActor @Observable
final class PunktoEngineSettings: MenuBarEngineConfiguration {
    var isAlwaysHiddenSectionEnabled: Bool { false }
    var tempShowInterval: TimeInterval = 15
    var enableExperimentalSystemItemHiding: Bool { false }
    var enableExperimentalOverflowPrevention: Bool { false }
    var enableMenuBarItemOverflow: Bool { false }
    var menuBarOrderFulfillmentTimeout: TimeInterval = 15
    var menuBarArrangementMode: MenuBarArrangementMode { .automatic }
    /// Thaw reads these through appState.settings.layout.
    var layout: PunktoEngineSettings { self }
}
