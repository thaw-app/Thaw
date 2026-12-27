//
//  PunktoAppDelegate.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import PlatformRuntimeKit
import PunktoEngine

final class PunktoAppDelegate: NSObject, NSApplicationDelegate {
    private var model: PunktoModel?
    private var orderKeeper: PunktoOrderKeeper?
    private var statusItem: StatusItemController?
    private var itemLinks: PunktoItemLinkHandler?
    private var earlyItemRequests: [PunktoItemRequest] = []
    /// Set only while the `UseOrderEngine` flag is on. Everything the engine does goes through it.
    private var engineHost: PunktoEngineHost?
    private var clockBridge: PunktoClockBridge?
    private var clockBridgeFollower: Task<Void, Never>?
    private var overrideIndicator: PunktoOverrideIndicator?
    private let updates = PunktoUpdates()
    private var observers: [NSObjectProtocol] = []
    private var terminationSignal: DispatchSourceSignal?
    /// How long the shown apps get to settle on the bar before the engine stops.
    private static let settleBeforeStop = Duration.seconds(1)

    /// Unit tests and Xcode Previews both run inside this app. They bring their own models and
    /// must not touch the menu bar.
    private static var isHostingTool: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
            || environment["XCODE_RUNNING_FOR_PLAYGROUNDS"] == "1"
            || environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
    }

    func applicationDidFinishLaunching(_: Notification) {
        guard !Self.isHostingTool, PunktoSingleInstance.enforce() else { return }
        PunktoAccessibility.prepare()
        if !PunktoAccessibility.isGranted, !PunktoAccessibility.wasAsked() {
            PunktoAccessibility.request { [weak self] in self?.accessibilityGranted() }
        }
        let orderKeeper = PunktoOrderKeeper()
        orderKeeper.systemRows = PunktoInventory.systemRowsByTableKey
        let usesEngine = PunktoSettings.usesOrderEngine(in: .standard)
        let hider = PunktoHider()
        let nativeHider = PunktoNativeHider()
        let model = PunktoModel(environment: .live(orderKeeper: orderKeeper, hider: hider, nativeHider: nativeHider, usesOrderEngine: usesEngine))
        model.refresh()
        self.model = model
        startClockBridge(hider: hider, model: model)
        let badges = PunktoHiddenAppBadges { [weak model] in model?.badgedApps ?? [] }
        let statusItem = StatusItemController(model: model, badges: badges)
        let opener = PunktoItemOpener(environment: .live(full: hider, native: nativeHider))
        statusItem.bar = Self.makeBar(hider: hider, opener: opener, badges: badges, itemWindow: { [weak statusItem] in statusItem?.itemWindow })
        let itemLinks = PunktoItemLinkHandler(environment: .init(
            entries: { [weak model] in model?.canToggle == true ? Self.barEntries(hider: hider) : [] },
            isHiding: { [weak model] in model?.isHidingSomething == true },
            hasRead: { PunktoSettings.hidingMethod(in: .standard) == .native || !hider.sectionContext.items.isEmpty },
            open: { await opener.open($0, secondary: $1) },
            look: { await hider.lookAfterBarOpens() }
        ))
        hider.sectionContext.didRead = { [weak itemLinks] in itemLinks?.noteChange() }
        self.itemLinks = itemLinks
        // A link that launched Punkto arrives before this point.
        for request in earlyItemRequests {
            itemLinks.handle(request)
        }
        earlyItemRequests = []
        orderKeeper.nudge = { [weak statusItem] in await statusItem?.nudgeMenuBar() }
        if usesEngine, let own = Bundle.main.bundleIdentifier {
            let host = PunktoEngineHost(hider: hider, defaults: .standard, ownBundleID: own)
            host.controlItemWindows = { [weak statusItem] in statusItem?.controlItemWindows ?? (nil, nil) }
            host.mayStart = { [weak model] in model?.status != .thawIsRunning }
            host.nudgeMenuBar = { [weak statusItem] in await statusItem?.nudgeMenuBar() }
            host.install(on: hider)
            statusItem.onControlItemWindowsChange = { [weak host] in host?.startIfReady() }
            host.startIfReady()
            engineHost = host
        }
        self.statusItem = statusItem
        self.orderKeeper = orderKeeper
        startOverrideIndicator()
        observeThaw()
        observePanel()
        PunktoRequests.handle { [weak self] in self?.perform($0) }
        quitOnTerminationSignal()
        updates.start()
    }

    /// Access granted in System Settings takes effect without a relaunch.
    func applicationDidBecomeActive(_: Notification) {
        model?.refresh(.activation)
        engineHost?.startIfReady()
        clockBridge?.synchronize()
    }

    /// The engine and the Clock bridge wait for Accessibility too, so the grant starts them as well.
    private func accessibilityGranted() {
        model?.refresh()
        PunktoSignal.accessibilityGranted.post()
        engineHost?.startIfReady()
        clockBridge?.synchronize()
    }

    /// A punkto:// link or a Shortcuts action.
    private func perform(_ request: PunktoRequest) {
        PunktoModel.log.info("request: \(request.rawValue, privacy: .public)")
        switch request {
        case .toggle, .show, .hide: model?.handle(request)
        case .bar: statusItem?.toggleBar()
        case .panel: statusItem?.showPanel()
        }
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        statusItem?.reopened()
        return false
    }

    func application(_: NSApplication, open urls: [URL]) {
        for url in urls {
            if let request = PunktoRequest(url: url) {
                PunktoRequests.send(request)
            } else if let request = PunktoItemRequest(url: url) {
                if let itemLinks {
                    itemLinks.handle(request)
                } else {
                    earlyItemRequests.append(request)
                }
            } else {
                PunktoModel.log.warning("no such request: \(url.absoluteString, privacy: .public)")
            }
        }
    }

    /// Quitting shows every hidden app, so it waits for them to be back, and a moment more to put
    /// them in their places.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let released = model?.release() ?? false
        let quit = PunktoLifecycle.quit(hasEngine: engineHost != nil, released: released)
        guard quit != .now else { return .terminateNow }
        Task {
            await finishQuitting(quit)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Showing the apps reads the bar first, so it would still be under way. With the engine, it
    /// kept the order while the apps were hidden, so it only needs to stop after they settle.
    private func finishQuitting(_ quit: PunktoLifecycle.Quit) async {
        switch quit {
        case .now:
            break
        case .afterRestoringOrder:
            await model?.finishReleasing()
            if let orderKeeper, orderKeeper.canRestore {
                await orderKeeper.restoreAfterSettling(showingAll: true)
            }
        case let .afterStoppingEngine(waitForApps):
            if waitForApps {
                await model?.finishReleasing()
                try? await Task.sleep(for: Self.settleBeforeStop)
            }
            await engineHost?.stop()
        }
    }

    func applicationWillTerminate(_: Notification) {
        // Leave every item on the bar once Punkto is gone.
        model?.release()
        statusItem?.tearDown()
    }

    /// The panel runs in its own process and reports what the user chose.
    private func observePanel() {
        observePanelPin()
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: PunktoSignal.choicesChanged.name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.statusItem?.panelFinishedPickingFile()
                // A setting or a grant changed. Pick up the grants before refreshing.
                MenuBarLayoutTableAccess.shared.activateIfNeeded()
                PunktoNativeHider.appListAccess.activateIfNeeded()
                self?.model?.refresh(.settings)
                self?.updates.settingChanged()
                self?.overrideIndicator?.followSetting()
                self?.itemLinks?.noteChange()
            }
        })
        observers.append(center.addObserver(forName: PunktoSignal.hiddenChanged.name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.statusItem?.panelFinishedPickingFile()
                self?.model?.choicesChanged()
                self?.itemLinks?.noteChange()
            }
        })
        observers.append(center.addObserver(forName: PunktoSignal.orderChanged.name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.panelOrderChanged()
                self?.itemLinks?.noteChange()
            }
        })
        observers.append(center.addObserver(forName: PunktoSignal.requestAccessibility.name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                PunktoAccessibility.request { self?.accessibilityGranted() }
            }
        })
        observers.append(center.addObserver(forName: PunktoSignal.pickingFile.name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.statusItem?.panelStartedPickingFile()
            }
        })
        observers.append(center.addObserver(forName: PunktoSignal.pickedFile.name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.statusItem?.panelFinishedPickingFile()
            }
        })
        observers.append(center.addObserver(forName: PunktoSignal.checkForUpdates.name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updates.checkNow()
            }
        })
    }

    /// The panel saved a new order. Both consumers place only the items a fresh read finds on the bar.
    private func panelOrderChanged() {
        let visible = PunktoSettings.visibleOrder(in: .standard)
        let hidden = PunktoSettings.hiddenOrder(in: .standard)
        switch PunktoLifecycle.panelOrder(status: model?.status, hasOrderKeeper: orderKeeper != nil, hasEngine: engineHost != nil) {
        case .ignore:
            break
        case .engine:
            engineHost?.applyPanelOrder(visible: visible, hidden: hidden, moved: PunktoSettings.movedRows(in: .standard))
        case .orderKeeper:
            guard let orderKeeper else { return }
            Task { await orderKeeper.arrange(visible: visible, hidden: hidden) }
        }
    }

    /// SIGTERM quits the normal way, so hidden apps come back in their places. The panel's Quit
    /// sends it, and so does `kill`, which would otherwise end Punkto with apps still hidden.
    private func quitOnTerminationSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            // Not from this queue block: terminating waits for the restore to reply, which runs on the
            // main queue, and a nested wait can't run a queue block while this one is still going.
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    NSApp.terminate(nil)
                }
            }
        }
        source.resume()
        terminationSignal = source
    }

    /// Thaw starting or quitting changes whether Punkto may hide.
    private func observeThaw() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard let bundleID = app?.bundleIdentifier, PunktoSettings.thawBundleIDs.contains(bundleID) else { return }
                MainActor.assumeIsolated {
                    self?.thawChanged()
                }
            }
            observers.append(observer)
        }
    }

    private func thawChanged() {
        model?.refresh()
        switch PunktoLifecycle.thawChange(hasEngine: engineHost != nil, status: model?.status, engineStarted: engineHost?.started == true) {
        case .nothing: break
        case .relaunchWithoutEngine: relaunch()
        case .startEngineIfReady: engineHost?.startIfReady()
        }
    }

    /// The order engine can't pause, so with Thaw now running Punkto starts again without it.
    private func relaunch() {
        let reopen = Process()
        reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Waits for this process to exit; the bundle path arrives as $0, so it needs no quoting.
        reopen.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        do {
            try reopen.run()
        } catch {
            PunktoModel.log.error("couldn't relaunch without the order engine: \(error.localizedDescription, privacy: .public)")
            return
        }
        NSApp.terminate(nil)
    }
}

