//
//  ThawBarItemClickView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Cocoa
import MenuBarModel
import SwiftUI
import ThawUI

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
        /// The item dropped on, and whether on its trailing half.
        var reorderAction: ((MenuBarItem, Bool) -> Void)?
        /// Whether the bar's items run top to bottom.
        var arrangesInColumn = false
        private var commandPress = ThawBarCommandPress()

        /// The name comes from the bar's source, which caches it, so the continuous
        /// updateNSView calls do not leak an NSRunningApplication per tick.
        private lazy var tooltipController = CustomTooltipController(
            text: name,
            view: self
        )
        private var tooltipTrackingArea: NSTrackingArea?
        /// A closing bar can enter the pointer once more, and nothing would take that tooltip down for a long while.
        private var pressedAt: TimeInterval = -.infinity
        private static let pressMemory: TimeInterval = 1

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
            if event.timestamp - pressedAt > Self.pressMemory { tooltipController.scheduleShow(delay: tooltipDelay) }
            onHover(true)
        }

        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            tooltipController.cancel()
            onHover(false)
            onPress(false)
        }

        override func mouseDown(with event: NSEvent) {
            // A Command-drag arranges items instead of moving the panel.
            if event.modifierFlags.contains(.command), reorderAction != nil {
                tooltipController.cancel()
                commandPress.began(at: NSEvent.mouseLocation)
                return
            }
            // The release of an earlier Command-press can have gone elsewhere.
            commandPress = ThawBarCommandPress()
            super.mouseDown(with: event)
            tooltipController.cancel()
            pressedAt = event.timestamp
            leftPress.began(at: NSEvent.mouseLocation)
            Self.diagLog.debug("press(left): began on \(item.logString)")
            onPress(true)
        }

        override func mouseDragged(with event: NSEvent) {
            if commandPress.isActive {
                if commandPress.dragged(to: NSEvent.mouseLocation) {
                    NSCursor.closedHand.set()
                }
                return
            }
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
            pressedAt = event.timestamp
            rightPress.began(at: NSEvent.mouseLocation)
        }

        /// The item menu every Thaw surface offers. See LayoutBarItemMenu.
        var thawMenuProvider: (() -> NSMenu?)?
        var menuOnRightClick = false

        private func thawMenu() -> NSMenu? {
            thawMenuProvider?()
        }

        /// For the keyboard's highlight.
        func showTooltip() {
            guard ProcessInfo.processInfo.systemUptime - pressedAt > Self.pressMemory else { return }
            tooltipController.scheduleShow(delay: 0)
        }

        override func mouseUp(with event: NSEvent) {
            if commandPress.isActive {
                let target = commandPress.isArranging ? arrangingTarget(for: event) : nil
                if commandPress.isArranging {
                    NSCursor.arrow.set()
                }
                let release = commandPress.ended(hasTarget: target != nil, overSelf: bounds.contains(convert(event.locationInWindow, from: nil)))
                if release == .arrange, let (dropTarget, after) = target {
                    reorderAction?(dropTarget.item, after)
                } else if release == .click {
                    leftClickAction()
                }
                return
            }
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
    /// Nil where the bar's items cannot be arranged.
    var reorderAction: ((MenuBarItem, Bool) -> Void)?
    var arrangesInColumn = false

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
        view.reorderAction = reorderAction
        view.arrangesInColumn = arrangesInColumn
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
        nsView.reorderAction = reorderAction
        nsView.arrangesInColumn = arrangesInColumn
    }
}

/// Stays a click until the pointer moves past the threshold, or a Command-click would open nothing.
nonisolated struct ThawBarCommandPress: Equatable {
    enum Release: Equatable {
        case click
        case arrange
        /// Let go away from every item.
        case ignored
    }

    private var press = ThawBarItemPress()
    private(set) var isArranging = false

    var isActive: Bool {
        press.isActive
    }

    mutating func began(at location: CGPoint) {
        press.began(at: location)
        isArranging = false
    }

    /// Returns whether the press now arranges the bar.
    mutating func dragged(to location: CGPoint) -> Bool {
        if press.isActive, !press.isClick(at: location) {
            isArranging = true
        }
        return isArranging
    }

    mutating func ended(hasTarget: Bool, overSelf: Bool) -> Release {
        defer {
            press.ended()
            isArranging = false
        }
        guard press.isActive else { return .ignored }
        if isArranging {
            if hasTarget {
                return .arrange
            }
            // Dragged off and back onto the item: the click it began as.
            return overSelf ? .click : .ignored
        }
        return .click
    }

    /// Whether a release at point lands after the item: its lower half in a column, its trailing half in a row.
    static func isAfter(_ point: CGPoint, in bounds: CGRect, column: Bool, flipped: Bool) -> Bool {
        guard column else { return point.x > bounds.midX }
        return flipped ? point.y > bounds.midY : point.y < bounds.midY
    }
}

extension ThawBarItemClickView.Represented {
    /// Also whether the release was on the half that comes after it.
    func arrangingTarget(for event: NSEvent) -> (ThawBarItemClickView.Represented, Bool)? {
        guard let content = window?.contentView else { return nil }
        // hitTest takes a point in the superview's coordinates, and the content view itself is flipped.
        var view = content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)
        while let candidate = view, !(candidate is ThawBarItemClickView.Represented) {
            view = candidate.superview
        }
        guard let target = view as? ThawBarItemClickView.Represented, target !== self else { return nil }
        let point = target.convert(event.locationInWindow, from: nil)
        return (target, ThawBarCommandPress.isAfter(point, in: target.bounds, column: arrangesInColumn, flipped: target.isFlipped))
    }
}
