//
//  PunktoModelFake.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
@testable import PunktoApp
import Testing

/// Stands in for the kit, the settings and the system, and records what the model asked of them.
@MainActor
final class PunktoFake {
    var saved: Set<String> = []
    var hides: [Set<String>] = []
    /// The kit calls and order requests, in the order they came.
    var calls: [String] = []
    /// The apps each restore was asked to put back; nil for every app.
    var restored: [Set<String>?] = []
    var available = true
    var thawRunning = false
    var narrowed = false
    var narrowRequests = 0
    var loginItem = false
    var checksForUpdates = false
    var apps = [HideableApp(bundleID: "com.example.a", name: "A"), HideableApp(bundleID: "com.example.b", name: "B")]
    var appListReads = 0
    var discoveryScans = 0
    var method = PunktoHidingMethod.full
    var showsBar = false
    var iconStyle = PunktoIconStyle.dot
    var hasCustomIcon = false
    var accessibility = true
    /// Granted with Choose Apps rather than All Apps.
    var accessibilityLimited = false
    var accessibilityRequests = 0
    var accessibilityAsked = false
    var picksAnImage = true
    var iconChoices = 0
    var hiddenOrder: [String] = []
    /// The visible and hidden orders each save sent out.
    var orders: [(visible: [String], hidden: [String])] = []
    /// The rows the last saved reorder moved.
    var moved: [String] = []
    /// Whether Native may hide; Full follows `available`.
    var appListAccess = false
    var rehideSeconds = 0
    var hidesOverrideIndicator = false
    var runsOutsideApplications = false
    var movedOverrideIndicator = false
    /// Whether the file the override indicator needs gets picked.
    var picksIndicatorFile = true
    /// Runs while the switch's choice is being recorded.
    var whileRecordingIndicator: (() async -> Void)?
    /// Makes every hide fail, as Native does when the app list can't be written.
    var hidingFails = false
    var lastHideFailed = false
    var needsAccessibilityReapply = false
    var orderFileReadable = true
    /// Whether the pointer is on the menu bar or a menu is open, for the wait to hide again.
    var menuBarInUse = false
    /// Work handed to `after`, run by the test when it chooses.
    var timers: [(delay: Duration, work: () async -> Void)] = []

    /// Runs the timers as they come due until this much time has passed or none is left.
    func pass(_ time: Duration) async {
        var left = time
        while left > .zero, !timers.isEmpty {
            let timer = timers.removeFirst()
            left -= timer.delay
            await timer.work()
        }
    }

    /// A model reading and writing this fake, refreshed once like at launch.
    func makeModel() -> PunktoModel {
        let fake = self
        var environment = PunktoModel.Environment(
            hidingIsAvailable: { fake.method == .native ? fake.appListAccess : fake.available },
            thawIsRunning: { fake.thawRunning },
            hide: {
                fake.hides.append($0)
                fake.calls.append("hide \($0.sorted())")
                fake.lastHideFailed = fake.hidingFails
                if !fake.hidingFails { fake.needsAccessibilityReapply = false }
                return !fake.hidingFails
            },
            rememberOrder: { fake.calls.append("remember") },
            restoreOrder: { _ in },
            apps: {
                fake.appListReads += 1
                return fake.apps
            },
            listIsNarrowed: { fake.narrowed },
            narrowList: {
                fake.narrowRequests += 1
                fake.narrowed = true
            },
            loadHidden: { fake.saved },
            saveHidden: { fake.saved = $0 },
            hidingMethod: { fake.method },
            setHidingMethod: { fake.method = $0 },
            iconStyle: { fake.iconStyle },
            setIconStyle: { fake.iconStyle = $0 },
            loadHiddenOrder: { fake.hiddenOrder },
            hasAccessibility: { fake.accessibility },
            requestAccessibility: { fake.accessibilityRequests += 1 },
            accessibilityWasAsked: { fake.accessibilityAsked },
            hasCustomIcon: { fake.hasCustomIcon },
            chooseIcon: {
                fake.iconChoices += 1
                fake.hasCustomIcon = fake.picksAnImage
                return fake.picksAnImage
            },
            requestAppListAccess: { fake.appListAccess = true },
            launchesAtLogin: { fake.loginItem },
            setLaunchesAtLogin: { fake.loginItem = $0 },
            loadRehideSeconds: { fake.rehideSeconds },
            saveRehideSeconds: { fake.rehideSeconds = $0 },
            after: { fake.timers.append(($0, $1)) }
        )
        addOptionalFields(to: &environment)
        let model = PunktoModel(environment: environment)
        model.refresh()
        return model
    }

    /// The fields the environment gives a default to, and the restore, which records what it puts back.
    private func addOptionalFields(to environment: inout PunktoModel.Environment) {
        let fake = self
        environment.restoreOrder = {
            fake.calls.append("restore")
            fake.restored.append($0)
        }
        environment.finishHiding = { fake.calls.append("finish") }
        environment.menuBarIsInUse = { fake.menuBarInUse }
        environment.showsBar = { fake.showsBar }
        environment.setShowsBar = { fake.showsBar = $0 }
        environment.checksForUpdates = { fake.checksForUpdates }
        environment.setChecksForUpdates = { fake.checksForUpdates = $0 }
        environment.saveOrder = {
            fake.orders.append(($0, $1))
            fake.moved = $2
            fake.hiddenOrder = $1
        }
        environment.hidingFailed = { fake.lastHideFailed }
        environment.runsOutsideApplications = { fake.runsOutsideApplications }
        environment.hidesOverrideIndicator = { fake.hidesOverrideIndicator }
        environment.setHidesOverrideIndicator = {
            guard fake.picksIndicatorFile else { return false }
            fake.hidesOverrideIndicator = $0
            await fake.whileRecordingIndicator?()
            return true
        }
        environment.movedOverrideIndicator = { fake.movedOverrideIndicator }
        environment.setMovedOverrideIndicator = { fake.movedOverrideIndicator = $0 }
        environment.needsAccessibilityReapply = { fake.needsAccessibilityReapply }
        environment.scanForNewItems = { fake.discoveryScans += 1 }
        environment.canReorder = { fake.orderFileReadable }
        environment.accessibilityIsLimited = { fake.accessibilityLimited }
    }
}

extension HideableApp {
    static let exampleA = HideableApp(bundleID: "com.example.a", name: "A")
}
