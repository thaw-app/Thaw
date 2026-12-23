//
//  ThawBarItemViews.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import SwiftUI
import ThawUI

// MARK: - ThawBarItemView

struct ThawBarItemView: View {
    private static let diagLog = DiagLog(category: "ThawBar.ItemView")

    let source: any ThawBarSource
    let host: any ThawBarHost
    /// The bar the item is on, which a click waits to close before opening the item.
    weak var panel: ThawBarPanel?

    let entry: ThawBarEntry
    let section: MenuBarSectionName
    let displayID: CGDirectDisplayID
    /// The menu bar height glyphs fit to, and the Thaw Bar's item size.
    let sizing: ThawBarItemSize
    let tooltipDelay: TimeInterval
    let displayImage: MenuBarItemDisplayImage?
    /// Whether the keyboard has highlighted this item.
    var isKeyboardFocused = false
    /// Changes when Return or Space asks the highlighted item to click.
    var activationRequest = 0
    /// Told when the pointer enters this item, so the keyboard highlight can
    /// give way to it.
    var onPointerEntered: () -> Void = { /* Items outside a keyboard-driven list have no highlight to clear. */ }

    @State private var isHovered = false
    @State private var isPressed = false
    @State private var frameInPanel = CGRect.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Hover and keyboard highlight look the same: both say "this one".
    private var isHighlighted: Bool {
        isHovered || isKeyboardFocused
    }

    private var leftClickAction: () -> Void {
        clickAction(with: .left)
    }

    private var rightClickAction: () -> Void {
        clickAction(with: .right)
    }

    /// Built when Option-right-click happens; nil leaves the click to the item's app.
    var thawMenuProvider: () -> NSMenu? {
        let entry = self.entry
        return { [source] in
            source.menu(for: entry)
        }
    }

    func clickAction(with button: CGMouseButton) -> () -> Void {
        // Bind the values out of self before the closure: reading self.entry
        // inside it would retain the view and defeat the weak host capture.
        let entry = self.entry
        let section = self.section
        let displayID = self.displayID
        let frameInPanel = self.frameInPanel
        return { [source, weak host, weak panel] in
            guard let host else {
                return
            }
            let clickStartTime = ContinuousClock.now
            ThawBarItemView.diagLog.debug("click(\(button == .left ? "left" : "right")): user clicked \(entry.item.logString)")
            let panel = panel
            panel?.noteClick(onItemAt: frameInPanel)
            if source.keepsBarOpen(for: entry) {
                // VoiceOver's Right-click shows a folder's menu, as a right-click with the mouse does.
                guard button == .left else { return ThawBarPanel.showMenu(source.menu(for: entry), under: frameInPanel, on: panel) }
                Task { await source.open(entry, with: button, on: displayID) }
                return
            }
            host.hideSection(section, closing: panel)
            Task {
                // Wait for the panel to close (KVO on isVisible) before
                // checking item visibility.
                await panel?.waitUntilClosed(timeout: .milliseconds(200))
                let opened = await source.open(entry, with: button, on: displayID)
                let (seconds, attoseconds) = clickStartTime.duration(to: .now).components
                let milliseconds = Int(Double(seconds) * 1000 + Double(attoseconds) / 1_000_000_000_000_000)
                ThawBarItemView.diagLog.debug("click(\(button == .left ? "left" : "right")): completed in \(milliseconds)ms, opened: \(opened) (macOS 27 concealed-item path)")
            }
        }
    }

    /// Pressed in, lifted while highlighted, or at rest. Reduce Motion drops the lift.
    private var glyphScale: CGFloat {
        if isPressed {
            return 0.96
        }
        return isHighlighted && !reduceMotion ? 1.12 : 1.0
    }

