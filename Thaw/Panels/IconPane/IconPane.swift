//
//  IconPane.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawBar
import ThawUI

/// What the pane reads and does, handed in by whoever opens it, so the pane holds no AppState.
struct IconPaneSource {
    var content: () -> IconPaneContent
    /// The last move the Layout path refused, which the pane explains in place.
    var refusal: () -> LayoutBarFeedbackCenter.Refusal?
    var perform: (IconPaneCommand) -> Void
    /// An item's picture, from the image cache with Layout's fallbacks: sized for a row, or fitted to a box.
    var picture: (MenuBarItem, CGSize?) -> AnyView
    /// The picture's own size, which sets the cells it takes in a sidebar's icon grid.
    var pictureSize: (MenuBarItem) -> CGSize? = { _ in nil }
    /// The badge on the item's app, such as an unread count. Read while the pane draws, like a picture.
    var badge: (MenuBarItem) -> String? = { _ in nil }
    /// Runs the pane's moves and returns the ones that landed.
    var move: @MainActor ([LayoutBatchMove], [String: String]) async -> [LayoutBatchMove] = { _, _ in [] }
    /// Puts moved items back.
    var undo: ([LayoutBatchMove]) -> Void = { _ in /* Nothing moves. */ }
    /// Opens an item as Search's Return does, on the display given, or the active bar's without one.
    var open: (MenuBarItem, CGDirectDisplayID?) -> Void = { _, _ in /* Nothing opens. */ }
}

/// The glass pane a right click on Thaw's icon opens in place of a menu. It lives in the app's process,
/// which already holds the item and image caches and the move path it needs, so it opens at once.
/// Closed, it keeps its window and views, so the next open only changes what changed since.
final class IconPane {
    let source: IconPaneSource
    let state = IconPaneState()
    private(set) var window: IconPaneWindow?
    private var host: NSHostingView<AnyView>?
    // The pictures are measured outside the feed's read, which would otherwise come again with every capture,
    // as often as a clock's seconds. Each open measures them again.
    private lazy var feed = IconPaneFeed(read: source.content) { [state, source] in state.show($0.measured(by: source.pictureSize)) }
    private var monitors = [EventMonitor]()
    private var observers = [(center: NotificationCenter, token: NSObjectProtocol)]()
    /// When a click outside last closed the pane: the same click on the icon mustn't open it again.
    private var closedByClickAt: Date?
    /// Ends a drag of apps when the button comes up.
    let dragWatch = IconPaneDragWatch()
    /// Where app, Space and display changes are heard. Tests pass their own.
    private let centers: (workspace: NotificationCenter, app: NotificationCenter)

    init(
        source: IconPaneSource,
        workspaceCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        appCenter: NotificationCenter = .default
    ) {
        self.source = source
        centers = (workspaceCenter, appCenter)
    }

    /// False while the pane is closing, so toggle() opens it again.
    var isOpen: Bool {
        guard let window else { return false }
        return window.isVisible && !window.morph.isClosing && !window.slide.isClosing
    }

    /// Opens under the control item, or under the click that asked for it on a mirrored bar, or as a sidebar on
    /// that screen. Asked again while open, it closes, as a menu does.
    func toggle(itemFrame: CGRect?, click: CGPoint? = nil) {
        if isOpen {
            close()
            return
        }
        guard IconPanePlacement.allowsReopen(at: .now, closedByClickAt: closedByClickAt) else { return }
        let screens = NSScreen.screens
        let anchor = IconPanePlacement.anchor(itemFrame: itemFrame, click: click, screens: screens.map(\.frame)) { frame in
            screens.first { $0.frame == frame }?.getMenuBarHeightEstimate() ?? NSStatusBar.system.thickness
        } ?? Self.cornerAnchor
        guard let anchor,
              let screen = screens.first(where: { $0.frame.contains(CGPoint(x: anchor.midX, y: anchor.minY)) }) ?? NSScreen.main
        else { return }
        // It grows out of the icon, or the click; in the corner there's nothing to grow from.
        let origin = itemFrame ?? click.map { CGRect(origin: $0, size: .zero) }
        let rightToLeft = NSApp.userInterfaceLayoutDirection == .rightToLeft
        let placement = IconPaneState.storedPlacement()
        open(Self.frame(placement, under: anchor, in: screen.visibleFrame, rightToLeft: rightToLeft), growingFrom: origin)
    }

