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
            super.mouseDown(with: event)
            tooltipController.cancel()
            pressedAt = event.timestamp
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
            pressedAt = event.timestamp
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
