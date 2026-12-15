//
//  AppState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import AsyncAlgorithms
import Combine
import MenuBarModel
import Observation
import PlatformRuntimeKit
import SwiftUI
import ThawCapture
import ThawUI

/// AppDelegate creates the single environment object owning long-lived subsystems; allocation is safe before permissions are granted.
/// Subsystems start at most once through bootstrapTask, whose setup order follows dependencies.
@MainActor
@Observable
final class AppState {
    // MARK: - Owned subsystems

    // Core models. Independent of the menu bar stack and of one another.

    /// The user's preferences, backed by UserDefaults. Almost everything
    /// downstream reads it, which is why it is brought up first.
    let settings = AppSettings()

    /// Polls permissions from creation until bootstrap; post-launch revocation takes effect on the next run.
    let permissions = AppPermissions()

    /// Observers publish cross-window navigation and visibility here for the settings UI.
    let navigationState = AppNavigationState()

    /// Named snapshots of the user's settings on disk. Touches only files, so
    /// it neither needs nor supplies anything the menu bar stack depends on.
    let profileManager = ProfileManager()

    /// Whether profiles are on. Held here so the menus and the Profiles pane observe one switch.
    let profilesFeature = ProfilesFeature()

    // Menu bar stack. Set up in dependency order; see bootstrapTask.

    /// Whether the bar is settling or was disturbed recently, shared by the menu bar and item managers.
    let barSettling: BarSettling
    /// Reports wakes, display invalidations and reveals to barSettling.
    private let barSettlingObservers: BarSettlingObservers

    /// The sections, their control items, and the show/hide state machine.
    let menuBarManager: MenuBarManager

    /// The displays where macOS's own overflow arrow is showing, for Settings.
    let nativeOverflowPresence = NativeOverflowPresence()

    /// Shared by the menu bar manager, which acts on a display move, and the
    /// event taps, which ask for a check.
    private let activeDisplayWatcher = ActiveMenuBarDisplayWatcher()

    /// Settles screen-parameter changes into one numbered snapshot.
    let displayEnvironment = DisplayEnvironment()

    /// Space switches and Space list changes as soon as the window server reports them.
    let spaceChanges = SpaceChanges()

    /// The current Space list, re-read when a Space is created or deleted.
    let spaceDirectory = SpaceDirectory()

    /// The Spaces page's choices, sent to the menu bar agent again after it forgets them.
    let spaceMenuBarKeeper = SpaceMenuBarKeeper()

    /// The optional menu bar item that names the active Space.
    @ObservationIgnored lazy var spaceIndicator = SpaceIndicator(launcher: menuBarManager.systemExtraTakeover.launcher)

    /// Runs the settle a display change owes, and the image cleanup after a removal, once per settled generation.
    @ObservationIgnored lazy var displayChangeCoordinator = DisplayChangeCoordinator(
        environment: displayEnvironment,
        effects: MenuBarDisplayChangeEffects(itemManager: itemManager, repairs: itemManager.repairs, imageCache: imageCache, displaySettings: settings.displaySettings, profiles: profileManager, presentationMonitor: presentationMonitor, menuBarManager: menuBarManager)
    )

    /// Paints tint, border, shadow and shape over the system menu bar.
    let appearanceManager = MenuBarAppearanceManager()

    /// Changes system spacing and relaunches affected apps only on user slider input, never during bootstrap.
    let spacingManager = MenuBarItemSpacingManager()

    /// The item inventory, what sits in the menu bar, where, and the moves
    /// that put it there. Everything below queries it.
    let itemManager: MenuBarItemManager

    /// Rendered pictures of the items, shared by the layout editor and the
    /// Thaw bar. Fed from itemManager, so it is set up after it.
    let imageCache = MenuBarItemImageCache()

    /// Reveals concealed items temporarily when their icon changes.
    let alertRevealWatcher = MenuBarItemAlertRevealWatcher()
    /// Dock badges of hidden apps, for the Thaw icon, the Thaw Bar and the right-click pane.
    let hiddenAppBadges = HiddenAppBadges()
    let presentationMonitor = PresentationMonitor()