    var body: some View {
        let badge = source.badge(for: entry)
        let isOpen = source.isOpen(entry)
        if let image = displayImage {
            // Colour icons keep their own colours so they stay recognizable;
            // single-ink captures take the bar's ink, since the bar they were
            // cropped from can be the opposite brightness of this one.
            MenuBarItemGlyph(
                image: image,
                fittingHeight: sizing.fittingHeight,
                reinksCaptures: true,
                trimsCapturePadding: sizing.trimsCapturePadding,
                drawnSize: sizing.glyphSize(for: image)
            )
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frameInPanel = $0 }
            .background {
                if isHighlighted || isPressed || isOpen {
                    Color.clear.thawGlass(
                        .selection(.accentColor, strength: isPressed || isOpen ? .selected : .hover),
                        in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
                    )
                }
            }
            // Stronger lift than the 1.02 row token for the small glyph. Reduce
            // Motion drops the lift and leaves the hover wash. Only the pointer
            // springs it; arrow keys move the highlight at once, and a press shows at once.
            .scaleEffect(glyphScale)
            .thawAnimation(ThawMotion.interactive, value: isHovered)
            .overlay(alignment: .topTrailing) {
                if let badge {
                    ThawBarItemBadge(label: badge)
                        .offset(x: 4, y: -4)
                }
            }
            .onChange(of: activationRequest) {
                if isKeyboardFocused {
                    leftClickAction()
                }
            }
            .overlay {
                ThawBarItemClickView(
                    item: entry.item,
                    name: source.name(for: entry),
                    tooltipDelay: tooltipDelay,
                    leftClickAction: leftClickAction,
                    rightClickAction: rightClickAction,
                    onHover: { hovering in
                        isHovered = hovering
                        if hovering {
                            onPointerEntered()
                        }
                    },
                    thawMenuProvider: thawMenuProvider,
                    menuOnRightClick: source.keepsBarOpen(for: entry),
                    onPress: { isPressed = $0 }
                )
            }
            // The source caches names: an app's name mints an NSRunningApplication
            // per call, faster than the autorelease pool drains here.
            .accessibilityLabel(source.name(for: entry))
            .accessibilityValue(badge ?? "")
            .accessibilityAddTraits(.isButton)
            .thawSelectionCue(isSelected: isOpen, in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous))
            .accessibilityAction(.default, leftClickAction)
            .accessibilityAction(named: "Click", leftClickAction)
            .accessibilityAction(named: "Right-click", rightClickAction)
        }
    }
}

// MARK: - ThawBarItemBadge

/// An app's badge, drawn as the Dock draws it: white text on a red capsule.
public struct ThawBarItemBadge: View {
    let label: String

    public init(label: String) {
        self.label = label
    }

    public var body: some View {
        Text(label)
            .font(ThawType.micro)
            .fontWeight(.semibold)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
            .frame(minWidth: 13, minHeight: 13)
            .background(Capsule().fill(.red))
            .fixedSize()
            .accessibilityHidden(true)
    }
}

// MARK: - ThawBarItemClickView

struct ThawBarItemClickView: NSViewRepresentable {
    final class Represented: NSView {
        private static let diagLog = DiagLog(category: "ThawBar.ItemView")

        var item: MenuBarItem
        /// The item's name, shown in its tooltip.
        var name: String
        var tooltipDelay: TimeInterval

        var leftClickAction: () -> Void
        var rightClickAction: () -> Void
        var onHover: (Bool) -> Void

        private var leftPress = ThawBarItemPress()
        private var rightPress = ThawBarItemPress()
        /// Told when a press starts, and when it ends or turns into a drag of the panel.
        var onPress: (Bool) -> Void = { _ in /* Set by the SwiftUI side. */ }

        /// The name comes from the bar's source, which caches it, so the continuous
        /// updateNSView calls do not leak an NSRunningApplication per tick.
        private lazy var tooltipController = CustomTooltipController(
            text: name,
            view: self
        )
        private var tooltipTrackingArea: NSTrackingArea?

        init(
            item: MenuBarItem,
            name: String,
            tooltipDelay: TimeInterval,
            leftClickAction: @escaping () -> Void,
            rightClickAction: @escaping () -> Void,
            onHover: @escaping (Bool) -> Void
        ) {
            self.item = item
            self.name = name
            self.tooltipDelay = tooltipDelay
            self.leftClickAction = leftClickAction
            self.rightClickAction = rightClickAction
            self.onHover = onHover
            super.init(frame: .zero)
        }

