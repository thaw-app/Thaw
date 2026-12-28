//
//  MenuBarPanelWindow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

/// The clear window a panel under a menu bar item shows in, whose content draws its own glass. It takes
/// clicks and keys without making its app the active one. Thaw's icon pane and Punkto's panel each present
/// it their own way; Punkto compiles this file through a link in packages/Punkto/Sources/PunktoApp/Shared.
class MenuBarPanelWindow: NSPanel {
    static let cornerRadius: CGFloat = 16

    /// Where the panel goes, kept while the content grows or shrinks.
    private(set) var panelFrame: PanelFrame?
    /// The size asked for while the sidebar slides, applied once it lands.
    private var sizeAfterSlide: NSSize?
    /// A smaller size asked for while the content settles, applied once it has.
    private var sizeAfterSettling: NSSize?
    /// Bumped by each settling, so the end of an earlier one does nothing.
    private var settling = 0
    private(set) var isSettling = false
    lazy var slide = PanelSlideAnimator(window: self, landed: { [weak self] in
        guard let self, let size = sizeAfterSlide else { return }
        sizeAfterSlide = nil
        fit(size)
    })

    /// Pinned, the panel stays on screen through Space changes; unpinned, it goes to whichever Space is active.
    var isPinned = false {
        didSet {
            collectionBehavior = Self.collectionBehavior(isPinned: isPinned)
        }
    }

    init(content: NSView) {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        // isFloatingPanel sets its own level, so the level comes after it.
        isFloatingPanel = true
        level = .popUpMenu
        hidesOnDeactivate = false
        // The owner keeps the panel and drops it on close.
        isReleasedWhenClosed = false
        isMovable = false
        isOpaque = false
        backgroundColor = .clear
        // The window's shadow would outline each glass shape in grey.
        hasShadow = false
        // Every click inside the frame is the panel's, the clear space between a sidebar's cards included. Left
        // unset, macOS would pass clicks on clear pixels through until a close first set it.
        ignoresMouseEvents = false
        collectionBehavior = Self.collectionBehavior(isPinned: false)

        contentView = content
        // Pinned, the panel stays on as the Space changes, and the bar may look different over that Space's wallpaper.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(matchMenuBar), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
    }

    /// Control Center's look for a menu bar that is dark or not, and dark where macOS doesn't say, as there.
    static func appearance(menuBarIsDark: Bool?) -> NSAppearance? {
        NSAppearance(named: menuBarIsDark == false ? .aqua : .darkAqua)
    }

    /// Takes the menu bar's own light or dark on the panel's display, as Control Center does, whatever the system's is.
    @objc private func matchMenuBar() {
        guard panelFrame != nil else { return }
        let top = CGPoint(x: frame.midX, y: frame.maxY)
        let screen = NSScreen.screens.first { $0.frame.contains(top) } ?? NSScreen.main
        let display = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        appearance = Self.appearance(menuBarIsDark: display.flatMap(Bridging.isMenuBarDark))
    }

    static func collectionBehavior(isPinned: Bool) -> NSWindow.CollectionBehavior {
        [isPinned ? .canJoinAllSpaces : .moveToActiveSpace, .fullScreenAuxiliary, .transient]
    }

    /// Glass, or a solid surface without it, behind content and clipped to rounded corners, for a window that isn't
    /// a panel, such as Punkto's access guide.
    static func backdrop(around content: NSView, cornerRadius: CGFloat, usesGlass: Bool) -> NSView {
        let backdrop = usesGlass ? glass(around: content, cornerRadius: cornerRadius) : solid(around: content)
        backdrop.autoresizingMask = [.width, .height]
        // The glass view's square bounds otherwise show past its rounded corners as dark edges,
        // so a container clips everything to the panel's shape.
        let shape = NSView()
        shape.wantsLayer = true
        shape.layer?.cornerRadius = cornerRadius
        shape.layer?.cornerCurve = .continuous
        shape.layer?.masksToBounds = true
        shape.addSubview(backdrop)
        return shape
    }

    private static func glass(around content: NSView, cornerRadius: CGFloat) -> NSView {
        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        glass.contentView = content
        return glass
    }

    /// The window background material is opaque and follows light and dark by itself, which a layer's colour doesn't.
    private static func solid(around content: NSView) -> NSView {
        let solid = NSVisualEffectView()
        solid.material = .windowBackground
        solid.state = .active
        content.frame = solid.bounds
        content.autoresizingMask = [.width, .height]
        solid.addSubview(content)
        return solid
    }

    override var canBecomeKey: Bool {
        true
    }

    /// Sets the panel's place and sizes it to the content. Showing it is the caller's.
    func place(_ frame: PanelFrame, size: NSSize) {
        panelFrame = frame
        sizeAfterSlide = nil
        fit(size)
        matchMenuBar()
    }