    /// Owner of the user's menu bar spacer items.
    let spacerManager = MenuBarSpacerManager()
    let screenCorners = ScreenCorners()
    let itemHints = ItemHints()
    let groupFolders = GroupFolders()

    /// Owner of user-authored menu bar item groups.
    let itemGroupManager = MenuBarItemGroupManager()

    /// Saves layout changes into the active profile when it keeps them.
    @ObservationIgnored private(set) lazy var profileLayoutKeeper = ProfileLayoutKeeper(profileManager: profileManager, itemManager: itemManager, groupManager: itemGroupManager)

    /// Transient, user-facing explanations for refused layout actions.
    let layoutFeedback = LayoutBarFeedbackCenter()

    /// One undo history for layout edits, whichever window or tile made them.
    let layoutUndo = UndoManager()

    // System services.

    /// Keyboard and pointer taps: hotkeys, plus the drag tracking mirrored
    /// into isDraggingMenuBarItem.
    let hidEventManager = HIDEventManager()

    /// Sparkle wrapper. Stays idle until the user consents, so setting it up
    /// does not by itself reach the network.
    let updatesManager = UpdatesManager()

    /// Delivers the app's user notifications and owns their categories and
    /// actions.
    let userNotificationManager = UserNotificationManager()

    /// Receives Control Center commands through Darwin notifications; see ControlCommandObserver for why commands avoid App Groups.
    let controlCommandObserver = ControlCommandObserver()

    /// Publishes Control Center state through the shared App Group; commands return through Darwin notifications.
    let controlStatePublisher = ControlStatePublisher()

    /// The floating Swap bar: swap the shown and hidden groups, switch
    /// profiles, and reach the section and zen toggles without the menu.
    let swapBarManager = SwapBarManager()

    /// Reads the camera and microphone for Zen Mode, using only public CoreAudio and CoreMediaIO state.
    let recordingWatchManager = RecordingWatchManager()

    /// Launches the modules shipped with Thaw or installed beside it.
    let moduleHost = ModuleHost(environment: .live())

    let applicationMenuCover = ApplicationMenuCover()

    /// Settings in a process of its own, unless SettingsInOwnProcess is turned off.
    @ObservationIgnored
    private(set) lazy var settingsProcessHost = SettingsProcessHost(app: settingsProcessAppSide())

    /// Diagnostic logger for the app state.
    let diagLog = DiagLog(category: "AppState")

    // MARK: - Published state

    /// observeActiveSpace() compensates for under-reported system space changes. The settings process sets it to the app's.
    var activeSpace = SpaceInfo.activeSpace()

    /// Mirror of the event layer's drag flag, so views can watch a drag
    /// without subscribing to HIDEventManager themselves.
    private(set) var isDraggingMenuBarItem = false

    /// Consent sheet is only for users who completed onboarding without answering the update question.
    var isUpdateConsentPresented = false

    /// Consumed by the permissions window to replay the tour once, regardless of stored flags.
    var replayRequested = false

    /// The version an available update installs, while its notes are open in
    /// What's New. Sparkle's own release notes are off, so this is where the
    /// update's notes are read before installing.
    var pendingUpdateVersion: String?

    // MARK: - Window bookkeeping

    /// Track open windows to prevent duplicates
    private var openWindows = Set<ThawWindowIdentifier>()

    /// Whether any Thaw window is open.
    var hasOpenWindow: Bool {
        !openWindows.isEmpty
    }

    /// Live windows keyed by scene identifier.
    /// - Note: onWindowChange supplies these because unreliable NSApp.windows KVO would leave openWindows stuck after closing.
    private var trackedWindows = [ThawWindowIdentifier: NSWindow]()

    /// Per-window visibility observers, keyed by identifier.
    private var windowVisibilityCancellables = [ThawWindowIdentifier: AnyCancellable]()

    /// Fresh EnvironmentValues have inert window actions; scenes register live actions without eagerly creating windows.
    private var openWindowAction: OpenWindowAction?
    private var dismissWindowAction: DismissWindowAction?
    private var pendingOpenWindows = Set<ThawWindowIdentifier>()

