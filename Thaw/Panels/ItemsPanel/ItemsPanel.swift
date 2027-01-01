//
//  ItemsPanel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawBar
import ThawUI

final class ItemsPanelWindow: MenuBarPanelWindow, MorphingPanel {
    lazy var morph = PanelMorphAnimator(window: self)
}

/// The user's own items in one panel under the menu bar. It keeps its window between opens.
@MainActor
final class ItemsPanel {
    let source: ItemsPanelSource
    let state = ItemsPanelState()
    private(set) var window: ItemsPanelWindow?
    private var monitors = [EventMonitor]()
    private var observers = [(center: NotificationCenter, token: NSObjectProtocol)]()
    /// When a click outside last closed the panel: the same click on its icon mustn't open it again.
    private var closedByClickAt: Date?
    private let centers: (workspace: NotificationCenter, app: NotificationCenter)

    init(
        source: ItemsPanelSource,
        workspaceCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        appCenter: NotificationCenter = .default
    ) {
        self.source = source
        centers = (workspaceCenter, appCenter)
    }

    isolated deinit {
        stopWatching()
    }

    /// False while the panel is closing, so toggle() opens it again.
    var isOpen: Bool {
        window.map { $0.isVisible && !$0.morph.isClosing } ?? false
    }

    /// Opens under the menu bar at midX on screen, or closes.
    func toggle(under midX: CGFloat, on screen: NSScreen) {
        if isOpen {
            close()
            return
        }
        guard IconPanePlacement.allowsReopen(at: .now, closedByClickAt: closedByClickAt) else { return }
        let barBottom = screen.frame.maxY - screen.getMenuBarHeightEstimate()
        open(ItemsPanelPlacement.frame(under: midX, barBottom: barBottom, in: screen.visibleFrame), growingFrom: CGPoint(x: midX, y: barBottom))
    }

    func open(_ frame: PanelFrame, growingFrom origin: CGPoint) {
        state.focus = nil
        state.expanded = []
        state.room = frame.room
        state.battery = source.battery()
        // Made for each opening and dropped on closing, so a closed panel follows no changes.
        let host = makeHost()
        let window = window ?? ItemsPanelWindow(content: NSView())
        self.window = window
        window.contentView = PanelHostFrame(host: host)
        window.place(frame, size: host.fittingSize)
        window.morph.present(from: CGRect(origin: origin, size: .zero), glass: window.frame) {
            window.orderFrontRegardless()
            window.makeKey()
        }
        startWatching()
    }

    func close() {
        stopWatching()
        guard let window, isOpen else { return }
        window.morph.dismiss(glass: window.frame) { [weak window] in
            window?.contentView = NSView()
        }
    }

    private func makeHost() -> NSView {
        let view = ItemsPanelView(
            source: source,
            state: state,
            press: { [weak self] in self?.press($0) },
            openSettings: { [weak self] in
                self?.close()
                self?.source.openSettings()
            }
        )
        .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
            self?.window?.fit(size)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .thawTextSize()
        return NSHostingView(rootView: view)
    }

    func press(_ row: ItemsPanelRow) {
        switch row.press {
        case .expand:
            state.expanded.formSymmetricDifference([row.id])
        case let .run(action):
            close()
            source.run(action)
        }
    }

    /// The keys the panel answers; nil for a key it took.
    func handle(_ event: NSEvent) -> NSEvent? {
        guard let key = IconPaneKey(keyCode: event.keyCode, modifiers: event.modifierFlags) else { return event }
        let rows = ItemsPanelRows.sections(menuBar: source.menuBarItems(), groups: source.groups(), expanded: state.expanded).flatMap(\.rows)
        switch key {
        case .escape: close()
        case .up, .down:
            state.focus = ItemsPanelRows.next(from: state.focus, down: key == .down, in: rows)
            speakFocus(in: rows)
        case .enter, .activate:
            guard let row = rows.first(where: { $0.id == state.focus }) else { return event }
            press(row)
        default: return event
        }
        return nil
    }

    /// The arrow keys move the panel's focus, not VoiceOver's, so VoiceOver is told where they landed.
    private func speakFocus(in rows: [ItemsPanelRow]) {
        guard NSWorkspace.shared.isVoiceOverEnabled, let row = rows.first(where: { $0.id == state.focus }) else { return }
        AccessibilityAnnouncements.post(row.title)
    }

    private func startWatching() {
        stopWatching()
        monitors = [
            EventMonitor.universal(for: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                guard let self, event.window !== window else { return event }
                closedByClickAt = .now
                close()
                return event
            },
            EventMonitor.local(for: [.keyDown]) { [weak self] event in
                guard let self else { return event }
                return handle(event)
            },
        ]
        monitors.forEach { $0.start() }
        // The panel belongs to the app it opened over and to its Space and display.
        closeOn(NSWorkspace.didActivateApplicationNotification, from: centers.workspace)
        closeOn(NSWorkspace.activeSpaceDidChangeNotification, from: centers.workspace)
        closeOn(NSApplication.didChangeScreenParametersNotification, from: centers.app)
    }

    private func closeOn(_ name: Notification.Name, from center: NotificationCenter) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.close()
            }
        }
        observers.append((center, token))
    }

    private func stopWatching() {
        monitors.forEach { $0.stop() }
        monitors = []
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
    }
}
