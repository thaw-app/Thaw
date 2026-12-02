//
//  ThawBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel

final class ThawBarPanel: NSPanel {
    let diagLog = DiagLog(category: "ThawBarPanel")
    private(set) weak var appState: AppState?

    private let colorManager = ThawBarColorManager()
    let pointerLocation: @MainActor () -> CGPoint?
    let pointerInEmptyMenuBarSpace: @MainActor (AppState, NSScreen) -> Bool

    private(set) var currentSection: MenuBarSection.Name?

    enum Presentation {
        /// A section's items: the panel owns the reveal.
        case section
        /// Folder items opened from their icon, with no section ownership.
        case folder
    }

    private(set) var presentation = Presentation.section

    /// Members in folder order, set only for folder presentation.
    private(set) var folderMemberIdentifiers: [String]?

    /// Opening icon bounds in cache-global coordinates; its horizontal center overrides normal placement.
    private(set) var openingIconFrame: CGRect?

    /// The pointer's x when the bar opened at the pointer. Resizes reposition the panel, and
    /// re-reading a pointer that has since moved off empty menu bar space would resolve Dynamic
    /// to the Thaw icon, or to the right edge while that icon is hidden.
    private(set) var openingPointerX: CGFloat?

    /// Override configured placement with the pointer location.
    private(set) var hotkeyLocationOverride = false

    /// Suppress auto-hide when activating an inactive screen posts a notification racing with show().
    private(set) var lastShowTimestamp: ContinuousClock.Instant?

    private var cancellables = Set<AnyCancellable>()

    /// Background cache task started when the panel is shown.
    private var cacheTask: Task<Void, Never>?

    /// Stop repeated failed WindowServer measurements until the control item gets a new ID.
    var staleAnchorWindowID: CGWindowID?

    var clampReport = ThawBarClampReport()
    let anchorRetry = ThawBarAnchorRetry()

    /// Observe the lock setting through Observation rather than a Combine projection.
    private var lockPositionObservationTask: Task<Void, Never>?

    /// Global monitor that dismisses the panel on an outside click while shown.
    /// Global monitors cannot consume the click, so the app still receives it.
    var outsideClickMonitor: EventMonitor?

    /// Watch unmodified Esc only while shown; from another app, close only when the pointer is over the bar.
    var escapeMonitor: EventMonitor?

    /// The keyboard highlight, shared with the content view.
    private let keyboardFocus = ThawBarKeyboardFocus()

    /// Take key focus only for shortcut opens; click opens preserve the front app's focus.
    private var acceptsKeyboard = false