    // MARK: - Private state

    /// Holds the subscriptions made by installObservers(). Emptied before
    /// they are remade, so the observers can never end up doubled.
    private var cancellables = Set<AnyCancellable>()

    /// Watches navigationState's observable focus and Settings visibility.
    private var navigationStateObservationTask: Task<Void, Never>?

    /// Prevent repeated restart attempts.
    private var isRestarting = false

    init() {
        let settling = BarSettling()
        barSettling = settling
        barSettlingObservers = BarSettlingObservers(settling: settling)
        menuBarManager = MenuBarManager(barSettling: settling)
        itemManager = MenuBarItemManager(barSettling: settling)
    }

    // MARK: - Bootstrap

    /// Callers await the same lazy task so bootstrap runs once.
    /// Keep dependency order: each setup assumes preceding subsystems are live.
    @ObservationIgnored
    private lazy var bootstrapTask = Task { @MainActor [self] in
        ToolsSettings.startDiagnosticLogging()

        diagLog.debug("bootstrap: starting AppState setup sequence")

        // Choose helper capture routing once, before any subsystem captures a frame.
        ScreenCapture.routesThroughCaptureService = Defaults.bool(forKey: .captureViaXPCService) && !CapturePeerSigning.enforcementIsOff
        permissions.stopAllChecks()
        diagLog.debug("bootstrap: permissions state = \(String(describing: self.permissions.permissionsState)), accessibility = \(self.permissions.accessibility.hasPermission), screenRecording = \(self.permissions.screenRecording.hasPermission)")

        displayEnvironment.start()
        spaceChanges.start(feed: SpaceChanges.liveFeed())
        spaceDirectory.start(changes: spaceChanges)
        spaceMenuBarKeeper.start(directory: spaceDirectory, agentRestarts: SpaceMenuBarKeeper.liveAgentRestarts())
        settings.performSetup(with: self)
        menuBarManager.performSetup(with: self, activeDisplayWatcher: activeDisplayWatcher, displays: displayEnvironment)
        spaceIndicator.start(settings: settings.spaces, changes: spaceChanges, directory: spaceDirectory)
        barSettlingObservers.observe(revealedSections: menuBarManager.revealedSectionChanges)
        // A refused preferences watcher stays stopped; recreate it after either a table-file grant or Full Disk Access.
        permissions.onPermissionTransition = { [weak self] permission, granted in
            guard let self, granted, permission === permissions.fullDiskAccess else { return }
            (menuBarManager.sectionController as? RuntimeSectionController)?.restartPreferencesWatcher()
        }
        diagLog.debug("bootstrap: settings and menuBarManager setup complete")

        appearanceManager.performSetup(with: self, displayInvalidations: displayEnvironment.invalidations.merge(with: settings.appearance.lookDisplaysChanged), displaySettlements: displayEnvironment.settlements)
        hidEventManager.performSetup(with: self, activeDisplayWatcher: activeDisplayWatcher)
        diagLog.debug("bootstrap: starting itemManager setup")
        await setUpItemManager()
        diagLog.debug("bootstrap: itemManager setup scheduled, invalidating menuBarHeightCache")
        NSScreen.invalidateMenuBarGeometryCache()
        diagLog.debug("bootstrap: starting imageCache setup")
        imageCache.activate(with: self)
        alertRevealWatcher.performSetup(with: self)
        hiddenAppBadges.performSetup(general: settings.general, itemManager: itemManager)
        presentationMonitor.performSetup(visibility: settings.visibility) { [weak self] in self?.menuBarManager.setAutomaticZenMode($0, reason: .screenSharing, log: .shared) }
        spacerManager.performSetup(with: self)
        screenCorners.performSetup(appearance: settings.appearance, displaySettlements: displayEnvironment.settlements)
        itemHints.performSetup(itemManager: itemManager) { [weak self] in self?.menuBarManager.sectionController }
        groupFolders.performSetup(with: self)
        diagLog.debug("bootstrap: imageCache setup complete")
        updatesManager.performSetup(with: self)
        if UpdatesManager.startsAtLaunch(supportsSparkle: Constants.supportsSparkleUpdates, hasSeenConsent: Defaults.bool(forKey: .hasSeenUpdateConsent), isSettingsProcess: SettingsProcessApp.isRequested) {
            startUpdaterIfNeeded()
        }
        userNotificationManager.performSetup(checkForUpdates: { [weak self] in self?.updatesManager.checkForUpdates() })
        profileManager.performSetup(with: self)
        itemManager.repairs.onUserLayoutChange = { [weak self] in self?.profileLayoutKeeper.noteUserLayoutChange() }
        barSettlingObservers.observe(displayInvalidations: displayEnvironment.invalidations)
        profilesFeature.onChange = { [weak profileManager] in profileManager?.rebuildProfileHotkeys() }
        controlCommandObserver.performSetup(with: self)
        controlStatePublisher.performSetup(with: self)
        swapBarManager.performSetup(with: self, displaySettlements: displayEnvironment.settlements)
        recordingWatchManager.performSetup(visibility: settings.visibility) { [weak self] in self?.menuBarManager.setAutomaticZenMode($0, reason: .recording, log: .shared) }
        applicationMenuCover.performSetup(general: settings.general, menuBarManager: menuBarManager)
        moduleHost.startObservingTerminations()
        Task { await moduleHost.startAll() }

        installObservers()
        MemoryReclaimer.start()
        diagLog.debug("bootstrap: AppState setup sequence complete")
    }

