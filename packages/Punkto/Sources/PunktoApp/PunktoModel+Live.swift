//
//  PunktoModel+Live.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import PlatformRuntimeKit
import PunktoEngine
import ServiceManagement

/// The model's inputs on a real Mac. The menu bar process hides; the panel process only chooses,
/// and tells the menu bar process what it chose.
extension PunktoModel.Environment {
    /// The menu bar process. With `usesOrderEngine` the engine keeps the order, so the keeper's remember
    /// and restore aren't wired. The hiders come in so the Punkto Bar opens items through the same ones.
    static func live(
        orderKeeper: PunktoOrderKeeper,
        defaults: UserDefaults = .standard,
        hider full: PunktoHider = PunktoHider(),
        nativeHider native: PunktoNativeHider = PunktoNativeHider(),
        usesOrderEngine: Bool = false
    ) -> PunktoModel.Environment {
        // Restores access to the files the user picked on an earlier launch.
        MenuBarLayoutTableAccess.shared.activateIfNeeded()
        PunktoNativeHider.appListAccess.activateIfNeeded()
        PunktoSettings.prepareLaunch(
            in: defaults,
            thaw: UserDefaults(suiteName: PunktoSettings.thawSuiteName(forOwnBundleID: Bundle.main.bundleIdentifier))
        )
        // A failure from an earlier run says nothing about this one.
        defaults.removeObject(forKey: PunktoSettings.hidingFailedKey)
        native.didWrite = { succeeded in
            defaults.set(!succeeded, forKey: PunktoSettings.hidingFailedKey)
        }
        var environment = shared(defaults: defaults)
        environment.hidingIsAvailable = {
            PunktoSettings.hidingMethod(in: defaults) == .native ? native.isAvailable : full.isAvailable
        }
        environment.needsAccessibilityReapply = { full.needsAccessibilityReapply }
        environment.scanForNewItems = { full.reapply() }
        environment.hide = makeHideAction(defaults: defaults, full: full, native: native)
        environment.finishHiding = { await full.finishApplying() }
        environment.menuBarIsInUse = {
            // Every look runs the menu check, so it knows the windows from before a menu opens.
            // The pointer is read after it, since the check can take a moment.
            let menuIsOpen = await full.sectionContext.isAnyMenuBarItemMenuOpen()
            return menuIsOpen || PunktoDragWatch.pointerIsInMenuBar(below: PunktoDragWatch.hoverBand)
        }
        guard !usesOrderEngine else { return environment }
        environment.rememberOrder = {
            orderKeeper.remember(chosen: PunktoSettings.hidden(in: defaults), order: PunktoSettings.hiddenOrder(in: defaults))
        }
        environment.restoreOrder = { orderKeeper.restoreSoon(showing: $0, chosen: PunktoSettings.hidden(in: defaults)) }
        orderKeeper.standsAside = environment.thawIsRunning
        return environment
    }

    private static func makeHideAction(
        defaults: UserDefaults,
        full: PunktoHider,
        native: PunktoNativeHider
    ) -> (Set<String>) -> Bool {
        // The methods that may still have apps hidden, so a switch releases what the other one hid,
        // and keeps trying until that works.
        var inUse: Set<PunktoHidingMethod> = []
        return { bundleIDs in
            let method = PunktoSettings.hidingMethod(in: defaults)
            @MainActor func hide(_ apps: Set<String>, with method: PunktoHidingMethod) -> Bool {
                switch method {
                case .full:
                    // Without full Accessibility the runtime can refuse the change; with it, the kit keeps reapplying.
                    return full.apply(hiding: apps)
                case .native:
                    // Native switches apps off, and Apple's own items are no app's.
                    return native.apply(hiding: apps.filter { !$0.hasPrefix(PunktoInventory.systemPrefix) })
                }
            }
            var reached = true
            for previous in inUse.subtracting([method]) {
                if hide([], with: previous) {
                    inUse.remove(previous)
                } else {
                    reached = false
                }
            }
            inUse.insert(method)
            reached = hide(bundleIDs, with: method) && reached
            defaults.set(!reached, forKey: PunktoSettings.hidingFailedKey)
            return reached
        }
    }

