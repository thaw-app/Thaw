//
//  DragRevealSectionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawCapture

@MainActor
@Suite("A ⌘-drag opens the deepest section there is")
struct DragRevealSectionTests {
    @Test func opensAlwaysHiddenWhenItIsEnabled() {
        #expect(HIDEventManager.sectionRevealedForDrag(enabled: [.visible, .hidden, .alwaysHidden]) == .alwaysHidden)
    }

    @Test func opensHiddenWhenAlwaysHiddenIsOff() {
        #expect(HIDEventManager.sectionRevealedForDrag(enabled: [.visible, .hidden]) == .hidden)
    }

    @Test func opensNothingWhenOnlyVisibleExists() {
        #expect(HIDEventManager.sectionRevealedForDrag(enabled: [.visible]) == nil)
    }
}

@Suite("A ⌘-drag opens sections only for an item that can go into one", .scratchDefaults)
struct DragRevealDecisionTests {
    private let appItem = MenuBarItemTag(namespace: .string("com.example.app"), title: "Item-0")

    @Test("Only a command drag that is not already moving an item can start a move")
    func dragNeedsCommand() {
        #expect(HIDEventManager.dragMayMoveItem(modifiers: [.command], isDragging: false))
        #expect(HIDEventManager.dragMayMoveItem(modifiers: [.command, .shift], isDragging: false))
        #expect(!HIDEventManager.dragMayMoveItem(modifiers: [], isDragging: false))
        #expect(!HIDEventManager.dragMayMoveItem(modifiers: [.option], isDragging: false))
        #expect(!HIDEventManager.dragMayMoveItem(modifiers: [.command], isDragging: true))
    }

    @Test func opensForAnAppItem() {
        #expect(HIDEventManager.dragRevealsSections(enabled: true, nativeHidingActive: false, draggedTag: appItem))
    }