    /// With no item on screen to open under: the top right of the main screen.
    private static var cornerAnchor: CGRect? {
        guard let screen = NSScreen.main else { return nil }
        return CGRect(x: screen.visibleFrame.maxX - PanelMetrics.width - ThawSpacing.inset, y: screen.visibleFrame.maxY, width: 0, height: 0)
    }

    /// Opens at frame: under the icon, its glass growing out of origin, or as a sidebar sliding in from the
    /// screen's edge. Tests open it off screen.
    func open(_ frame: PanelFrame, growingFrom origin: CGRect?) {
        let opening = ResponseSignposts.begin(.iconPaneOpen)
        state.reset(openedRefusalID: source.refusal()?.id)
        state.frame = frame
        state.loadPreferences()
        feed.start()
        let host = host ?? makeHost()
        let window = window ?? IconPaneWindow(content: PanelHostFrame(host: host))
        self.window = window
        window.isPinned = state.isPinned
        window.place(frame, size: host.fittingSize)
        let orderIn = {
            window.orderFrontRegardless()
            window.makeKey()
        }
        switch frame.placement {
        case .underIcon: window.morph.present(from: origin, glass: window.frame, orderIn: orderIn)
        case .sidebar: window.slide.present(orderIn: orderIn)
        }
        startWatching()
        state.pointerRest.rest()
        ResponseSignposts.endAtNextFrame(opening)
    }

    /// One host for every open, its view set once: a view built again on each open costs more than a frame,
    /// and a new host each time grows SwiftUI's process-lifetime caches.
    private func makeHost() -> NSHostingView<AnyView> {
        let view = IconPaneView(source: source, state: state) { [weak self] command in
            self?.run(command)
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
            self?.window?.fit(size)
        }
        // The host is taller than the window, and the pane stays at its top.
        .frame(maxHeight: .infinity, alignment: .top)
        .thawTextSize()
        let host = NSHostingView(rootView: AnyView(view))
        self.host = host
        return host
    }

    func close() {
        stopWatching()
        feed.stop()
        guard let window, isOpen else { return }
        let finish: @MainActor () -> Void = { [weak self] in
            self?.state.reset()
        }
        if window.panelFrame?.placement == .sidebar {
            window.slide.dismiss(finish: finish)
        } else {
            window.morph.dismiss(glass: window.frame, finish: finish)
        }
        MemoryReclaimer.scheduleRelief(reason: "icon pane closed")
    }

    func run(_ command: IconPaneCommand) {
        switch command {
        case let .pin(isPinned):
            pin(isPinned)
        case let .move(moves, names):
            // A move while apps are dragged is their drop.
            endDrag(landedIn: moves.first.map { IconPaneCard($0.section) })
            move(moves, names: names)
        case .undo:
            undoLastMove()
        case let .openItem(item):
            openItem(item)
        case .chooseLayout, .fold, .dragStarted, .holdOpen, .more, .profilesMenu:
            arrange(command)
        default:
            if command.closesPane(pinned: state.isPinned) {
                close()
            }
            source.perform(command)
        }
    }

    /// Opens item on the pane's display. Unpinned, the pane closes first and the item opens once it's gone, as Search
    /// waits for its own panel. Pinned, it stays: it hangs below the bar, out of the item's way, and opening watches
    /// only the item's own app.
    private func openItem(_ item: MenuBarItem) {
        let display = window?.screen?.displayID
        guard !state.isPinned else {
            source.open(item, display)
            return
        }
        let closing = window
        close()
        Task { [source] in
            await closing?.waitUntilClosed()
            source.open(item, display)
        }
    }

    /// Pinned, the pane stays through a click elsewhere, another app coming forward and a Space change, and
    /// opens pinned next time. Unpinning closes it, as the pin's tooltip says.
    func pin(_ isPinned: Bool) {
        state.setPinned(isPinned)
        window?.isPinned = isPinned
        if !isPinned {
            close()
        }
    }