extension PunktoAppDelegate {
    /// The panel's pin keeps it open through the end of the menu bar item's session.
    private func observePanelPin() {
        for (signal, isPinned) in [(PunktoSignal.pinned, true), (.unpinned, false)] {
            observers.append(DistributedNotificationCenter.default().addObserver(forName: signal.name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.statusItem?.panelPinned(isPinned)
                }
            })
        }
    }

    /// The bar opens items through the same hiders the model hides with, and lists what Full last read.
    private static func makeBar(
        hider: PunktoHider,
        opener: PunktoItemOpener,
        badges: PunktoHiddenAppBadges,
        itemWindow: @escaping () -> NSWindow?
    ) -> PunktoBar {
        let host = PunktoBarHost(
            entries: { barEntries(hider: hider) },
            opener: opener,
            itemWindow: itemWindow,
            lookAfterOpening: { await hider.lookAfterBarOpens() },
            badge: { badges.label(forBundleID: $0) }
        )
        return PunktoBar(host: host)
    }

    /// What the Punkto Bar lists, which the item links answer with too.
    private static func barEntries(hider: PunktoHider) -> [PunktoHiddenItem] {
        let read = hider.sectionContext.items
        return PunktoHiddenItems.entries(
            method: PunktoSettings.hidingMethod(in: .standard),
            hidden: PunktoSettings.hidden(in: .standard),
            order: PunktoSettings.hiddenOrder(in: .standard),
            items: read.isEmpty ? nil : read,
            isRunning: { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty },
            name: { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first?.localizedName },
            bundleID: PunktoInventory.choiceID(of:)
        )
    }
}

extension PunktoAppDelegate {
    /// Accessibility isn't observable, so its grant synchronizes the bridge directly.
    private func startClockBridge(hider: PunktoHider, model: PunktoModel) {
        let bridge = PunktoClockBridge(
            restriction: .of(hider.sectionController),
            items: { hider.sectionContext.items },
            isAllowed: { [weak model] in model.map(Self.bridgesClock) ?? false }
        )
        clockBridge = bridge
        clockBridgeFollower = Task { [weak bridge, weak model] in
            guard let model else { return }
            for await _ in Observations({ Self.bridgesClock(model) }) {
                bridge?.synchronize()
            }
        }
    }

    static func bridgesClock(_ model: PunktoModel) -> Bool {
        model.hidingMethod == .full && model.status != .thawIsRunning && PunktoAccessibility.isGranted
    }
}

extension PunktoAppDelegate {
    private func startOverrideIndicator() {
        let indicator = PunktoOverrideIndicator(defaults: .standard, file: .overrideIndicatorSwitches) { [weak self] in self?.model?.refresh() }
        indicator.followSetting()
        overrideIndicator = indicator
    }
}
