//
//  CoveredBarPanel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

@MainActor
final class CoveredBarPanel: NSPanel {
    static let coverLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)

    private let onPress: (CGFloat, NSEvent) -> Void
    private let region: CGRect
    private let home: CGRect
    private let limits: CGRect
    private let picture = CALayer()
    let still: CGImage
    private var patches: [CGRect: CALayer] = [:]
    private var isClosed = false

    /// `region` and the x of a press are in global coordinates with the origin at the top left.
    /// A cover belongs to its Space, which macOS moves as one; one that `followsBars` is on every Space.
    init(still: CGImage, region: CGRect, on screen: NSScreen, followsBars: Bool = false, onPress: @escaping (CGFloat, NSEvent) -> Void) {
        self.onPress = onPress
        self.still = still
        self.region = region
        let top = (NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY) - region.minY
        home = CGRect(x: region.minX, y: top - region.height, width: region.width, height: region.height)
        limits = screen.frame
        super.init(contentRect: home, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = Self.coverLevel
        collectionBehavior = followsBars ? [.canJoinAllSpaces, .stationary, .ignoresCycle] : [.managed, .ignoresCycle, .fullScreenNone]
        isReleasedWhenClosed = false
        hasShadow = false
        backgroundColor = .clear
        isOpaque = false
        canHide = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
        let view = NSView(frame: CGRect(origin: .zero, size: home.size))
        view.wantsLayer = true
        view.layer?.masksToBounds = true
        picture.contents = still
        picture.contentsGravity = .resize
        picture.frame = CGRect(origin: .zero, size: home.size)
        view.layer?.addSublayer(picture)
        view.setAccessibilityElement(false)
        contentView = view
        setAccessibilityElement(false)
        setFrame(home, display: true)
    }

    /// `offset` is how far the bar is from its place, to the right and up, or nil while it is gone.
    func follow(_ offset: CGVector?) {
        guard !isClosed else { return }
        guard let offset, case let moved = home.offsetBy(dx: offset.dx, dy: offset.dy), moved.intersects(limits) else {
            if isVisible { orderOut(nil) }
            return
        }
        let cut = CGRect(x: max(moved.minX, limits.minX), y: moved.minY, width: min(moved.maxX, limits.maxX) - max(moved.minX, limits.minX), height: moved.height)
        if frame != cut {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            picture.frame.origin.x = moved.minX - cut.minX
            setFrame(cut, display: false)
            CATransaction.commit()
        }
        if !isVisible { orderFrontRegardless() }
    }

    /// `seat` is in the region's coordinates.
    func show(_ image: CGImage, at seat: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let layer = patches[seat] ?? CALayer()
        layer.contents = image
        layer.contentsGravity = .resize
        layer.frame = CGRect(x: seat.minX - region.minX, y: 0, width: seat.width, height: region.height)
        if patches[seat] == nil {
            patches[seat] = layer
            picture.addSublayer(layer)
        }
        CATransaction.commit()
    }

    /// AppKit keeps ordinary windows out of the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to _: NSScreen?) -> NSRect {
        frameRect
    }

    override func close() {
        isClosed = true
        super.close()
    }

    override var canBecomeKey: Bool {
        false
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown: onPress(frame.minX + event.locationInWindow.x, event)
        default: super.sendEvent(event)
        }
    }
}