    /// The panel process: saving a choice signals the menu bar process, which does the hiding.
    static func panel(defaults: UserDefaults = .standard) -> PunktoModel.Environment {
        MenuBarLayoutTableAccess.shared.activateIfNeeded()
        var environment = shared(defaults: defaults)
        environment.saveHidden = { hidden in
            PunktoSettings.save(hidden, in: defaults)
            PunktoSignal.hiddenChanged.post()
        }
        environment.narrowList = {
            PunktoPanelProcess.pickFile { MenuBarLayoutTableAccess.shared.requestAccessViaOpenPanel() }
            // The menu bar process needs the new grant to keep the order.
            PunktoSignal.choicesChanged.post()
        }
        environment.setHidingMethod = { method in
            defaults.set(method.rawValue, forKey: PunktoSettings.hidingMethodKey)
            PunktoSignal.choicesChanged.post()
        }
        environment.setChecksForUpdates = { isOn in
            defaults.set(isOn, forKey: PunktoUpdates.checksAutomaticallyKey)
            // The menu bar process runs the updater, which schedules by the new setting.
            PunktoSignal.choicesChanged.post()
        }
        environment.setHidesOverrideIndicator = { await chooseOverrideIndicator($0, in: defaults) }
        environment.chooseIcon = {
            var saved = false
            PunktoPanelProcess.pickFile { saved = PunktoCustomIcon.choose() }
            if saved { PunktoSignal.choicesChanged.post() }
            return saved
        }
        // The menu bar process asks, because this one closes when the prompt takes the focus.
        environment.requestAccessibility = { PunktoSignal.requestAccessibility.post() }
        environment.saveOrder = { visible, hidden, moved in
            defaults.set(visible, forKey: PunktoSettings.visibleOrderKey)
            defaults.set(hidden, forKey: PunktoSettings.hiddenOrderKey)
            defaults.set(moved, forKey: PunktoSettings.movedRowsKey)
            PunktoSignal.orderChanged.post()
        }
        environment.setShowsBar = { isOn in
            defaults.set(isOn, forKey: PunktoSettings.showsBarKey)
            PunktoSignal.choicesChanged.post()
        }
        environment.setIconStyle = { style in
            defaults.set(style.rawValue, forKey: PunktoSettings.iconStyleKey)
            PunktoSignal.choicesChanged.post()
        }
        environment.requestAppListAccess = {
            PunktoPanelProcess.pickFile { PunktoNativeHider.appListAccess.requestAccessViaOpenPanel() }
            PunktoSignal.choicesChanged.post()
        }
        return environment
    }

    static var isThawRunning: Bool {
        PunktoSettings.thawBundleIDs.contains { bundleID in
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains { !$0.isTerminated }
        }
    }

    private static func shared(defaults: UserDefaults) -> PunktoModel.Environment {
        var environment = PunktoModel.Environment(
            hidingIsAvailable: {
                PunktoSettings.hidingMethod(in: defaults) == .native
                    ? PunktoNativeHider.appListAccess.hasAccess
                    : RuntimeSessionController.isAvailable
            },
            thawIsRunning: { isThawRunning },
            hide: { _ in true },
            rememberOrder: {},
            restoreOrder: { _ in },
            apps: { await PunktoInventory.current(chosen: PunktoSettings.hidden(in: defaults)) },
            listIsNarrowed: { PunktoInventory.listIsNarrowed },
            narrowList: { MenuBarLayoutTableAccess.shared.requestAccessViaOpenPanel() },
            loadHidden: { PunktoSettings.hidden(in: defaults) },
            saveHidden: { PunktoSettings.save($0, in: defaults) },
            hidingMethod: { PunktoSettings.hidingMethod(in: defaults) },
            setHidingMethod: { defaults.set($0.rawValue, forKey: PunktoSettings.hidingMethodKey) },
            iconStyle: { PunktoSettings.iconStyle(in: defaults) },
            setIconStyle: { defaults.set($0.rawValue, forKey: PunktoSettings.iconStyleKey) },
            loadHiddenOrder: { PunktoSettings.hiddenOrder(in: defaults) },
            hasAccessibility: { PunktoAccessibility.isGranted },
            accessibilityWasAsked: { PunktoAccessibility.wasAsked(in: defaults) },
            hasCustomIcon: { PunktoCustomIcon.exists },
            chooseIcon: { PunktoCustomIcon.choose() },
            requestAppListAccess: { PunktoNativeHider.appListAccess.requestAccessViaOpenPanel() },
            launchesAtLogin: { SMAppService.mainApp.status == .enabled },
            setLaunchesAtLogin: PunktoModel.setLoginItem,
            checksForUpdates: { PunktoUpdates.checksAutomatically(in: defaults) },
            loadRehideSeconds: { PunktoSettings.rehideSeconds(in: defaults) },
            saveRehideSeconds: { defaults.set($0, forKey: PunktoSettings.rehideKey) },
            after: { delay, work in
                Task {
                    try? await Task.sleep(for: delay)
                    await work()
                }
            }
        )
        environment.hidingFailed = { PunktoSettings.hidingFailed(in: defaults) }
        environment.showsBar = { PunktoSettings.showsBar(in: defaults) }
        environment.setShowsBar = { defaults.set($0, forKey: PunktoSettings.showsBarKey) }
        environment.runsOutsideApplications = { PunktoModel.isOutsideApplications(Bundle.main.bundleURL) }
        environment.hidesOverrideIndicator = { PunktoOverrideIndicator.isOn(in: defaults) }
        environment.movedOverrideIndicator = { defaults.bool(forKey: PunktoSettings.movedOverrideIndicatorKey) }
        environment.setMovedOverrideIndicator = { defaults.set($0, forKey: PunktoSettings.movedOverrideIndicatorKey) }
        environment.canReorder = { RuntimePositionStoreAdapter().positionsDomainIsAccessible() }
        environment.accessibilityIsLimited = { PunktoAccessibility.isLimited }
        return environment
    }
}

extension PunktoModel {
    /// Registers or unregisters Punkto as a login item.
    static func setLoginItem(_ isOn: Bool) {
        do {
            if isOn {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            log.error("launch at login: \(error.localizedDescription, privacy: .public)")
        }
    }
}
