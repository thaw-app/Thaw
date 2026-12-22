//
//  ThawBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import ThawUI

/// The Thaw Bar: a panel under the menu bar that shows a section's items, or a folder's.
/// Its host supplies the items, settings, look and lifecycle hooks.
public final class ThawBarPanel: NSPanel, MorphingPanel {
    let diagLog = DiagLog(category: "ThawBarPanel")

    /// Eases the bar in from where it opens, and back out.
    public internal(set) lazy var morph = PanelMorphAnimator(window: self)

    /// The app's settings, look and hooks, set by performSetup(host:spaceOrDisplayChanges:).
    public private(set) var host: (any ThawBarHost)?

    let pointerLocation: @MainActor () -> CGPoint?
    /// Tests answer this themselves; nil asks the host.
    private let pointerInEmptyMenuBarSpaceOverride: (@MainActor (NSScreen) -> Bool)?

    public private(set) var currentSection: MenuBarSectionName?

    public enum Presentation {
        /// A section's items: the panel owns the reveal.
        case section
        /// Folder items opened from their icon, with no section ownership.
        case folder
    }

    public private(set) var presentation = Presentation.section

    /// Members in folder order, set only for folder presentation.
    public private(set) var folderMemberIdentifiers: [String]?

    /// Opening icon bounds in cache-global coordinates; its horizontal center overrides normal placement.
    private(set) var openingIconFrame: CGRect?

    /// The bar that opens this one's folders. It has no section, state or dismissal of its own.
    public var folderBar: ThawBarPanel? {
        didSet { hang(folderBar, replacing: oldValue) }
    }

    /// The bar this one hangs from, for a folder bar.
    private(set) weak var parentBar: ThawBarPanel?

    /// Where the item last clicked on the bar was on screen, for a source that opens another bar under it.
    public internal(set) var clickedItemFrame: CGRect?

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
    var outsideClickMonitor: ThawBarEventMonitor?

    /// Watch unmodified Esc only while shown; from another app, close only when the pointer is over the bar.
    var escapeMonitor: ThawBarEventMonitor?

    /// The keyboard highlight, shared with the content view.
    private let keyboardFocus = ThawBarKeyboardFocus()

    /// Take key focus for shortcut opens and every open under VoiceOver; other clicks keep the front app's focus.
    private(set) var acceptsKeyboard = false

    var voiceOver = ThawBarVoiceOver()

    public override var canBecomeKey: Bool {
        acceptsKeyboard
    }