    /// The keys the pane answers; nil for a key it took. Pinned, the pane can be open while another of Thaw's
    /// windows takes the typing, so it answers only keys sent to it.
    func handle(_ event: NSEvent) -> NSEvent? {
        guard !state.isPinned || event.window === window else { return event }
        state.optionDown = event.modifierFlags.contains(.option)
        guard event.type == .keyDown else { return event }
        state.pointerRest.rest()
        if state.page == nil, let query = IconPaneFilter.edit(state.query, keyCode: event.keyCode, characters: event.characters, modifiers: event.modifierFlags) {
            state.filter(query)
            return nil
        }
        guard let key = IconPaneKey(keyCode: event.keyCode, modifiers: event.modifierFlags) else {
            return event
        }
        return press(key, extending: event.modifierFlags.contains(.shift)) ? nil : event
    }

    /// Does what key asks for in the pane. False when the key isn't the pane's. Extending, the arrow keys
    /// add the apps they reach to the selection, as Shift does in Punkto's panel.
    @discardableResult
    func press(_ key: IconPaneKey, extending: Bool = false) -> Bool {
        let content = state.shown
        let result = IconPaneKeys.result(
            for: key,
            in: IconPaneKeys.Context(
                focus: state.focus,
                content: content,
                page: state.page,
                optionDown: state.optionDown,
                selection: state.selection,
                layout: state.appListLayout,
                grid: state.iconGrid(textSize: .stored()),
                folded: state.foldedCards,
                query: state.query,
                pinned: state.isPinned
            )
        )
        switch result {
        case let .focus(target):
            if target != state.focus, case let .app(id)? = target {
                state.select(id, extending: extending)
            } else {
                state.focus = target
            }
            speak(target, content: content)
        case .clearSelection:
            state.clearSelection()
        case let .perform(command):
            run(command)
        case let .page(page, focus):
            state.page = page
            state.focus = focus
            speak(focus, content: content)
        case .close:
            close()
        case .refuse:
            state.returnRefusal.refuse()
        case .pass:
            return false
        }
        return true
    }

    /// The arrow keys move the pane's focus, not VoiceOver's, so VoiceOver is told where they landed.
    private func speak(_ target: IconPaneTarget?, content: IconPaneContent) {
        guard NSWorkspace.shared.isVoiceOverEnabled, let target,
              let name = IconPaneKeys.spokenName(
                  of: target,
                  content: content,
                  optionDown: state.optionDown,
                  folded: state.foldedCards ?? [],
                  layout: state.appListLayout,
                  pinned: state.isPinned
              )
        else { return }
        AccessibilityAnnouncements.post(name)
    }

    private func startWatching() {
        stopWatching()
        monitors = [
            EventMonitor.universal(for: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                guard let self, event.window !== window, !state.isPinned else { return event }
                closedByClickAt = .now
                close()
                return event
            },
            EventMonitor.local(for: [.keyDown, .flagsChanged]) { [weak self] event in
                self?.handle(event) ?? event
            },
        ]
        monitors.forEach { $0.start() }
        // The pane belongs to the app it opened over and to its Space and display. Pinned, it keeps to its
        // display only, since its place was worked out from it.
        observe(centers.workspace, NSWorkspace.didActivateApplicationNotification, evenPinned: false)
        observe(centers.workspace, NSWorkspace.activeSpaceDidChangeNotification, evenPinned: false)
        observe(centers.app, NSApplication.didChangeScreenParametersNotification, evenPinned: true)
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            let token = NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.noteKey()
                }
            }
            observers.append((.default, token))
        }
        noteKey()
    }

    /// The search field shows an insertion point while the pane takes the keys.
    private func noteKey() {
        state.isKey = window?.isKeyWindow == true
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, evenPinned: Bool) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, evenPinned || !self.state.isPinned else { return }
                self.close()
            }
        }
        observers.append((center, token))
    }

    private func stopWatching() {
        monitors.forEach { $0.stop() }
        monitors = []
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
        state.isKey = false
    }
}

extension IconPane {
    /// The pane's place. A sidebar's window is wider than its cards by their bleed, and the cards keep the margin.
    static func frame(_ placement: PanelPlacement, under anchor: CGRect, in visibleFrame: CGRect, rightToLeft: Bool = false) -> PanelFrame {
        let bleed = placement == .sidebar ? PanelMetrics.cardBleed : 0
        let width = PanelMetrics.width(for: placement) + 2 * bleed
        return PanelFrame(placement, under: anchor, in: visibleFrame, width: width, bleed: bleed, rightToLeft: rightToLeft)
    }
}