    /// macOS places the recording indicator itself, and the reveal redrew the
    /// whole bar under the drag.
    @Test func staysShutForTheRecordingIndicator() {
        #expect(!HIDEventManager.dragRevealsSections(
            enabled: true, nativeHidingActive: false, draggedTag: .screenCaptureUI
        ))
    }

    /// The cache leaves the indicators out, so a drag of one finds no item.
    @Test func staysShutWhenTheItemIsNotCached() {
        #expect(!HIDEventManager.dragRevealsSections(enabled: true, nativeHidingActive: false, draggedTag: nil))
    }

    @Test func staysShutForTheCameraIndicator() {
        #expect(!HIDEventManager.dragRevealsSections(
            enabled: true, nativeHidingActive: false, draggedTag: .audioVideoModule
        ))
    }

    /// Native hiding reveals by switching apps back on in macOS's own list,
    /// which rebuilds the bar while the drag is still moving.
    @Test func staysShutWithNativeHiding() {
        #expect(!HIDEventManager.dragRevealsSections(enabled: true, nativeHidingActive: true, draggedTag: appItem))
    }

    @Test func staysShutWhenTurnedOff() {
        #expect(!HIDEventManager.dragRevealsSections(enabled: false, nativeHidingActive: false, draggedTag: appItem))
    }

    @MainActor
    @Test func findsNoItemWithoutAPointer() {
        let appState = AppState()
        #expect(appState.hidEventManager.managedItem(appState: appState, at: nil) == nil)
    }

    @MainActor
    @Test func findsNoItemWhereNothingIsCached() {
        let appState = AppState()
        #expect(appState.hidEventManager.managedItem(appState: appState, at: CGPoint(x: 10, y: 5)) == nil)
    }

    @MainActor
    @Test func repeatDragsWithCommandHeldStartAfterEachRelease() {
        let manager = AppState().hidEventManager
        for _ in 0 ..< 3 {
            #expect(HIDEventManager.dragMayMoveItem(modifiers: .command, isDragging: manager.isDraggingMenuBarItem))
            manager.pressedItemTag = appItem
            manager.isDraggingMenuBarItem = true
            manager.handleMenuBarItemDragStop()
            #expect(manager.pressedItemTag == nil)
        }
    }

    @MainActor
    @Test func delayedDragWindowIsDifferentFromAVisiblePreview() async {
        var samples: [ScreenCapture.DragPreview] = [.awaitingWindow, .empty(42), .visible, .empty(43)]
        func next() async -> ScreenCapture.DragPreview? {
            samples.isEmpty ? nil : samples.removeFirst()
        }
        let first = await MenuBarDragPreview.replacementWindowID(whilePressed: { true }, sample: next)
        #expect(first == 42)
        let second = await MenuBarDragPreview.replacementWindowID(whilePressed: { true }, sample: next)
        #expect(second == nil)
        #expect(samples == [.empty(43)])
    }

    @MainActor
    @Test func aFailedSampleCanRecoverDuringTheSamePress() async {
        var samples: [ScreenCapture.DragPreview?] = [nil, .awaitingWindow, .empty(42)]
        let id = await MenuBarDragPreview.replacementWindowID(whilePressed: { true }) {
            samples.isEmpty ? .visible : samples.removeFirst()
        }
        #expect(id == 42)
    }

    @MainActor
    @Test func persistentCaptureFailureStopsWithoutDrawing() async {
        var samples: [ScreenCapture.DragPreview?] = [nil, nil, .empty(42)]
        let id = await MenuBarDragPreview.replacementWindowID(whilePressed: { true }) {
            samples.removeFirst()
        }
        #expect(id == nil)
    }

    /// The system draws this drag itself, so no panel of Thaw's comes up.
    @MainActor
    @Test func movingAPressedItemLooksForTheDragWindowOnce() async throws {
        var samples = 0
        let preview = MenuBarDragPreview(isPressed: { true }, sample: {
            samples += 1
            return .visible
        })
        let context = try #require(CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        let image = try #require(context.makeImage())
        preview.move()
        preview.prepare(cached: nil) { ScreenCapture.MenuBarHostingCapture(image: image, windowFrame: .zero, scale: 1) }
        preview.move()
        await waitUntil { samples == 1 }
        preview.move()
        // A second lookup would sample 45 ms after it starts.
        try await Task.sleep(for: .milliseconds(200))
        #expect(samples == 1)
        preview.stop()
    }

    @Test func aDrawnSeatAloneCannotSupplyADragPreview() {
        let point = CGPoint(x: 100, y: 10)
        let bounds = CGRect(x: 90, y: 0, width: 24, height: 24)
        let seat = (windowID: CGWindowID(7), bounds: bounds)
        let item = MenuBarItem(
            tag: appItem, windowID: 7, ownerPID: 100, sourcePID: 100,
            bounds: bounds.offsetBy(dx: 1000, dy: 0), title: "Item", isOnScreen: true
        )
        #expect(MenuBarDragPreview.source(at: point, item: nil, seat: seat) == nil)
        #expect(MenuBarDragPreview.source(at: point, item: item, seat: (8, bounds)) == nil)
        #expect(MenuBarDragPreview.source(at: point, item: item, seat: seat)?.bounds == bounds)
        #expect(MenuBarDragPreview.source(at: point, item: item, seat: nil) == nil)
        let original = CGPoint(x: 1100, y: 10)
        #expect(MenuBarDragPreview.source(at: original, item: item, seat: nil)?.bounds == item.bounds)
        let displays = [CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: 1000, y: 0, width: 1000, height: 800)]
        #expect(MenuBarDragPreview.source(at: point, item: item, seat: nil, display: (displays[0], displays, nil))?.bounds == bounds)
    }

    @MainActor
    @Test func aRestingOrFruitlessPressStopsAskingForTheDragWindow() async {
        var asked = 0
        var rounds = 0
        let resting = await MenuBarDragPreview.replacementWindowID(whilePressed: {
            rounds += 1
            return rounds < 4
        }, isMoving: { false }, sample: {
            asked += 1
            return .empty(42)
        })
        #expect(resting == nil)
        #expect(asked == 0)
        let fruitless = await MenuBarDragPreview.replacementWindowID(whilePressed: { true }, awaitingLimit: 3) {
            asked += 1
            return .awaitingWindow
        }
        #expect(fruitless == nil)
        #expect(asked == 3)
    }

    @MainActor
    @Test func dropWhileWaitingForTheImageCannotReviveThePreviousDrag() async {
        var down = true
        let id = await MenuBarDragPreview.replacementWindowID(whilePressed: { down }) {
            down = false
            return .empty(42)
        }
        #expect(id == nil)
    }

    @MainActor
    @Test func freshIconWinsOverAStaleNeighborUnlessTheSystemAlreadyLiftedIt() throws {
        let frame = CGRect(x: 0, y: 0, width: 30, height: 24)
        let context = try #require(CGContext(
            data: nil, width: 30, height: 24, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.clear(frame)
        let lifted = ScreenCapture.MenuBarHostingCapture(image: try #require(context.makeImage()), windowFrame: frame, scale: 1)
        context.fill(CGRect(x: 4, y: 3, width: 10, height: 15))
        let cached = MenuBarItemGlyphCapture(cgImage: try #require(context.makeImage()), scale: 1)
        context.fill(CGRect(x: 16, y: 5, width: 6, height: 10))
        let current = ScreenCapture.MenuBarHostingCapture(image: try #require(context.makeImage()), windowFrame: frame, scale: 1)
        #expect(MenuBarDragPreview.sourceImage(seat: current, cached: cached)?.cgImage === current.image)
        #expect(MenuBarDragPreview.sourceImage(seat: lifted, cached: cached) == cached)
        #expect(MenuBarDragPreview.sourceImage(seat: lifted, cached: nil) == nil)
    }

    /// A press without ⌘ is not the start of a move, so it forgets any item
    /// an earlier press grabbed.
    @MainActor
    @Test func aPlainPressForgetsTheGrabbedItem() throws {
        let appState = AppState()
        let manager = appState.hidEventManager
        manager.pressedItemTag = .screenCaptureUI
        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        manager.notePressForItemDrag(event, appState: appState)
        #expect(manager.pressedItemTag == nil)
    }

    /// With nothing cached under the pointer, a ⌘-press grabs no item.
    @MainActor
    @Test func aCommandPressOverNothingGrabsNothing() throws {
        let appState = AppState()
        let manager = appState.hidEventManager
        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        manager.notePressForItemDrag(event, appState: appState)
        #expect(manager.pressedItemTag == nil)
    }

    /// A ⌘-click that never became a drag must not leave its item behind for
    /// the next drag.
    @MainActor
    @Test func aReleaseWithoutADragForgetsTheGrabbedItem() {
        let appState = AppState()
        let manager = appState.hidEventManager
        manager.pressedItemTag = .screenCaptureUI
        manager.handleMenuBarItemDragStop()
        #expect(manager.pressedItemTag == nil)
    }
}
