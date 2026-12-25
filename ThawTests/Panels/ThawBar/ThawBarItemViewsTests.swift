//
//  ThawBarItemViewsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
@testable import ThawBar

/// A Thaw Bar item's click surface and glyph, driven with synthetic events and never clicking a real item.
@MainActor
@Suite("Thaw Bar item views", .serialized, .scratchDefaults)
struct ThawBarItemViewsTests {
    private typealias World = LayoutEditorWorld

    /// Counts what the click surface reports.
    @MainActor
    private final class Calls {
        var left = 0
        var right = 0
        var hovers = [Bool]()
        var menuRequests = 0
    }

    private func clickView(_ calls: Calls, item: MenuBarItem = World.item("Alpha")) -> (ThawBarItemClickView.Represented, NSWindow) {
        let view = ThawBarItemClickView.Represented(
            item: item,
            name: "Alpha",
            tooltipDelay: 60,
            leftClickAction: { calls.left += 1 },
            rightClickAction: { calls.right += 1 },
            onHover: { calls.hovers.append($0) }
        )
        view.thawMenuProvider = {
            calls.menuRequests += 1
            return nil
        }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 40, height: 40), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        return (view, window)
    }

    private func mouse(_ type: NSEvent.EventType, in window: NSWindow, flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type,
            location: NSPoint(x: 20, y: 20),
            modifierFlags: flags,
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ))
    }

    private func entered(in window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.enterExitEvent(
            with: .mouseEntered,
            location: NSPoint(x: 20, y: 20),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            trackingNumber: 0,
            userData: nil
        ))
    }

    @Test("A quick press and release clicks with the matching button")
    func quickPressClicks() throws {
        let calls = Calls()
        let (view, window) = clickView(calls)
        try view.mouseDown(with: mouse(.leftMouseDown, in: window))
        try view.mouseUp(with: mouse(.leftMouseUp, in: window))
        #expect(calls.left == 1)
        #expect(calls.right == 0)

        try view.rightMouseDown(with: mouse(.rightMouseDown, in: window))
        try view.rightMouseUp(with: mouse(.rightMouseUp, in: window))
        #expect(calls.right == 1)
        #expect(calls.menuRequests == 0, "a plain right click goes to the app's own menu")
    }

    @Test("A Command-click on an item that can be arranged still clicks it, and arranges nothing")
    func commandClickClicks() throws {
        let calls = Calls()
        let (view, window) = clickView(calls)
        var reorders = 0
        view.reorderAction = { _, _ in reorders += 1 }
        try view.mouseDown(with: mouse(.leftMouseDown, in: window, flags: .command))
        try view.mouseUp(with: mouse(.leftMouseUp, in: window, flags: .command))
        #expect(calls.left == 1)
        #expect(reorders == 0)
    }

    @Test("A Command-press that was never released does not take over the next plain click")
    func plainClickAfterLostCommandPress() throws {
        let calls = Calls()
        let (view, window) = clickView(calls)
        var presses = [Bool]()
        view.reorderAction = { _, _ in Issue.record("a plain click arranged the bar") }
        view.onPress = { presses.append($0) }
        try view.mouseDown(with: mouse(.leftMouseDown, in: window, flags: .command))
        try view.mouseDown(with: mouse(.leftMouseDown, in: window))
        try view.mouseUp(with: mouse(.leftMouseUp, in: window))
        #expect(calls.left == 1)
        #expect(presses == [true, false])
    }

    @Test("A release with no press before it is not a click")
    func releaseWithoutPress() throws {
        let calls = Calls()
        let (view, window) = clickView(calls)
        try view.mouseUp(with: mouse(.leftMouseUp, in: window))
        try view.rightMouseUp(with: mouse(.rightMouseUp, in: window))
        #expect(calls.left == 0)
        #expect(calls.right == 0)
    }

    @Test("Option right click asks for Thaw's menu, and falls back to the app's when there is none")
    func optionRightClickAsksForThawsMenu() throws {
        let calls = Calls()
        let (view, window) = clickView(calls)
        try view.rightMouseDown(with: mouse(.rightMouseDown, in: window, flags: .option))
        #expect(calls.menuRequests == 1)
        try view.rightMouseUp(with: mouse(.rightMouseUp, in: window))
        #expect(calls.right == 1)
    }

    @Test("Hovering reports entering and leaving, and tracking follows the bounds")
    func hoverIsReported() throws {
        let calls = Calls()
        let (view, window) = clickView(calls)
        view.updateTrackingAreas()
        view.updateTrackingAreas()
        #expect(view.trackingAreas.count == 1, "the old tracking area is replaced, not stacked")
        #expect(view.trackingAreas.first?.rect == view.bounds)
        let event = try entered(in: window)
        view.mouseEntered(with: event)
        view.mouseExited(with: event)
        #expect(calls.hovers == [true, false])
    }

    @Test("An update swaps the handlers the next click uses")
    func updateSwapsHandlers() throws {
        let calls = Calls()
        let replacement = Calls()
        let (view, window) = clickView(calls)
        view.update(
            item: World.item("Beta"),
            name: "Beta",
            tooltipDelay: 30,
            leftClickAction: { replacement.left += 1 },
            rightClickAction: { replacement.right += 1 },
            onHover: { replacement.hovers.append($0) }
        )
        try view.mouseDown(with: mouse(.leftMouseDown, in: window))
        try view.mouseUp(with: mouse(.leftMouseUp, in: window))
        #expect(calls.left == 0)
        #expect(replacement.left == 1)
        #expect(view.tooltipDelay == 30)
        #expect(view.item.title == "Beta")
    }

    @Test("An app icon is as tall as the item pictures beside it, then takes the item size", arguments: [30.0, 37.0])
    func appIconMatchesPictures(barHeight: Double) {
        let icon = NSImage(size: NSSize(width: 32, height: 32))
        // Pictures are crops of a 24 pt status item, on a plain and a notched bar alike.
        #expect(ThawBarItemSize(fittingHeight: barHeight).glyphSize(for: .icon(icon)) == CGSize(width: 24, height: 24))
        let small = ThawBarItemSize(fittingHeight: barHeight, scale: 0.6, displayScale: 2)
        // 60% of 24 pt is 14.4 pt, which lands on 29 pixels at 2x: 14.5 pt.
        #expect(small.glyphSize(for: .icon(icon)) == CGSize(width: 14.5, height: 14.5))
        let large = ThawBarItemSize(fittingHeight: barHeight, scale: 2, displayScale: 2)
        #expect(large.glyphSize(for: .icon(icon)) == CGSize(width: 48, height: 48))
    }

    @Test("An app icon never grows past a shorter row")
    func appIconFitsAShortRow() {
        let icon = NSImage(size: NSSize(width: 32, height: 32))
        #expect(ThawBarItemSize(fittingHeight: 20).glyphSize(for: .icon(icon)) == CGSize(width: 20, height: 20))
    }

    /// Alpha's item view in a hidden-section bar.
    private func itemView(
        in world: World,
        _ displayImage: MenuBarItemDisplayImage?,
        sizing: ThawBarItemSize = ThawBarItemSize(fittingHeight: 22),
        focused: Bool = false
    ) -> ThawBarItemView {
        ThawBarItemView(
            source: ThawBarItemSource(appState: world.appState, section: .hidden),
            host: ThawBarAppHost(appState: world.appState),
            entry: ThawBarEntry(item: World.item("Alpha")),
            section: .hidden,
            displayID: CGMainDisplayID(),
            sizing: sizing,
            tooltipDelay: 60,
            displayImage: displayImage,
            isKeyboardFocused: focused
        )
    }

    /// A 32 pt app icon with a 64 and a 256 pixel version, as app icons ship several.
    private func appIcon() throws -> NSImage {
        let icon = NSImage(size: NSSize(width: 32, height: 32))
        for pixels in [64, 256] {
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            bitmap.size = icon.size
            icon.addRepresentation(bitmap)
        }
        return icon
    }

    private func subviews<T: NSView>(of type: T.Type, in view: NSView) -> [T] {
        view.subviews.flatMap { ($0 as? T).map { [$0] } ?? subviews(of: type, in: $0) }
    }

    /// The points wide each bitmap SwiftUI handed Core Animation for a layer of the given size can cover at full sharpness.
    private func bitmapWidths(in layer: CALayer, drawnAt size: CGSize) -> [CGFloat] {
        var widths = [CGFloat]()
        if layer.bounds.size == size, let contents = layer.contents, CFGetTypeID(contents as CFTypeRef) == CGImage.typeID {
            widths.append(CGFloat(unsafeDowncast(contents as AnyObject, to: CGImage.self).width) / layer.contentsScale)
        }
        return widths + (layer.sublayers ?? []).flatMap { bitmapWidths(in: $0, drawnAt: size) }
    }

    @Test("An item's click surface grows with its icon", arguments: [(0.6, 14.0), (1.0, 24.0), (1.5, 36.0), (2.0, 48.0)])
    func clickSurfaceFollowsSize(scale: Double, side: CGFloat) throws {
        // Whole points, which a runner without Retina draws unrounded.
        let sizing = ThawBarItemSize(fittingHeight: 37, scale: scale, displayScale: 1)
        let view = itemView(in: World(), .icon(NSImage(size: NSSize(width: 32, height: 32))), sizing: sizing)
        let render = OffscreenRender(view.frame(width: 60, height: 60), size: CGSize(width: 60, height: 60))
        let surface = try #require(subviews(of: ThawBarItemClickView.Represented.self, in: render.host).first)
        #expect(surface.bounds.size == CGSize(width: side, height: side))
    }

    @Test("A Command-drag in a column lands on the item it is let go over", arguments: [(0, 2), (2, 0), (0, 1)])
    func columnDropFindsItem(from: Int, to: Int) throws {
        let column = VStack(spacing: 0) {
            ForEach(["Alpha", "Beta", "Gamma"], id: \.self) { title in
                ThawBarItemClickView(
                    item: World.item(title), name: title, tooltipDelay: 60,
                    leftClickAction: { /* Not exercised here. */ }, rightClickAction: { /* Not exercised here. */ },
                    onHover: { _ in /* Not exercised here. */ }, arrangesInColumn: true
                )
                .frame(width: 40, height: 24)
            }
        }
        let render = OffscreenRender(column, size: CGSize(width: 40, height: 72))
        let views = subviews(of: ThawBarItemClickView.Represented.self, in: render.host)
            .sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
        try #require(views.map(\.item.title) == ["Alpha", "Beta", "Gamma"])
        let place = views[to].convert(views[to].bounds, to: nil)
        for (offset, isAfter) in [(CGFloat(6), false), (-6, true)] {
            let release = try #require(NSEvent.mouseEvent(
                with: .leftMouseUp, location: CGPoint(x: place.midX, y: place.midY + offset), modifierFlags: .command, timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            let target = try #require(views[from].arrangingTarget(for: release))
            #expect(target.0 === views[to])
            #expect(target.1 == isAfter)
        }
    }

    @Test("Only a bar whose items can be rearranged takes a Command-drag from the panel", arguments: [nil, [String]()])
    func folderBarLeavesDragToPanel(folderMembers: [String]?) throws {
        let world = World()
        let view = ThawBarItemView(
            source: ThawBarItemSource(appState: world.appState, section: .hidden, folderMembers: folderMembers),
            host: ThawBarAppHost(appState: world.appState),
            entry: ThawBarEntry(item: World.item("Alpha")),
            section: .hidden,
            displayID: CGMainDisplayID(),
            sizing: ThawBarItemSize(fittingHeight: 22),
            tooltipDelay: 60,
            displayImage: .icon(NSImage(size: NSSize(width: 32, height: 32)))
        )
        let render = OffscreenRender(view.frame(width: 60, height: 60), size: CGSize(width: 60, height: 60))
        let surface = try #require(subviews(of: ThawBarItemClickView.Represented.self, in: render.host).first)
        #expect((surface.reorderAction != nil) == (folderMembers == nil))
    }

    @Test("At 200% an app icon is drawn from a version with the pixels for its size, not an enlarged small one")
    func largeIconStaysSharp() async throws {
        let side: CGFloat = 48
        let view = itemView(in: World(), .icon(try appIcon()), sizing: ThawBarItemSize(fittingHeight: 37, scale: 2, displayScale: 2))
        let render = OffscreenRender(view.frame(width: 60, height: 60), size: CGSize(width: 60, height: 60))
        let size = CGSize(width: side, height: side)
        await render.settle(within: .seconds(10)) { render.host.layer.map { !bitmapWidths(in: $0, drawnAt: size).isEmpty } ?? false }
        let widths = try bitmapWidths(in: #require(render.host.layer), drawnAt: size)
        #expect(!widths.isEmpty)
        #expect(widths.allSatisfy { $0 >= side })
    }

    @Test("VoiceOver is offered the moves a Command-drag makes, by what the item is among its app's items")
    func itemOffersMoves() async throws {
        let icon = MenuBarItemDisplayImage.icon(NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in true })
        var made = [ThawBarMove]()
        var view = itemView(in: World(), icon)
        view.moves = [.left, .right]
        view.onMove = { made.append($0) }
        let render = OffscreenRender(view.frame(width: 60, height: 40), size: CGSize(width: 60, height: 40))
        let name = MenuBarItemTooltip.text(for: World.item("Alpha"))
        await render.settle { !render.elements(role: .button, label: name).isEmpty }
        let button = try #require(render.elements(role: .button, label: name).first)
        let actions = OffscreenAccessibility.object("accessibilityCustomActions", of: button) as? [NSAccessibilityCustomAction] ?? []
        #expect(actions.map(\.name).contains(String(localized: "Move left")))
        let right = try #require(actions.first { $0.name == String(localized: "Move right") })
        if let handler = right.handler {
            _ = handler()
        } else {
            _ = (right.target as? NSObject)?.perform(right.selector, with: right)
        }
        #expect(made == [.right])
    }

    @Test("The one highlight is on the keyboard's item while the keyboard is in use, or else under the pointer, and never on an open folder")
    func oneHighlight() {
        let items = ["Alpha", "Beta", "Gamma"].map { World.item($0) }
        let ids = items.map(\.uniqueIdentifier)
        func highlighted(hovered: String?, keyboardIndex: Int? = nil, open: String? = nil) -> String? {
            ThawBarContentView.highlighted(items, hovered: hovered, keyboardIndex: keyboardIndex) { $0.uniqueIdentifier == open }
        }
        #expect(highlighted(hovered: ids[0], keyboardIndex: 2) == ids[2])
        #expect(highlighted(hovered: ids[0]) == ids[0])
        #expect(highlighted(hovered: "gone") == nil)
        #expect(highlighted(hovered: ids[0], keyboardIndex: 7) == nil, "the bar lost items since")
        #expect(highlighted(hovered: ids[1], open: ids[1]) == nil, "the open folder keeps its own fill")
        #expect(highlighted(hovered: ids[0], open: ids[1]) == ids[0])
    }

    @Test("The glyph view draws an item with an image and nothing without one")
    func glyphDraws() throws {
        let world = World()
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            NSColor.systemRed.setFill()
            rect.fill()
            return true
        }
        func view(_ displayImage: MenuBarItemDisplayImage?, focused: Bool) -> some View {
            itemView(in: world, displayImage, focused: focused).frame(width: 40, height: 30)
        }
        let size = CGSize(width: 40, height: 30)
        let drawn = try OffscreenRender(view(.icon(image), focused: false), size: size).pixels()
        let focused = try OffscreenRender(view(.icon(image), focused: true), size: size).pixels()
        let empty = try OffscreenRender(view(nil, focused: false), size: size).pixels()
        #expect(drawn.contains { $0 != 0 })
        #expect(!empty.contains { $0 != 0 })
        // With Reduce Motion on, the highlight is only the glass wash, which an offscreen capture doesn't record.
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            #expect(focused != drawn, "the keyboard highlight lifts the glyph")
        }
    }
}