    override var canBecomeKey: Bool {
        acceptsKeyboard
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: keyboardFocus.move(dx: -1, dy: 0)
        case 124: keyboardFocus.move(dx: 1, dy: 0)
        case 125: keyboardFocus.move(dx: 0, dy: 1)
        case 126: keyboardFocus.move(dx: 0, dy: -1)
        // Return, keypad Enter, Space.
        case 36, 76, 49: keyboardFocus.activate()
        default: super.keyDown(with: event)
        }
    }

    /// Presentation tests disable global outside-click dismissal so unrelated clicks cannot close the test panel.
    var dismissesOnOutsideClick = true

    deinit {
        lockPositionObservationTask?.cancel()
    }

    private static func livePointerInEmptyMenuBarSpace(_ appState: AppState, _ screen: NSScreen) -> Bool {
        appState.hidEventManager.isMouseInsideEmptyMenuBarSpace(appState: appState, screen: screen)
    }

    init(
        pointerLocation: @escaping @MainActor () -> CGPoint? = { MouseHelpers.locationAppKit },
        pointerInEmptyMenuBarSpace: @escaping @MainActor (AppState, NSScreen) -> Bool = ThawBarPanel.livePointerInEmptyMenuBarSpace
    ) {
        self.pointerLocation = pointerLocation
        self.pointerInEmptyMenuBarSpace = pointerInEmptyMenuBarSpace
        super.init(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
        self.title = String(localized: "\(Constants.displayName) Bar")
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = true
        self.allowsToolTipsWhenApplicationIsInactive = true
        self.isFloatingPanel = true
        self.animationBehavior = .none
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.level = .mainMenu + 1
        self.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle, .moveToActiveSpace, .stationary]
        self.hidesOnDeactivate = false
        self.canHide = false
    }

    func performSetup(with appState: AppState, displayInvalidations: some Publisher<Void, Never>, displaySettlements: some Publisher<EnvironmentChange, Never>) {
        self.appState = appState

        // Observations delivers the current lock value before subsequent changes.
        lockPositionObservationTask?.cancel()
        lockPositionObservationTask = Task { @MainActor [weak self, thawBarSettings = appState.settings.thawBar] in
            let changes = Observations { thawBarSettings.lockThawBarPosition }
            for await locked in changes {
                guard let self else { return }
                isMovableByWindowBackground = !locked
            }
        }

        // Activating an inactive screen posts a screen change; don't let it close a bar opened under a second ago.
        DisplayEnvironment.spaceOrDisplayChanges(merging: displayInvalidations)
            .sink { [weak self] in
                guard
                    let self,
                    let ts = lastShowTimestamp,
                    ts.duration(to: .now) >= .seconds(1)
                else {
                    return
                }
                hide()
            }
            .store(in: &cancellables)

        publisher(for: \.frame).map(\.size)
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self, let screen else {
                    return
                }
                updateOrigin(for: screen)
            }
            .store(in: &cancellables)

        colorManager.performSetup(with: self, appearanceManager: appState.appearanceManager, menuBarManager: appState.menuBarManager, displaySettlements: displaySettlements)
    }

    func show(
        section: MenuBarSection.Name,
        on screen: NSScreen,
        triggeredByHotkey: Bool = false,
        presentation: Presentation = .section,
        folderMembers: [String]? = nil,
        openedFrom iconFrame: CGRect? = nil
    ) {
        guard let appState else { return }
        self.presentation = presentation
        folderMemberIdentifiers = presentation == .folder ? folderMembers : nil
        openingIconFrame = iconFrame
        appState.menuBarManager.nativeAppHidingExperiment.refreshUserSwitchedOffApps(among: appState.itemManager.managedItems)
        let location = appState.settings.displaySettings.thawBarLocation(for: screen.displayID)
        let opensAtPointer = Self.concreteLocation(
            for: location,
            pointerInEmptyMenuBarSpace: location == .dynamic
                && pointerInEmptyMenuBarSpace(appState, screen),
            hasPointerLocation: pointerLocation() != nil,
            showsThawIcon: appState.settings.general.showThawIcon
        ) == .mousePointer
        openingPointerX = opensAtPointer ? pointerLocation()?.x : nil

        logShow(on: screen)

        hotkeyLocationOverride = triggeredByHotkey && appState.settings.thawBar.thawBarLocationOnHotkey
        // Probe once per open; the stale marker only suppresses repeated layout-pass lookups.
        staleAnchorWindowID = nil

        hasShadow = appState.appearanceManager.configuration.resolvedThawBarAppearance.hasShadow
            || appState.appearanceManager.configuration.resolvedThawBarAppearance.backgroundHasShadow

        // Set navigation state and section before updating caches.
        appState.navigationState.isThawBarPresented = true
        currentSection = section
        lastShowTimestamp = .now

        installContent(appState: appState, screen: screen, section: section)

        // Measure before placement: a zero-size panel at the right edge has no NSWindow.screen for later repositioning.
        resizeToContent(on: screen)

        // Update color after placement but before showing; queued frame-change updates would flash the wrong color.
        colorManager.updateAllProperties(with: frame, screen: screen)

        // Keep the frontmost app's focus; keyboard-triggered opens take key focus separately.
        ThawBarEntrance.present(self)

        // Shortcut opens highlight the first item and take key focus without activating Thaw.
        acceptsKeyboard = triggeredByHotkey
        if acceptsKeyboard {
            makeKey()
            keyboardFocus.begin()
        }

        // Nonactivating panels get no resign-key dismissal, so watch for outside clicks.
        installOutsideClickMonitor()

        startRefreshAfterOpening(appState: appState)
    }

    private func logShow(on screen: NSScreen) {
        let menuBarHeight = screen.getMenuBarHeightEstimate()
        diagLog.notice("""
        show: window=\(windowNumber) screen=\(screen.displayID) \
        backingScaleFactor=\(Double(screen.backingScaleFactor)) \
        hasNotch=\(screen.hasNotch) \
        menuBarHeight=\(Double(menuBarHeight)) \
        frame=\(screen.frame.debugDescription) \
        visibleFrame=\(screen.visibleFrame.debugDescription)
        """)
    }

    /// Show cached data immediately; Observation renders background updates as they arrive.
    private func installContent(appState: AppState, screen: NSScreen, section: MenuBarSection.Name) {
        let inputs = ThawBarHostingView.Inputs(
            appState: appState,
            colorManager: colorManager,
            keyboardFocus: keyboardFocus,
            screen: screen,
            section: section,
            folderMembers: folderMemberIdentifiers
        )
        if let hostingView = contentView as? ThawBarHostingView {
            hostingView.update(inputs)
        } else {
            contentView = ThawBarHostingView(inputs)
        }
    }

    private func startRefreshAfterOpening(appState: AppState) {
        // Non-section items are never on the bar, so there is nothing to refresh.
        guard presentation == .section else {
            cacheTask?.cancel()
            cacheTask = nil
            return
        }

        // Cancel background refresh on close to avoid retaining appState.
        cacheTask?.cancel()
        cacheTask = Task { [weak appState] in
            guard let appState else { return }
            guard !Task.isCancelled else { return }
            // Wait for control windows after screen activation; stale bounds can classify everything Visible and empty Hidden.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await appState.itemManager.cacheItemsIfNeeded()
            guard !Task.isCancelled else { return }
            await appState.imageCache.recaptureIfWarranted()
        }
    }

    func hide() {
        if presentation == .section,
           let name = currentSection,
           let section = appState?.menuBarManager.section(withName: name)
        {
            section.hide()
        }
        close()
    }

    override func close() {
        let closingSection = currentSection
        CustomTooltipPanel.shared.dismiss()
        cacheTask?.cancel()
        cacheTask = nil
        anchorRetry.cancel()
        outsideClickMonitor?.stop()
        outsideClickMonitor = nil
        escapeMonitor?.stop()
        escapeMonitor = nil
        acceptsKeyboard = false
        keyboardFocus.end()
        // Keep the hosting graph for the next open; show() replaces its inputs instead of rebuilding.
        currentSection = nil
        let ownedSection = presentation == .section
        presentation = .section
        appState?.navigationState.isThawBarPresented = false
        ThawBarEntrance.dismiss(self)
        super.close()
        if ownedSection {
            resetSectionStateAfterClose(closingSection)
        }
        appState?.restoreAccessoryPolicyIfUnused()
        MemoryReclaimer.scheduleRelief(reason: "Thaw Bar closed")
    }

    /// Stops the closed section's countdown too, or it outlives the bar and hides a section revealed inline later.
    private func resetSectionStateAfterClose(_ closingSection: MenuBarSection.Name?) {
        guard let closingSection, let menuBarManager = appState?.menuBarManager else { return }
        menuBarManager.rehideController?.hidden(closingSection, closingPresentation: false)
        menuBarManager.showOnHoverAllowed = true
        for section in menuBarManager.sections {
            section.desiredState = .hideSection
            section.updateControlItemState(for: nil)
        }
    }

    func resizeToContent(on targetScreen: NSScreen? = nil) {
        guard let contentView, let screen = targetScreen ?? screen else { return }
        let ideal = contentView.intrinsicContentSize
        guard ideal.width.isFinite, ideal.height.isFinite, ideal.width > 0, ideal.height > 0 else { return }
        guard ideal != frame.size || targetScreen != nil else { return }
        if ideal != frame.size {
            setFrame(NSRect(origin: frame.origin, size: ideal), display: true, animate: false)
        }
        // Reopening on another screen still needs placement when size is unchanged.
        updateOrigin(for: screen)
    }
}
