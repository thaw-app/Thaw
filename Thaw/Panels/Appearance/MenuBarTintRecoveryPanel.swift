//
//  MenuBarTintRecoveryPanel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Owns the optional foreground panel without adding one to every appearance.
final class MenuBarTintRecovery {
    private var panel: MenuBarTintRecoveryPanel?
    private var unavailable = false

    func update(owner: NSWindow, path: CGPath, fill: MenuBarTintRecoveryFill?) {
        guard let fill else {
            close()
            return
        }
        if panel == nil, !unavailable {
            panel = MenuBarTintRecoveryPanel(color: fill.color)
            unavailable = panel == nil
        }
        follow(owner)
        panel?.update(frame: owner.frame, path: path, fill: fill)
    }

    /// The overlay moves to the main-menu level on a fullscreen Space, so the recovery moves with it.
    func follow(_ owner: NSWindow) {
        panel?.follow(level: Self.level(above: owner.level), spaces: owner.collectionBehavior)
    }

    /// One level above the overlay, which on the desktop is the status items' own level.
    nonisolated static func level(above ownerLevel: NSWindow.Level) -> NSWindow.Level {
        NSWindow.Level(rawValue: ownerLevel.rawValue + 1)
    }

    func setShown(_ shown: Bool, fading: Bool = false) {
        panel?.setShown(shown, fading: fading)
    }

    /// Hiding is left to setShown, so a redraw can't cut its fade short.
    func noteRedraw(isShown: Bool) {
        if isShown {
            setShown(true)
        }
    }

    func close() {
        panel?.setShown(false)
        panel?.close()
        panel = nil
    }
}

/// macOS can draw a nearly black surface over Thaw's underlay while leaving its
/// menu items at the same window level. Key out only that dark surface; a
/// normal fill above the menu bar would cover the menu text and icons too.
private final class MenuBarTintRecoveryPanel: ScreenDecorationPanel {
    private let backdrop: CALayer
    private let shapeMask = CAShapeLayer()
    private var color: CGColor
    /// What setShown last asked for, which isVisible trails while the panel fades out.
    private var isWanted = false

    init?(color: CGColor) {
        guard let backdrop = (NSClassFromString("CABackdropLayer") as AnyObject?)?
            .perform(NSSelectorFromString("layer"))?.takeUnretainedValue() as? CALayer,
            ["setWindowServerAware:", "setAllowsSubstituteColor:", "setScale:", "setGroupName:", "setAllowsGroupBlending:", "setAllowsInPlaceFiltering:"]
                .allSatisfy({ backdrop.responds(to: NSSelectorFromString($0)) }),
              let filter = Self.makeTintFilter(color: color)
        else {
            return nil
        }
        self.backdrop = backdrop
        self.color = color
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        guard responds(to: NSSelectorFromString("setCanHostLayersInWindowServer:")) else { return nil }

        backgroundColor = NSColor(white: 1, alpha: 0.001)
        isOpaque = false
        hasShadow = false
        animationBehavior = .none
        ignoresMouseEvents = true
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        isMovable = false

        backdrop.setValue(true, forKey: "windowServerAware")
        backdrop.setValue(false, forKey: "allowsSubstituteColor")
        backdrop.setValue(1.0, forKey: "scale")
        shapeMask.fillColor = CGColor(gray: 1, alpha: 1)
        backdrop.mask = shapeMask
        backdrop.setValue(UUID().uuidString, forKey: "groupName")
        backdrop.setValue(true, forKey: "allowsGroupBlending")
        backdrop.setValue(false, forKey: "allowsInPlaceFiltering")

        // The backdrop must read from WindowServer, not from a flattened
        // bitmap of this otherwise empty panel.
        setValue(false, forKey: "canHostLayersInWindowServer")
        let view = NSView()
        view.wantsLayer = true
        view.layerUsesCoreImageFilters = false
        view.layer?.addSublayer(backdrop)
        contentView = view
        setValue(true, forKey: "canHostLayersInWindowServer")
        backdrop.filters = [filter]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func isAccessibilityElement() -> Bool { false }

    func follow(level: NSWindow.Level, spaces: NSWindow.CollectionBehavior) {
        if self.level != level {
            self.level = level
        }
        if collectionBehavior != spaces {
            collectionBehavior = spaces
        }
    }

    /// Shares the underlay's exact path and frame, including moving split pills.
    func update(frame: CGRect, path: CGPath, fill: MenuBarTintRecoveryFill) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if self.frame != frame {
            setFrame(frame, display: false)
            backdrop.frame = CGRect(origin: .zero, size: frame.size)
            shapeMask.frame = backdrop.bounds
        }
        if shapeMask.path != path {
            shapeMask.path = path
        }
        // Mutating an attached filter doesn't notify Core Animation's compositor.
        if color != fill.color, let filter = Self.makeTintFilter(color: fill.color) {
            backdrop.filters = [filter]
            color = fill.color
        }
        backdrop.opacity = fill.opacity
    }

    private static func makeTintFilter(color: CGColor) -> NSObject? {
        guard let channels = color.components,
              let matrix = ThawDarkMenuBarTintMatrix(Float(channels[0]), Float(channels[1]), Float(channels[2])),
              let filter = (NSClassFromString("CAFilter") as AnyObject?)?
                  .perform(NSSelectorFromString("filterWithType:"), with: "colorMatrix")?.takeUnretainedValue() as? NSObject
        else {
            return nil
        }
        filter.setValue(matrix, forKey: "inputColorMatrix")
        filter.setValue(false, forKey: "inputPremultipliedValues")
        return filter
    }

    func setShown(_ shown: Bool, fading: Bool = false) {
        guard shown != isWanted || shown != isVisible else { return }
        isWanted = shown
        if shown {
            if !isVisible {
                alphaValue = 0
                orderFrontRegardless()
                registerAsMenuBarOverlay()
            }
            setLookShown(true, fading: fading)
        } else {
            setLookShown(false, fading: fading) { [weak self] in
                // Shown again, or already taken away, while it faded.
                guard let self, !isWanted, isVisible else { return }
                unregisterAsMenuBarOverlay()
                orderOut(nil)
            }
        }
    }
}

/// The foreground recovery is limited to solid colors in dark appearance.
/// Dark-on-light menus and other tint finishes continue to use the underlay alone.
nonisolated struct MenuBarTintRecoveryFill {
    private static let displayP3 = CGColorSpace(name: CGColorSpace.displayP3)

    let color: CGColor
    let opacity: Float

    init?(configuration: MenuBarAppearancePartialConfiguration, shape: MenuBarShapeKind, isDark: Bool, usesSystemBackground: Bool) {
        guard isDark, !usesSystemBackground, shape != .noShape, configuration.tintKind == .solid,
              configuration.tintOpacity > 0,
              let p3 = Self.displayP3,
              let color = configuration.tintColor.converted(to: p3, intent: .defaultIntent, options: nil)
        else {
            return nil
        }
        self.color = color
        opacity = Float(configuration.tintOpacity)
    }
}
