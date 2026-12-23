//
//  ThawBarMenuBarCover.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel

/// Hides the front app's menus while the Thaw Bar stands in their place, and asks to close the bar when it is
/// clicked, when another app comes to the front, or when a menu of another app opens.
@MainActor
final class ThawBarMenuBarCover {
    /// Global monitors don't report clicks on Thaw's own windows, so the cover reports its own.
    private final class PressView: NSView {
        var onPress: (@MainActor () -> Void)?

        override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
            true
        }

        override func mouseDown(with _: NSEvent) {
            onPress?()
        }

        override func rightMouseDown(with _: NSEvent) {
            onPress?()
        }
    }

    /// Posted to every app when any app starts tracking a menu, also one opened from the keyboard.
    static let menuTrackingBegan = Notification.Name("com.apple.HIToolbox.beginMenuTrackingNotification")

    private(set) var panel: NSPanel?
    private var captureTask: Task<Void, Never>?
    private var dismissals = Set<AnyCancellable>()

    private let appActivations: AnyPublisher<Void, Never>
    private let menuOpenings: AnyPublisher<Void, Never>
    /// Whether one of Thaw's own menus is open, such as an item's menu on the bar.
    private let ownMenus: AnyPublisher<Bool, Never>
    private var isOwnMenuOpen = false
    private var ownMenuClosedAt: ContinuousClock.Instant?

    init(
        appActivations: AnyPublisher<Void, Never> = NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didActivateApplicationNotification).map { _ in /* Only the moment matters. */ }.eraseToAnyPublisher(),
        menuOpenings: AnyPublisher<Void, Never> = DistributedNotificationCenter.default()
            .publisher(for: menuTrackingBegan).map { _ in /* Only the moment matters. */ }.eraseToAnyPublisher(),
        ownMenus: AnyPublisher<Bool, Never> = NotificationCenter.default
            .publisher(for: NSMenu.didBeginTrackingNotification).map { _ in true }
            .merge(with: NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification).map { _ in false })
            .eraseToAnyPublisher()
    ) {
        self.appActivations = appActivations
        self.menuOpenings = menuOpenings
        self.ownMenus = ownMenus
    }

    /// The system's notice of Thaw's own menu can arrive after that menu has closed again.
    private var isNoticeOfOwnMenu: Bool {
        isOwnMenuOpen || ownMenuClosedAt.map { $0.duration(to: .now) < .milliseconds(500) } ?? false
    }

    /// menus is in Core Graphics screen coordinates. fallback fills the cover until capture returns what is
    /// behind the menu bar there.
    func show(
        over menus: CGRect,
        fallback: NSColor,
        capture: @escaping @MainActor (CGRect) async -> CGImage?,
        onDismiss: @escaping @MainActor () -> Void
    ) {
        hide()
        guard let frame = NSScreen.cocoaRect(fromCG: menus) else { return }
        let panel = ApplicationMenuCover.makePanel()
        let content = PressView()
        content.wantsLayer = true
        content.onPress = onDismiss
        panel.contentView = content
        panel.backgroundColor = fallback
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        panel.registerAsMenuBarOverlay()
        self.panel = panel

        ownMenus
            .sink { [weak self] isOpen in
                self?.isOwnMenuOpen = isOpen
                self?.ownMenuClosedAt = isOpen ? nil : .now
            }
            .store(in: &dismissals)
        appActivations
            .receive(on: DispatchQueue.main)
            .sink { onDismiss() }
            .store(in: &dismissals)
        menuOpenings
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard self?.isNoticeOfOwnMenu == false else { return }
                onDismiss()
            }
            .store(in: &dismissals)
        captureTask = Task { [weak panel] in
            let image = await capture(menus)
            guard !Task.isCancelled, let image, let panel, let layer = panel.contentView?.layer else { return }
            layer.contentsGravity = .resize
            layer.contentsScale = panel.backingScaleFactor
            layer.contents = image
        }
    }

    func hide() {
        dismissals.removeAll()
        isOwnMenuOpen = false
        ownMenuClosedAt = nil
        captureTask?.cancel()
        captureTask = nil
        guard let panel else { return }
        panel.unregisterAsMenuBarOverlay()
        panel.orderOut(nil)
        self.panel = nil
    }
}