    public override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: moveHighlight(dx: -1, dy: 0)
        case 124: moveHighlight(dx: 1, dy: 0)
        case 125: moveHighlight(dx: 0, dy: 1)
        case 126: moveHighlight(dx: 0, dy: -1)
        // Return, keypad Enter, Space.
        case 36, 76, 49: keyboardFocus.activate()
        default: super.keyDown(with: event)
        }
    }

    private func moveHighlight(dx: Int, dy: Int) {
        keyboardFocus.move(dx: dx, dy: dy)
        announceHighlight()
    }

    /// Reads the highlighted item to VoiceOver, which can't see a highlight that is only drawn.
    private func announceHighlight(openingWith barName: String? = nil) {
        guard voiceOver.isRunning() else { return }
        let itemName = keyboardFocus.index.flatMap { (contentView as? ThawBarHostingView)?.itemName(at: $0) }
        let message = [barName, itemName].compactMap(\.self).joined(separator: ". ")
        guard !message.isEmpty else { return }
        voiceOver.announce(message)
    }

    /// Presentation tests disable global outside-click dismissal so unrelated clicks cannot close the test panel.
    var dismissesOnOutsideClick = true

    /// The displays that are connected now. Tests answer this themselves.
    var connectedDisplays: @MainActor () -> [CGDirectDisplayID] = { NSScreen.screens.map(\.thawBarDisplayID) }

    /// Set while hide() asks the host to hide the section, so a host that calls hide() from there doesn't recurse.
    private var isAskingHostToHideSection = false

    deinit {
        lockPositionObservationTask?.cancel()
    }

    /// Tests inject the pointer and whether it is on empty menu bar space; nil asks the host.
    public init(
        pointerLocation: @escaping @MainActor () -> CGPoint? = { CGEvent(source: nil)?.unflippedLocation },
        pointerInEmptyMenuBarSpace: (@MainActor (NSScreen) -> Bool)? = nil
    ) {
        self.pointerLocation = pointerLocation
        self.pointerInEmptyMenuBarSpaceOverride = pointerInEmptyMenuBarSpace
        super.init(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
        self.title = String(localized: "\(Bundle.main.displayName) Bar")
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

    /// Whether the pointer is on empty menu bar space, which sends Dynamic placement to the pointer.
    func pointerInEmptyMenuBarSpace(on screen: NSScreen) -> Bool {
        if let pointerInEmptyMenuBarSpaceOverride {
            return pointerInEmptyMenuBarSpaceOverride(screen)
        }
        return host?.isPointerInEmptyMenuBarSpace(on: screen) ?? false
    }

    /// Takes the host and starts following its lock, and Space or display changes, which close a bar that
    /// has been up for a second.
    public func performSetup(host: any ThawBarHost, spaceOrDisplayChanges: some Publisher<Void, Never>) {
        self.host = host

        // Observations delivers the current lock value before subsequent changes.
        lockPositionObservationTask?.cancel()
        lockPositionObservationTask = Task { @MainActor [weak self, host] in
            let changes = Observations { host.isPositionLocked }
            for await locked in changes {
                guard let self else { return }
                isMovableByWindowBackground = !locked
            }
        }

        // Activating an inactive screen posts a screen change; don't let it close a bar opened under a second ago.
        spaceOrDisplayChanges
            .sink { [weak self] in
                guard let self else { return }
                guard isVisible else {
                    releaseContentOfDisconnectedDisplay()
                    return
                }
                guard let ts = lastShowTimestamp, ts.duration(to: .now) >= .seconds(1) else { return }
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
    }

    /// openingNote is one short sentence, without a closing period, that VoiceOver reads after the bar's
    /// name as it opens, such as why the host opened the bar.
    public func show(
        section: MenuBarSectionName,
        on screen: NSScreen,
        triggeredByHotkey: Bool = false,
        presentation: Presentation = .section,
        folderMembers: [String]? = nil,
        openedFrom iconFrame: CGRect? = nil,
        openingNote: String? = nil
    ) {
        guard let host,
              let source = host.makeSource(for: section, folderMembers: presentation == .folder ? folderMembers : nil)
        else {
            return
        }
        openFolderBar?.close()
        self.presentation = presentation
        folderMemberIdentifiers = presentation == .folder ? folderMembers : nil
        openingIconFrame = iconFrame
        host.barWillOpen(section: section)
        let location = host.location(on: screen.thawBarDisplayID)
        let opensAtPointer = Self.concreteLocation(
            for: location,
            pointerInEmptyMenuBarSpace: location == .dynamic
                && pointerInEmptyMenuBarSpace(on: screen),
            hasPointerLocation: pointerLocation() != nil,
            showsThawIcon: host.showsAnchorIcon
        ) == .mousePointer
        openingPointerX = opensAtPointer ? pointerLocation()?.x : nil

        logShow(on: screen, host: host)

        hotkeyLocationOverride = triggeredByHotkey && host.opensAtPointerFromShortcut
        // Probe once per open; the stale marker only suppresses repeated layout-pass lookups.
        staleAnchorWindowID = nil

        hasShadow = host.outline.castsShadow

        // Tell the host before taking the section, ahead of any cache update.
        reportPresented(true)
        currentSection = section
        lastShowTimestamp = .now

        installContent(host: host, source: source, screen: screen, section: section)

        // Measure before placement: a zero-size panel at the right edge has no NSWindow.screen for later repositioning.
        resizeToContent(on: screen)

        // After placement but before showing, so the host can match the bar to where it lands.
        host.barWillAppear(self, on: screen)

        // Keep the frontmost app's focus; keyboard-triggered opens take key focus separately.
        morph.present(from: morphOrigin(on: screen, host: host), glass: glassFrame) { orderFrontRegardless() }
        attachToParentBar()

        // Shortcut opens highlight the first item and take key focus without activating Thaw.
        // VoiceOver's press on the icon arrives as a click, so under VoiceOver click opens take focus too.
        // A folder bar takes it over from the bar it hangs from.
        acceptsKeyboard = triggeredByHotkey || voiceOver.isRunning() || parentBar?.acceptsKeyboard == true
        if acceptsKeyboard {
            makeKey()
            keyboardFocus.onLateHighlight = { [weak self] in self?.announceHighlight() }
            keyboardFocus.begin()
            announceHighlight(openingWith: [title, openingNote].compactMap(\.self).joined(separator: ". "))
        }

        // Nonactivating panels get no resign-key dismissal, so watch for outside clicks.
        // A folder bar's parent watches for both.
        if parentBar == nil {
            installOutsideClickMonitor()
        }

        startRefreshAfterOpening(host: host)
    }

    /// Show cached data immediately; Observation renders background updates as they arrive.
    private func installContent(host: any ThawBarHost, source: any ThawBarSource, screen: NSScreen, section: MenuBarSectionName) {
        let inputs = ThawBarHostingView.Inputs(
            host: host,
            source: source,
            keyboardFocus: keyboardFocus,
            panel: self,
            screen: screen,
            section: section
        )
        if let hostingView = contentView as? ThawBarHostingView {
            hostingView.update(inputs)
        } else {
            contentView = ThawBarHostingView(inputs)
        }
    }

    private func startRefreshAfterOpening(host: any ThawBarHost) {
        // Non-section items are never on the bar, so there is nothing to refresh.
        guard presentation == .section else {
            cacheTask?.cancel()
            cacheTask = nil
            return
        }

        // Cancel background refresh on close to avoid retaining the host's state.
        cacheTask?.cancel()
        cacheTask = Task { [weak host] in
            await host?.refreshAfterOpening()
        }
    }

    public func hide() {
        if presentation == .section, let name = currentSection, !isAskingHostToHideSection {
            isAskingHostToHideSection = true
            defer { isAskingHostToHideSection = false }
            host?.hideSection(name, closing: self)
        }
        close()
    }

    public override func close() {
        // Still visible while its glass closes, so a caller that checks isVisible may close it again; that close
        // does nothing.
        guard !morph.isClosing else { return }
        openFolderBar?.close()
        detachFromParentBar()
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
        reportPresented(false)
        morph.dismiss(glass: glassFrame) { [self] in closeWindow() }
        host?.barDidClose(owningSection: ownedSection ? closingSection : nil)
        returnKeyboardToParentBar()
    }

    private func closeWindow() {
        super.close()
        (contentView as? ThawBarHostingView)?.barDidClose()
        releaseContentOfDisconnectedDisplay()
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

private extension ThawBarPanel {
    /// A closed bar's content goes on drawing for the screen it was last shown on. Once that
    /// display is gone, every pass asks macOS about a display that doesn't exist, so the content
    /// goes with it and the next show builds it again.
    func releaseContentOfDisconnectedDisplay() {
        guard !isVisible, let hostingView = contentView as? ThawBarHostingView else { return }
        let displayID = hostingView.rootView.screen.thawBarDisplayID
        guard !connectedDisplays().contains(displayID) else { return }
        diagLog.info("Releasing the closed bar's content: display \(displayID) is no longer connected")
        contentView = nil
    }

    /// Hangs a folder bar from this one. A bar that no longer opens the folders hangs from nothing.
    func hang(_ bar: ThawBarPanel?, replacing old: ThawBarPanel?) {
        if old !== bar, old?.parentBar === self {
            old?.parentBar = nil
        }
        bar?.parentBar = self
    }
}