        func update(
            item: MenuBarItem,
            name: String,
            tooltipDelay: TimeInterval,
            leftClickAction: @escaping () -> Void,
            rightClickAction: @escaping () -> Void,
            onHover: @escaping (Bool) -> Void
        ) {
            self.item = item
            self.name = name
            self.tooltipDelay = tooltipDelay
            self.leftClickAction = leftClickAction
            self.rightClickAction = rightClickAction
            self.onHover = onHover
            tooltipController.text = name
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tooltipTrackingArea {
                removeTrackingArea(tooltipTrackingArea)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            tooltipTrackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            super.mouseEntered(with: event)
            tooltipController.scheduleShow(delay: tooltipDelay)
            onHover(true)
        }

        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            tooltipController.cancel()
            onHover(false)
            onPress(false)
        }

        override func mouseDown(with event: NSEvent) {
            super.mouseDown(with: event)
            tooltipController.cancel()
            leftPress.began(at: NSEvent.mouseLocation)
            Self.diagLog.debug("press(left): began on \(item.logString)")
            onPress(true)
        }

        override func mouseDragged(with event: NSEvent) {
            super.mouseDragged(with: event)
            if leftPress.isActive, !leftPress.isClick(at: NSEvent.mouseLocation) {
                onPress(false)
            }
        }

        override func rightMouseDown(with event: NSEvent) {
            // Option-right-click is Thaw's own menu for the item; a plain
            // right-click still goes to the app's secondary menu, for an item that has an app.
            if menuOnRightClick || event.modifierFlags.contains(.option), let menu = thawMenu() {
                tooltipController.cancel()
                NSMenu.popUpContextMenu(menu, with: event, for: self)
                return
            }
            super.rightMouseDown(with: event)
            tooltipController.cancel()
            rightPress.began(at: NSEvent.mouseLocation)
        }

        /// The item menu every Thaw surface offers. See LayoutBarItemMenu.
        var thawMenuProvider: (() -> NSMenu?)?
        var menuOnRightClick = false

        private func thawMenu() -> NSMenu? {
            thawMenuProvider?()
        }

        override func mouseUp(with event: NSEvent) {
            super.mouseUp(with: event)
            let pressBegan = leftPress.isActive
            let isClick = leftPress.isClick(at: NSEvent.mouseLocation)
            leftPress.ended()
            onPress(false)
            if isClick {
                leftClickAction()
            } else {
                // Says why a press that reached the item opened nothing.
                Self.diagLog.debug("press(left): released on \(item.logString) without a click (press began here: \(pressBegan))")
            }
        }

        override func rightMouseUp(with event: NSEvent) {
            super.rightMouseUp(with: event)
            let isClick = rightPress.isClick(at: NSEvent.mouseLocation)
            rightPress.ended()
            if isClick {
                rightClickAction()
            }
        }
    }

    let item: MenuBarItem
    let name: String
    let tooltipDelay: TimeInterval

    let leftClickAction: () -> Void
    let rightClickAction: () -> Void
    let onHover: (Bool) -> Void

    /// Builds Thaw's item menu on demand. Nil where no app state is at hand.
    var thawMenuProvider: (() -> NSMenu?)?
    var menuOnRightClick = false
    var onPress: (Bool) -> Void = { _ in /* Callers without a pressed look ignore presses. */ }

    func makeNSView(context _: Context) -> Represented {
        let view = Represented(
            item: item,
            name: name,
            tooltipDelay: tooltipDelay,
            leftClickAction: leftClickAction,
            rightClickAction: rightClickAction,
            onHover: onHover
        )
        view.thawMenuProvider = thawMenuProvider
        view.menuOnRightClick = menuOnRightClick
        view.onPress = onPress
        return view
    }

    func updateNSView(_ nsView: Represented, context _: Context) {
        // Keep the backing NSView in sync with SwiftUI updates; tooltip text,
        // tooltip timing, and click handlers can all change after creation.
        nsView.update(
            item: item,
            name: name,
            tooltipDelay: tooltipDelay,
            leftClickAction: leftClickAction,
            rightClickAction: rightClickAction,
            onHover: onHover
        )
        nsView.thawMenuProvider = thawMenuProvider
        nsView.menuOnRightClick = menuOnRightClick
        nsView.onPress = onPress
    }
}
