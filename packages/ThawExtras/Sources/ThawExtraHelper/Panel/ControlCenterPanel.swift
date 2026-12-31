//
//  ControlCenterPanel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// A Control Center style panel hung from a status item, as Apple's modules open theirs.
/// It closes on a click elsewhere, on Escape, or on a second click of its item.
@MainActor
final class ControlCenterPanel {
    private let button: NSStatusBarButton
    private let content: () -> AnyView
    private var panel: NSPanel?
    private var hosting: NSView?
    private var eventMonitors: [Any] = []
    private var resignObserver: (any NSObjectProtocol)?
    /// When the panel last closed, so the click on its item that closed it doesn't reopen it.
    private var closedAt = ContinuousClock.Instant.now - .seconds(1)

    /// The gap macOS leaves between the menu bar and a module's panel.
    private static let gap: CGFloat = 6
    private static let cornerRadius: CGFloat = 22

    init(button: NSStatusBarButton, @ViewBuilder content: @escaping () -> some View) {
        self.button = button
        self.content = { AnyView(content()) }
    }

    var isShown: Bool {
        panel?.isVisible == true
    }

    func toggle() {
        if isShown {
            close()
        } else if ContinuousClock.now - closedAt > .milliseconds(300) {
            show()
        }
    }

    func show() {
        guard !isShown, let window = button.window, let screen = window.screen else { return }
        let panel = Self.makePanel()
        let hosting = NSHostingView(rootView: content().fixedSize())
        panel.appearance = MenuBarLook.appearance(on: screen)
        panel.contentView = Self.backdrop(around: hosting)
        panel.setContentSize(hosting.fittingSize)
        panel.setFrameOrigin(Self.origin(for: panel.frame.size, below: window.convertToScreen(button.frame), on: screen.visibleFrame))
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
        self.hosting = hosting
        button.highlight(true)
        watchForDismissal()
    }

    func close() {
        guard let panel else { return }
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors.removeAll()
        resignObserver.map(NotificationCenter.default.removeObserver)
        resignObserver = nil
        panel.orderOut(nil)
        self.panel = nil
        hosting = nil
        closedAt = .now
        button.highlight(false)
    }

    /// Fits the panel to new content, keeping its top edge where it hangs.
    func resizeToFit() {
        guard let panel, let hosting else { return }
        let size = hosting.fittingSize
        var frame = panel.frame
        frame.origin.y += frame.height - size.height
        frame.size = size
        panel.setFrame(frame, display: true)
    }

    /// Centred under the item and kept on the screen, as Apple's module panels sit.
    static func origin(for size: CGSize, below itemFrame: CGRect, on visibleFrame: CGRect) -> CGPoint {
        let x = min(max(itemFrame.midX - size.width / 2, visibleFrame.minX + gap), visibleFrame.maxX - size.width - gap)
        return CGPoint(x: x, y: itemFrame.minY - gap - size.height)
    }

    /// The glass view's square bounds show past its rounded corners as dark edges, so a container clips it to
    /// the panel's shape.
    static func backdrop(around content: NSView) -> NSView {
        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        glass.contentView = content
        glass.autoresizingMask = [.width, .height]
        let shape = NSView()
        shape.wantsLayer = true
        shape.layer?.cornerRadius = cornerRadius
        shape.layer?.cornerCurve = .continuous
        shape.layer?.masksToBounds = true
        shape.addSubview(glass)
        return shape
    }

    static func makePanel() -> NSPanel {
        let panel = KeyPanel(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The window's shadow outlines the panel in black, with square corners until it catches up with the glass.
        panel.hasShadow = false
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.hidesOnDeactivate = false
        return panel
    }

    private func watchForDismissal() {
        let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            MainActor.assumeIsolated { self?.close() }
            return nil
        }
        eventMonitors = [outside, escape].compactMap(\.self)
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }
}

/// Takes key without activating the helper, so Escape reaches it and a click elsewhere ends it.
private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }
}