    /// Called by AppDelegate and again after first-launch permission setup.
    /// - Parameter granted: True runs bootstrap with required grants; false keeps subsystems inert and opens permissions.
    func launch(withPermissions granted: Bool) {
        // Only the app runs the menu bar; the settings process hands finishing to it. See OnboardingLink.
        guard !SettingsProcessApp.isRequested else { return }
        guard granted, !ReducedModeController.isKeptWithAccessibility else {
            if ReducedModeController.isChosen {
                dismissWindow(.permissions)
                ReducedModeController.shared.start(with: self)
                return
            }
            Task {
                // The delegate is still inside its launch callback here;
                // changing the activation policy out from under it races.
                try? await Task.sleep(for: .milliseconds(100))
                activate(withPolicy: userWindowActivationPolicy)
                dismissWindow(.settings)
                openWindow(.permissions)
            }
            return
        }

        // Before bootstrap, so the first cache pass already recovers through
        // the app's store wrapper and capture.
        PositionStoreItemSource.environment = .thaw

        Task {
            diagLog.debug("Setting up app state")
            await bootstrapTask.value

            // Warm up the activation policy system.
            applyActivationPolicy(.regular)
            try? await Task.sleep(for: .milliseconds(50))
            applyActivationPolicy(.accessory)

            diagLog.debug("Finished setting up app state")
        }
    }

    /// Completes first-launch setup based on the permissions currently granted,
    /// then brings the app to regular activation and opens Settings.
    func completeFirstLaunchSetup() {
        dismissWindow(.permissions)

        let hasPermissions = permissions.permissionsState != .missing
        launch(withPermissions: hasPermissions)
        Defaults.set(true, forKey: .hasCompletedFirstLaunch)

        guard hasPermissions else { return }

        Task {
            activate(withPolicy: userWindowActivationPolicy)
            openWindow(.settings)
        }
    }

    func completeOnboarding(outcome: OnboardingOutcome) {
        settings.general.simpleMode = OnboardingOutcome.simpleMode(
            current: settings.general.simpleMode,
            hasSeenOnboarding: Defaults.bool(forKey: .hasSeenOnboarding)
        )

        if Constants.supportsSparkleUpdates {
            Defaults.set(true, forKey: .hasSeenUpdateConsent)
            updatesManager.automaticallyChecksForUpdates = outcome.automaticUpdates
            updatesManager.automaticallyDownloadsUpdates = outcome.automaticUpdates
            startUpdaterIfNeeded()
        }

        Defaults.set(true, forKey: .hasSeenOnboarding)
        Defaults.set(Constants.currentOnboardingVersion, forKey: .onboardingVersion)
        permissions.refreshPermissionsState()
        completeFirstLaunchSetup()
    }

