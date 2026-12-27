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
    /// Finds the window for an item's menu in a row outside a Thaw Bar.
    var menuAnchor: ThawBarMenuAnchor?

    let entry: ThawBarEntry
    let section: MenuBarSectionName
    let displayID: CGDirectDisplayID
    /// The menu bar height glyphs fit to, and the Thaw Bar's item size.
    let sizing: ThawBarItemSize
    /// The name under the item, when the bar shows names, and the height its row keeps for pictures.
    var label: ThawBarItemLabel?
    var glyphRowHeight: CGFloat = 0
    /// Set when the item is a row of the list.
    var listStyle: ThawBarItemListStyle?
    let tooltipDelay: TimeInterval
    let displayImage: MenuBarItemDisplayImage?
    /// Whether the keyboard has highlighted this item.
    var isKeyboardFocused = false
    /// Changes when Return or Space asks the highlighted item to click.
    var activationRequest = 0
    /// Told when the pointer enters or leaves this item, so the bar's one highlight can follow it.
    var onHoverChange: (Bool) -> Void = { _ in /* An item drawn on its own has no highlight to move. */ }
    /// Told when a press starts or ends.
    var onPressChange: (Bool) -> Void = { _ in /* As above. */ }
    var moves: [ThawBarMove] = []
    var onMove: (ThawBarMove) -> Void = { _ in /* Offered only with moves. */ }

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
        return { [source, menuAnchor, weak host, weak panel] in
            guard let host else {
                return
            }
            let clickStartTime = ContinuousClock.now
            ThawBarItemView.diagLog.debug("click(\(button == .left ? "left" : "right")): user clicked \(entry.item.logString)")
            let panel = panel
            panel?.noteClick(onItemAt: frameInPanel)
            if source.keepsBarOpen(for: entry) {
                // VoiceOver's Right-click shows a folder's menu, as a right-click with the mouse does.
                guard button == .left else { return ThawBarPanel.showMenu(source.menu(for: entry), under: frameInPanel, in: panel?.contentView ?? menuAnchor?.view?.window?.contentView) }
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

    private var reorderAction: ((MenuBarItem, Bool) -> Void)? {
        guard source.canReorder else { return nil }
        let entry = self.entry
        return { [source] target, after in
            let moved = source.reorder(entry, nextTo: ThawBarEntry(item: target), after: after)
            ThawBarItemView.diagLog.debug("reorder: \(entry.item.logString) \(after ? "after" : "before") \(target.logString), taken: \(moved)")
        }
    }

    /// Pressed in, lifted while highlighted, or at rest. Reduce Motion drops the lift.
    var glyphScale: CGFloat {
        if isPressed {
            return 0.96
        }
        return isHighlighted && !reduceMotion ? 1.12 : 1.0
    }

    /// The name stays still while the picture lifts, and the badge stays on the picture.
    private var showsName: Bool {
        label != nil || listStyle != nil
    }

    var body: some View {
        let badge = source.badge(for: entry)
        let isOpen = source.isOpen(entry)
        if let image = displayImage {
            face(image, badge: badge)
                .contentShape(Rectangle())
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frameInPanel = $0 }
                .background {
                    // An open folder keeps its own fill while the bar's highlight moves on.
                    if isOpen {
                        Color.clear.thawGlass(
                            .selection(.accentColor, strength: .selected),
                            in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
                        )
                    }
                }
                // The bar draws the highlight behind the items; inside the scale, so it grows with the glyph.
                .thawHighlightTarget(entry.item.uniqueIdentifier)
                // A stronger lift than the 1.02 row token, for the small glyph.
                // Only the pointer springs it; arrow keys and presses show at once.
                .scaleEffect(showsName ? 1 : glyphScale)
                .thawAnimation(ThawMotion.interactive, value: isHovered)
                .overlay(alignment: .topTrailing) {
                    if !showsName {
                        badgeView(badge)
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
                        name: source.tooltip(for: entry),
                        tooltipDelay: tooltipDelay,
                        leftClickAction: leftClickAction,
                        rightClickAction: rightClickAction,
                        onHover: { hovering in
                            isHovered = hovering
                            onHoverChange(hovering)
                        },
                        thawMenuProvider: thawMenuProvider,
                        menuOnRightClick: source.keepsBarOpen(for: entry),
                        onPress: {
                            isPressed = $0
                            onPressChange($0)
                        },
                        reorderAction: reorderAction,
                        arrangesInColumn: moves.contains(.down)
                    )
                }
                // The source caches names: an app's name mints an NSRunningApplication
                // per call, faster than the autorelease pool drains here.
                .accessibilityLabel(source.tooltip(for: entry))
                .accessibilityValue(badge ?? "")
                .accessibilityAddTraits(.isButton)
                .thawSelectionCue(isSelected: isOpen, in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous))
                .accessibilityAction(.default, leftClickAction)
                .accessibilityAction(named: "Click", leftClickAction)
                .accessibilityAction(named: "Right-click", rightClickAction)
                .accessibilityAction(.showMenu) {
                    ThawBarPanel.showMenu(source.menu(for: entry), under: frameInPanel, in: panel?.contentView ?? menuAnchor?.view?.window?.contentView)
                }
                .accessibilityActions {
                    ForEach(moves, id: \.self) { move in
                        Button(move.actionName) { onMove(move) }
                    }
                }
        }
    }
}