    /// Resizes to the content, keeping the top edge in place and the panel on screen. While the sidebar
    /// slides, the size waits for it to land.
    func fit(_ size: NSSize) {
        guard let panelFrame, size.width > 0, size.height > 0 else { return }
        guard !slide.isMoving else {
            sizeAfterSlide = size
            return
        }
        if isSettling, size.height < frame.height {
            sizeAfterSettling = size
            return
        }
        sizeAfterSettling = nil
        setFrame(panelFrame.frame(for: size), display: true)
    }

    /// Holds the panel's size while its content animates for duration, as when a card folds: it grows at once but
    /// shrinks only at the end, so nothing moving up is cut off on the way.
    func settle(for duration: Duration) {
        settling += 1
        let current = settling
        isSettling = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: duration)
            guard let self, settling == current else { return }
            isSettling = false
            if let size = sizeAfterSettling {
                fit(size)
            }
        }
    }
}

/// Pins a panel's view to the window's top at a fixed height. A host that resized with the window would jump by
/// half the growth when a card unfolds, since the window grows at once and the views follow.
final class PanelHostFrame: NSView {
    /// More than any screen's height.
    private static let hostHeight: CGFloat = 8192
    private let host: NSView

    init(host: NSView) {
        self.host = host
        super.init(frame: .zero)
        addSubview(host)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool {
        true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        host.frame = NSRect(x: 0, y: 0, width: newSize.width, height: Self.hostHeight)
    }
}

/// Slides a sidebar in from its screen edge and back out, by PanelSlide's plan. Closing gives up input at once
/// and orders the window out at the end; opening again before then turns it around where it is.
@MainActor
final class PanelSlideAnimator {
    private weak var window: NSWindow?
    private let reduceMotion: @MainActor () -> Bool
    private let rightToLeft: @MainActor () -> Bool
    /// Called each time the window comes to rest, in or out.
    private let landed: @MainActor () -> Void
    /// Bumped by each opening and closing, so the end of an earlier one does nothing.
    private var generation = 0
    /// Where the window was when its close began, which an opening that turns it around goes back to.
    private var restingFrame: CGRect?

    private(set) var isMoving = false
    private(set) var isClosing = false

    init(
        window: NSWindow,
        reduceMotion: @escaping @MainActor () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        rightToLeft: @escaping @MainActor () -> Bool = { NSApp.userInterfaceLayoutDirection == .rightToLeft },
        landed: @escaping @MainActor () -> Void = { /* Not every panel waits for the landing. */ }
    ) {
        self.window = window
        self.reduceMotion = reduceMotion
        self.rightToLeft = rightToLeft
        self.landed = landed
    }

    /// Orders the window in with orderIn and slides it to the frame it was placed at. An open window is left as it is.
    func present(orderIn: () -> Void) {
        guard let window else { return }
        guard !window.isVisible || isClosing else {
            orderIn()
            return
        }
        let current = isClosing ? (window.frame, window.alphaValue) : nil
        let final = isClosing ? restingFrame ?? window.frame : window.frame
        if isClosing {
            isClosing = false
            window.ignoresMouseEvents = false
        }
        let plan = PanelSlide.opening(to: final, current: current, rightToLeft: rightToLeft(), reduceMotion: reduceMotion())
        window.setFrame(plan.from, display: false)
        window.alphaValue = plan.fromAlpha
        orderIn()
        run(plan) { /* An opening has nothing to finish. */ }
    }

    /// Slides the window out to its edge, then orders it out and calls finish. A window that isn't shown
    /// finishes at once; a second close while one runs is ignored.
    func dismiss(finish: @escaping @MainActor () -> Void) {
        guard !isClosing else { return }
        guard let window, window.isVisible else {
            finish()
            return
        }
        isClosing = true
        restingFrame = window.frame
        window.ignoresMouseEvents = true
        if window.isKeyWindow {
            // A panel keeps the keyboard until it is ordered out; this hands typing back to the app in front.
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
        let plan = PanelSlide.closing(from: window.frame, alpha: window.alphaValue, rightToLeft: rightToLeft(), reduceMotion: reduceMotion())
        run(plan) { [self, window] in
            isClosing = false
            window.orderOut(nil)
            window.alphaValue = 1
            window.setFrame(plan.from, display: false)
            window.ignoresMouseEvents = false
            finish()
        }
    }

    private func run(_ plan: PanelSlide, then end: @escaping @MainActor () -> Void) {
        guard let window else { return }
        generation += 1
        let generation = generation
        isMoving = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = plan.duration
            context.timingFunction = ThawMotion.softLanding
            window.animator().setFrame(plan.to, display: true)
            window.animator().alphaValue = plan.toAlpha
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == generation else { return }
                self.isMoving = false
                end()
                self.landed()
            }
        }
    }
}
