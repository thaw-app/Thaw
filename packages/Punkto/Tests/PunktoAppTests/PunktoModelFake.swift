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
    var available = true
    var thawRunning = false
    var narrowed = false
    var narrowRequests = 0
    var loginItem = false
    var apps = [HideableApp(bundleID: "com.example.a", name: "A"), HideableApp(bundleID: "com.example.b", name: "B")]
    var appListReads = 0
    var method = PunktoHidingMethod.full
    var iconStyle = PunktoIconStyle.dot
    var hasCustomIcon = false
    var accessibility = true
    var accessibilityRequests = 0
    var accessibilityAsked = false
    var picksAnImage = true
    var iconChoices = 0
    var hiddenOrder: [String] = []
    /// The visible and hidden orders each save sent out.
    var orders: [(visible: [String], hidden: [String])] = []
    /// Whether Native may hide; Full follows `available`.
    var appListAccess = false
    var rehideSeconds = 0
    /// Work handed to `after`, run by the test when it chooses.
    var timers: [(delay: Duration, work: () -> Void)] = []

    /// A model reading and writing this fake, refreshed once like at launch.
    func makeModel() -> PunktoModel {
        let fake = self
        let model = PunktoModel(environment: .init(
            hidingIsAvailable: { fake.method == .native ? fake.appListAccess : fake.available },
            thawIsRunning: { fake.thawRunning },
            hide: {
                fake.hides.append($0)
                fake.calls.append("hide \($0.sorted())")
            },
            rememberOrder: { fake.calls.append("remember") },
            restoreOrder: { fake.calls.append("restore") },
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
            saveOrder: {
                fake.orders.append(($0, $1))
                fake.hiddenOrder = $1
            },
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
        ))
        model.refresh()
        return model
    }
}

extension HideableApp {
    static let exampleA = HideableApp(bundleID: "com.example.a", name: "A")
}