/// A held click on a Thaw Bar item did nothing once it passed half a second.
@Suite("Thaw Bar item press")
struct ThawBarItemPressTests {
    @Test("A press clicks however long it's held, as long as the pointer stays put")
    func holdingStillClicks() {
        var press = ThawBarItemPress()
        press.began(at: CGPoint(x: 100, y: 10))
        #expect(press.isActive)
        #expect(press.isClick(at: CGPoint(x: 103, y: 12)))
    }

    @Test("Moving five points turns the press into a drag of the panel")
    func movingDrags() {
        var press = ThawBarItemPress()
        press.began(at: CGPoint(x: 100, y: 10))
        #expect(!press.isClick(at: CGPoint(x: 105, y: 10)))
    }

    @Test("A release with no press, or after it ended, is not a click")
    func noPressNoClick() {
        var press = ThawBarItemPress()
        #expect(!press.isClick(at: .zero))
        press.began(at: .zero)
        press.ended()
        #expect(!press.isActive)
        #expect(!press.isClick(at: .zero))
    }
}

/// The click view reports a press as it starts and clears it on release, then clicks.
@MainActor
@Suite("Thaw Bar item click view")
struct ThawBarItemClickViewTests {
    @Test("A press in place shows pressed, then clicks on release")
    func pressThenRelease() throws {
        var clicks = 0
        var pressed: [Bool] = []
        let item = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.press"), title: "Press", instanceIndex: 0),
            windowID: 3, ownerPID: 42, sourcePID: 42,
            bounds: CGRect(x: 0, y: 0, width: 22, height: 22), title: "Press", isOnScreen: true
        )
        let view = ThawBarItemClickView.Represented(
            item: item, name: "Press", tooltipDelay: 1,
            leftClickAction: { clicks += 1 }, rightClickAction: { /* Not exercised here. */ },
            onHover: { _ in /* Not exercised here. */ }
        )
        view.onPress = { pressed.append($0) }
        func event(_ type: NSEvent.EventType) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        try view.mouseDown(with: event(.leftMouseDown))
        try view.mouseDragged(with: event(.leftMouseDragged))
        try view.mouseUp(with: event(.leftMouseUp))
        #expect(pressed == [true, false])
        #expect(clicks == 1)
    }
}