    /// Overrides stored "seen" state to replay onboarding; opening the permissions window brings Thaw forward.
    func replayOnboarding() {
        replayRequested = true
        openWindow(.permissions)
    }

    /// First launches and upgrades without changelog content record the version silently, leaving onboarding to handle new users.
    /// Record synchronously before the async repository fetch to avoid repeated prompts after failures.
    func presentWhatsNewForUpgradeIfNeeded() {
        let opensAfterUpdate = Self.storedShowReleaseNotesAfterUpdate
        guard WhatsNewUpgradeGate.recordVersion(Constants.versionString, opensAfterUpdate: opensAfterUpdate) else { return }

        Task {
            let allowFetch = Self.storedFetchReleaseNotes
            guard await ChangelogDocument.load(allowFetch: allowFetch, info: .thaw).document?.newestRelease != nil else { return }
            activate(withPolicy: userWindowActivationPolicy)
            openWindow(.whatsNew)
        }
    }

    /// Allows explicit starting of the updater from UI flows.
    func startUpdaterIfNeeded() {
        updatesManager.startUpdaterIfNeeded()
    }

    /// exit(0) bypasses termination teardown; run it here to prevent macOS 27 ghost icons with dead menus after relaunch.
    func restartSelf() {
        guard !isRestarting else { return }
        isRestarting = true

        // Save image cache to disk before restarting so new instance can load it
        imageCache.saveToDiskAndWait()

        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.addsToRecentItems = false
        config.createsNewApplicationInstance = true
        config.promptsUserIfNeeded = false
        config.arguments = SingleInstanceRule.relaunchArguments(replacing: ProcessInfo.processInfo.processIdentifier)

        Task { @MainActor in
            do {
                _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config)
                // Saves the Manual bar while the controls still exist. Restoring blocked items is a no-op on macOS 27.
                await itemManager.prepareForTermination()
                menuBarManager.tearDownControlItemsForTermination()
                diagLog.info("Restart: tore down control items, waiting for MenuBarAgent to reclaim")
                try? await Task.sleep(for: .milliseconds(150))
                try? await Task.sleep(for: .milliseconds(500))
                exit(0)
            } catch {
                // Report asynchronous relaunch failures here so every triggering control gets visible feedback.
                diagLog.error("Failed to relaunch app: \(error.localizedDescription)")
                isRestarting = false
                let alert = NSAlert()
                alert.messageText = String(localized: "Couldn’t relaunch \(Constants.displayName)")
                alert.informativeText = String(
                    localized: "\(Constants.displayName) could not open a second copy of itself, so it stayed open and nothing changed. Quit and open it again to finish."
                )
                alert.runModal()
            }
        }
    }

    // MARK: - Observers

    /// Subscribe after bootstrap because immediate current-value emissions must not reach a half-built subsystem graph.
    private func installObservers() {
        cancellables.removeAll()

        observeActiveSpace()
        observeAppFocus()
        observeItemDrags()
        observeImageCacheTriggers()
        // Observation tracks owned-model reads through appState directly; no objectWillChange forwarding is needed.
        startDisplayChangeCoordinator()
    }

    /// Frontmost-app changes cover space notifications missed on secondary displays.
    /// Sample clicks immediately and again later because fullscreen notifications can precede window-server updates.
    private func observeActiveSpace() {
        let spaceSwitched = NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .replace(with: ())
            .eraseToAnyPublisher()

        let appSwitched = NSWorkspace.shared
            .publisher(for: \.frontmostApplication)
            .replace(with: ())
            .eraseToAnyPublisher()

        let clicked = EventMonitor.publish(events: .leftMouseDown, scope: .universal)
            .throttle(for: .seconds(0.15), scheduler: DispatchQueue.main, latest: true)
            .flatMap { _ in
                Just(()).append(Just(()).delay(for: 0.1, scheduler: DispatchQueue.main))
            }
            .eraseToAnyPublisher()

        Publishers.MergeMany(spaceSwitched, appSwitched, clicked)
            .map { _ in Bridging.getActiveSpaceID() }
            .removeDuplicates()
            .sink { [weak self] spaceID in
                self?.activeSpace = SpaceInfo(spaceID: spaceID)
            }
            .store(in: &cancellables)
    }

    /// Mirrors "is Thaw the frontmost app" into navigationState, which the
    /// settings window and the Thaw bar both key their behaviour off.
    private func observeAppFocus() {
        NSWorkspace.shared.publisher(for: \.frontmostApplication)
            .receive(on: DispatchQueue.main)
            .map { $0 == .current }
            .removeDuplicates()
            .sink { [weak self] isFrontmost in
                self?.navigationState.isAppFrontmost = isFrontmost
            }
            .store(in: &cancellables)
    }

    /// Mirrors HIDEventManager drags for views, manually deduplicating Observation values.
    private func observeItemDrags() {
        let task = Task { @MainActor [weak self, hidEventManager] in
            let changes = Observations { hidEventManager.isDraggingMenuBarItem }
            var previous: Bool?
            for await isDragging in changes {
                guard let self else { return }
                guard isDragging != previous else { continue }
                let dragEnded = previous == true && !isDragging
                previous = isDragging
                isDraggingMenuBarItem = isDragging
                if isDragging {
                    itemManager.dragMembership.dragStarted(pressing: hidEventManager.pressedItemTag)
                } else if dragEnded {
                    itemManager.noteUserMenuBarDragEnded()
                }
            }
        }
        cancellables.insert(AnyCancellable { task.cancel() })
    }

    /// Refresh on frontmost Settings and once after bootstrap to populate the first draw.
    /// Observation flags change only on navigation, so no throttle is needed.
    private func observeImageCacheTriggers() {
        navigationStateObservationTask = Task { [weak self] in
            guard let self else { return }
            let changes = Observations { [navigationState] in
                (navigationState.isAppFrontmost, navigationState.isSettingsPresented)
            }
            for await (isAppFrontmost, isSettingsPresented) in changes {
                guard isAppFrontmost, isSettingsPresented else { continue }
                await self.refreshAllItemImages()
            }
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            await self?.refreshAllItemImages()
        }
    }

    /// Use the visible-consumer guard: SCK's first capture retains roughly 10-20 MB, so wait until a consumer opens.
    private func refreshAllItemImages() async {
        await imageCache.recaptureIfWarranted()
        if imageCache.cacheSize > 15 {
            imageCache.logCacheStatus("Periodic update")
        }
    }

    // MARK: - Windows

    /// Emits the scene's window or nil when closed, starting with the current value and never finishing.
    /// Bridges trackedWindows Observation into a publisher.
    func windowPublisher(for id: ThawWindowIdentifier) -> some Publisher<NSWindow?, Never> {
        let subject = CurrentValueSubject<NSWindow?, Never>(trackedWindows[id])
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            let changes = Observations { self.trackedWindows[id] }
            for await window in changes {
                subject.send(window)
            }
        }
        return subject.handleEvents(receiveCancel: { task.cancel() })
    }

    func prepareSettingsPresentation() {
        guard let id = navigationState.beginSettingsPresentation() else { return }
        imageCache.prepareForPresentation()
        // A failed or deferred scene request must not leave capture enabled.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.navigationState.finishSettingsPresentation(id)
        }
    }

    func openWindow(_ id: ThawWindowIdentifier, allowSettingsProcess: Bool = true) {
        if allowSettingsProcess, showsInSettingsProcess(id, isOpenHere: openWindows.contains(id)) {
            return
        }
        if id == .settings {
            prepareSettingsPresentation()
        }
        Task { @MainActor [weak self] in
            guard let self else { return }

            if self.openWindows.contains(id) {
                self.diagLog.debug("Window \(id) already open (openWindows=\(self.openWindows)), activating existing window")
                self.activate(withPolicy: userWindowActivationPolicy)
                return
            }
            self.diagLog.debug("openWindow(\(id)) proceeding, openWindows=\(self.openWindows)")

            self.openWindows.insert(id)
            self.diagLog.debug("Opening window with id: \(id)")
            guard let openWindowAction = self.openWindowAction else {
                self.pendingOpenWindows.insert(id)
                self.diagLog.debug("Deferring window request until SwiftUI scene setup: \(id)")
                return
            }
            openWindowAction(id: id)

            try? await Task.sleep(for: .milliseconds(100))
            self.activate(withPolicy: userWindowActivationPolicy)
        }
    }

    func dismissWindow(_ id: ThawWindowIdentifier) {
        if id == .settings {
            navigationState.cancelSettingsPresentation()
            navigationState.isSettingsPresented = false
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.openWindows.remove(id)
            self.pendingOpenWindows.remove(id)
            self.diagLog.debug("Dismissing window with id: \(id)")
            self.dismissWindowAction?(id: id)
        }
    }

    /// onWindowChange supplies the live window, or nil after close and view teardown; mirror visibility into openWindows.
    func windowVisibilityChanged(id: ThawWindowIdentifier, window: NSWindow?) {
        guard let window else {
            trackedWindows[id] = nil
            windowVisibilityCancellables[id] = nil
            openWindows.remove(id)
            if id == .settings {
                navigationState.cancelSettingsPresentation()
                navigationState.isSettingsPresented = false
            }
            // The window's whole SwiftUI graph is now unreachable; make the
            // footprint reflect that rather than wait on malloc.
            MemoryReclaimer.scheduleRelief(reason: "\(id) closed")
            return
        }

        trackedWindows[id] = window
        openWindows.insert(id)
        windowVisibilityCancellables[id] = window.publisher(for: \.isVisible)
            .removeDuplicates()
            .sink { [weak self] isVisible in
                self?.handleWindowVisibilityChanged(id: id, isVisible: isVisible)
            }
    }

    /// Gates scene content because SwiftUI retains closed NSWindows and would otherwise retain every built view.
    /// Set before ordering the window front so content returns before display.
    func isWindowOpen(_ id: ThawWindowIdentifier) -> Bool {
        openWindows.contains(id)
    }

    /// Applies the side effects of a tracked window's visibility changing.
    private func handleWindowVisibilityChanged(id: ThawWindowIdentifier, isVisible: Bool) {
        if isVisible {
            openWindows.insert(id)
        } else {
            openWindows.remove(id)
            // Removing the id tears down scene content, allowing its memory pages to be reclaimed.
            MemoryReclaimer.scheduleRelief(reason: "\(id) closed")
        }

        guard id == .settings else { return }
        navigationState.isSettingsPresented = isVisible

        if isVisible {
            // Show consent only for completed tours without an update answer.
            // Unseen tours answer in the permissions window, even alongside restored Settings; wait for consent.
            if Constants.supportsSparkleUpdates,
               Defaults.bool(forKey: .hasSeenOnboarding),
               !Defaults.bool(forKey: .hasSeenUpdateConsent)
            {
                isUpdateConsentPresented = true
            } else if Defaults.bool(forKey: .hasSeenUpdateConsent) {
                startUpdaterIfNeeded()
            }

            // Select About after construction to avoid losing sidebar rendering; defer What's New while the consent sheet is open.
            if navigationState.isWhatsNewRequested, !isUpdateConsentPresented {
                navigationState.settingsNavigationIdentifier = .about
            }
        } else if Self.shouldDeactivateAfterSettingsClosed(openWindows: openWindows, pendingWindows: pendingOpenWindows) {
            deactivate(withPolicy: .accessory)
        }
    }

    /// Stores window actions from a live SwiftUI scene and fulfills any open
    /// request that arrived during application launch before scene setup.
    func registerWindowActions(openWindow: OpenWindowAction, dismissWindow: DismissWindowAction) {
        openWindowAction = openWindow
        dismissWindowAction = dismissWindow

        let pending = pendingOpenWindows
        pendingOpenWindows.removeAll()
        for id in pending {
            diagLog.debug("Fulfilling pending window request for id: \(id)")
            openWindow(id: id)
        }
    }

    // MARK: - Activation and permissions

    /// Centralizes policy changes for focus-drop attribution; DiagLog avoids stack-capture cost when diagnostics are off.
    private func applyActivationPolicy(
        _ policy: NSApplication.ActivationPolicy,
        callerFile: String = #fileID,
        callerLine: Int = #line
    ) {
        diagLog.debug(
            "focus-trace setActivationPolicy \(policy.rawValue) from \(callerFile):\(callerLine) stack=\(Thread.callStackSymbols.prefix(8).joined(separator: " | "))"
        )
        NSApp.setActivationPolicy(policy)
    }

    func restoreAccessoryPolicyIfUnused(
        callerFile: String = #fileID,
        callerLine: Int = #line
    ) {
        diagLog.debug(
            "focus-trace restoreAccessoryPolicyIfUnused from \(callerFile):\(callerLine) stack=\(Thread.callStackSymbols.prefix(8).joined(separator: " | "))"
        )
        guard NSApp.activationPolicy() == .regular,
              openWindows.isEmpty,
              pendingOpenWindows.isEmpty,
              !navigationState.isSettingsPresented,
              !navigationState.isThawBarPresented,
              !navigationState.isSearchPresented,
              !(menuBarManager.layoutEditorPanelIfCreated?.isShown == true),
              !menuBarManager.applicationMenuHider.isHidingApplicationMenus,
              NSApp.modalWindow == nil,
              !NSApp.windows.contains(where: {
                  ($0.isVisible || $0.isMiniaturized) && ($0.canBecomeKey || $0.canBecomeMain)
              })
        else { return }

        diagLog.debug("No windows or panels need activation, switching to accessory policy")
        applyActivationPolicy(.accessory)
    }

    /// Reassert activation through NSRunningApplication after policy changes because NSApp.activate alone is unreliable.
    /// Prefer handoff from the frontmost app to avoid a Dock bounce.
    func activate(
        withPolicy policy: NSApplication.ActivationPolicy? = nil,
        callerFile: String = #fileID,
        callerLine: Int = #line
    ) {
        diagLog.debug(
            "focus-trace activate policy=\(String(describing: policy)) from \(callerFile):\(callerLine) stack=\(Thread.callStackSymbols.prefix(8).joined(separator: " | "))"
        )

        if let policy {
            applyActivationPolicy(policy)
        }

        NSApp.activate(ignoringOtherApps: true)

        Task {
            try? await Task.sleep(for: .milliseconds(50))
            let frontmost = NSWorkspace.shared.frontmostApplication
            diagLog.debug(
                "focus-trace activate re-assert after 50ms frontmost=\(frontmost?.bundleIdentifier ?? "nil") stack=\(Thread.callStackSymbols.prefix(8).joined(separator: " | "))"
            )
            if let frontmost {
                NSRunningApplication.current.activate(from: frontmost)
            } else {
                NSRunningApplication.current.activate()
            }
        }
    }

    /// Gives up focus, optionally dropping back to an accessory process on the
    /// way out so the app leaves the Dock and the app switcher.
    func deactivate(
        withPolicy policy: NSApplication.ActivationPolicy? = nil,
        callerFile: String = #fileID,
        callerLine: Int = #line
    ) {
        diagLog.debug(
            "focus-trace deactivate policy=\(String(describing: policy)) from \(callerFile):\(callerLine) stack=\(Thread.callStackSymbols.prefix(8).joined(separator: " | "))"
        )

        if let policy {
            applyActivationPolicy(policy)
        }
        NSApp.deactivate()
    }

    /// Whether the app currently holds the grant named by key.
    func isPermissionGranted(_ key: AppPermissions.PermissionKey) -> Bool {
        switch key {
        case .accessibility: permissions.accessibility.hasPermission
        case .screenRecording: permissions.screenRecording.hasPermission
        case .fullDiskAccess: permissions.fullDiskAccess.hasPermission
        case .controlCenterAppList: permissions.controlCenterAppList.hasPermission
        }
    }
}
