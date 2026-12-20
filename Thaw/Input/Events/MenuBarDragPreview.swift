//
//  MenuBarDragPreview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawCapture

/// One press, not one hold of Command. MenuBarAgent can draw the same item on
/// one drag and move a fully transparent window on the next.
@MainActor
final class MenuBarDragPreview {
    private var source: Task<MenuBarItemGlyphCapture?, Never>?
    private var preview: Task<Void, Never>?
    private var panel: NSPanel?

    /// A recent seat can outlive its item. Never pair its pixels with a different item's cached icon.
    nonisolated static func source(
        at point: CGPoint, item: MenuBarItem?, seat: (windowID: CGWindowID, bounds: CGRect)?
    ) -> (tag: MenuBarItemTag, bounds: CGRect)? {
        guard let item else { return nil }
        if let seat, seat.windowID != item.windowID { return nil }
        let bounds = seat?.bounds ?? item.bounds
        guard bounds.contains(point) else { return nil }
        return (item.tag, bounds)
    }

    /// Read the seat before the system lifts the icon and its neighbors slide across.
    func prepare(displayID: CGDirectDisplayID, bounds: CGRect, cached: MenuBarItemGlyphCapture?) {
        source = Task {
            let seat = await ScreenCapture.withOneshotCaptureTicket {
                await MenuBarCaptureServiceClient.liveGeometry.captureDragSource(displayID: displayID, bounds: bounds)
            }
            return Self.sourceImage(seat: seat, cached: cached)
        }
    }

    static func sourceImage(seat: ScreenCapture.MenuBarHostingCapture?, cached: MenuBarItemGlyphCapture?) -> MenuBarItemGlyphCapture? {
        if let seat, !seat.image.isTransparent() {
            return MenuBarItemGlyphCapture(cgImage: seat.image, scale: seat.scale)
        }
        guard let cached, !cached.isEffectivelyBlank else { return nil }
        return cached
    }

    func move() {
        guard let source else { return }
        if let panel {
            followPointer(panel)
            return
        }
        guard preview == nil else { return }
        preview = Task { [weak self] in
            guard let image = await source.value,
                  let id = await Self.replacementWindowID(whilePressed: {
                      CGEventSource.buttonState(.combinedSessionState, button: .left)
                  }, sample: {
                      await ScreenCapture.withOneshotCaptureTicket {
                          await MenuBarCaptureServiceClient.liveGeometry.dragPreview()
                      }
                  }) else { return }
            self?.show(image)
            // Escape can dismiss the drag window before the button comes up.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                if !CGEventSource.buttonState(.combinedSessionState, button: .left) || !Bridging.isWindowOnScreen(id) {
                    self?.stop()
                    return
                }
            }
        }
    }

    /// A slow move may send several mouse-dragged events before macOS lifts the icon.
    /// Retry a failed capture once per press, but never sample a visible preview again.
    static func replacementWindowID(
        whilePressed: () -> Bool,
        sample: () async -> ScreenCapture.DragPreview?
    ) async -> CGWindowID? {
        var canRetry = true
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(45))
            guard !Task.isCancelled, whilePressed() else { return nil }
            let preview = await sample()
            guard !Task.isCancelled, whilePressed() else { return nil }
            switch preview {
            case .awaitingWindow: continue
            case let .empty(id): return id
            case .visible: return nil
            case nil:
                guard canRetry else { return nil }
                canRetry = false
            }
        }
        return nil
    }

    func stop() {
        source?.cancel()
        source = nil
        preview?.cancel()
        preview = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func show(_ capture: MenuBarItemGlyphCapture) {
        let size = capture.pointSize
        let panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.hasShadow = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.contentView = NSImageView(image: NSImage(cgImage: capture.cgImage, size: size))
        self.panel = panel
        followPointer(panel)
        panel.orderFrontRegardless()
    }

    private func followPointer(_ panel: NSPanel) {
        let point = NSEvent.mouseLocation
        panel.setFrameOrigin(CGPoint(x: point.x - panel.frame.width / 2, y: point.y - panel.frame.height / 2))
    }
}
