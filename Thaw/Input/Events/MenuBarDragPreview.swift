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
    private var lastMove = ContinuousClock.now
    private let isPressed: () -> Bool
    private let sample: () async -> ScreenCapture.DragPreview?

    /// About three seconds of pointer movement without a drag window.
    static let awaitingLimit = 66

    init(
        isPressed: @escaping () -> Bool = { CGEventSource.buttonState(.combinedSessionState, button: .left) },
        sample: @escaping () async -> ScreenCapture.DragPreview? = MenuBarDragPreview.sampleDragPreview
    ) {
        self.isPressed = isPressed
        self.sample = sample
    }

    /// A recent seat can outlive its item. Never pair its pixels with a different item's cached icon.
    /// Without a seat the item's frame is rebased to the pointer's display, like the hit test that found it.
    nonisolated static func source(
        at point: CGPoint,
        item: MenuBarItem?,
        seat: (windowID: CGWindowID, bounds: CGRect)?,
        display: (destination: CGRect?, all: [CGRect], laneMinX: CGFloat?) = (nil, [], nil)
    ) -> (tag: MenuBarItemTag, bounds: CGRect)? {
        guard let item else { return nil }
        if let seat, seat.windowID != item.windowID { return nil }
        guard let bounds = seat?.bounds ?? MirroredBarGeometry.drawnFrame(
            item.bounds, on: display.destination, displayBounds: display.all, laneMinX: display.laneMinX
        ), bounds.contains(point) else { return nil }
        return (item.tag, bounds)
    }

    /// Read the seat before the system lifts the icon and its neighbors slide across.
    func prepare(displayID: CGDirectDisplayID, bounds: CGRect, cached: MenuBarItemGlyphCapture?) {
        prepare(cached: cached) {
            await ScreenCapture.withOneshotCaptureTicket {
                await MenuBarCaptureServiceClient.liveGeometry.captureDragSource(displayID: displayID, bounds: bounds)
            }
        }
    }

    func prepare(cached: MenuBarItemGlyphCapture?, readSeat: @escaping () async -> ScreenCapture.MenuBarHostingCapture?) {
        source = Task { await Self.sourceImage(seat: readSeat(), cached: cached) }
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
        lastMove = .now
        if let panel {
            followPointer(panel)
            return
        }
        guard preview == nil else { return }
        preview = Task { [weak self, isPressed, sample] in
            guard let image = await source.value,
                  let id = await Self.replacementWindowID(
                      whilePressed: isPressed,
                      isMoving: { self?.hasJustMoved ?? false },
                      sample: sample
                  )
            else { return }
            self?.show(image)
            // Escape can dismiss the drag window before the button comes up.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                if !isPressed() || !Bridging.isWindowOnScreen(id) {
                    self?.stop()
                    return
                }
            }
        }
    }

    private var hasJustMoved: Bool {
        ContinuousClock.now - lastMove < .seconds(1)
    }

    static func sampleDragPreview() async -> ScreenCapture.DragPreview? {
        await ScreenCapture.withOneshotCaptureTicket {
            await MenuBarCaptureServiceClient.liveGeometry.dragPreview()
        }
    }

    /// A slow move may send several mouse-dragged events before macOS lifts the icon.
    /// Retry a failed capture once per press, but never sample a visible preview again.
    /// A held press asks nothing while the pointer rests, and a press that never gets a drag window stops asking.
    static func replacementWindowID(
        whilePressed: () -> Bool,
        isMoving: () -> Bool = { true },
        awaitingLimit: Int = awaitingLimit,
        sample: () async -> ScreenCapture.DragPreview?
    ) async -> CGWindowID? {
        var canRetry = true
        var awaited = 0
        while !Task.isCancelled, awaited < awaitingLimit {
            try? await Task.sleep(for: .milliseconds(45))
            guard !Task.isCancelled, whilePressed() else { return nil }
            guard isMoving() else { continue }
            let preview = await sample()
            guard !Task.isCancelled, whilePressed() else { return nil }
            switch preview {
            case .awaitingWindow: awaited += 1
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
