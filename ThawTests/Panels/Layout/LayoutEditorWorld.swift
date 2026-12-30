//
//  LayoutEditorWorld.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// An app state whose item cache holds items owned by the test process, so they count as running.
@MainActor
struct LayoutEditorWorld {
    let appState = AppState()
    private static var nextWindowID: CGWindowID = 9000

    static func item(_ tag: MenuBarItemTag, ownerPID: pid_t = ProcessInfo.processInfo.processIdentifier) -> MenuBarItem {
        nextWindowID += 1
        return ItemsFixture.item(tag.title, tag: tag, x: CGFloat(nextWindowID), windowID: nextWindowID, ownerPID: ownerPID, sourcePID: ownerPID)
    }

    static func item(_ title: String) -> MenuBarItem {
        item(MenuBarItemTag(namespace: .string("com.example.\(title)"), title: title, instanceIndex: 0))
    }

    /// Two items of one app.
    static func pair() -> [MenuBarItem] {
        ["One", "Two"].map { item(MenuBarItemTag(namespace: .string("com.example.Pair"), title: $0, instanceIndex: 0)) }
    }

    func seat(_ items: [MenuBarItem], in section: MenuBarSection.Name = .visible) {
        appState.itemManager.itemCache[section] = items
    }

    /// The Layout window's content at its smallest size, laid out off screen.
    func dashboard() -> (model: LayoutDashboardModel, host: NSHostingView<LayoutDashboardView>) {
        let target = LayoutEditTarget(displayUUID: "D1", displayID: 1, spaceKey: "S1", displayName: "Display", spaceName: "Desktop 1")
        let model = LayoutDashboardModel(undoManager: appState.layoutUndo, readTarget: { target })
        let host = NSHostingView(rootView: LayoutDashboardView(appState: appState, model: model))
        host.frame = NSRect(origin: .zero, size: LayoutDashboardMetrics.windowMinSize)
        host.layoutSubtreeIfNeeded()
        return (model, host)
    }

    /// A selection whose moves are recorded instead of run, reporting each as done.
    static func recordingSelection(_ moves: @escaping (LayoutBatchMove) -> Void) -> LayoutSelectionModel {
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.makeMover = { _ in
            { command in
                moves(command)
                return .moved(LayoutBatchMovePlan(
                    itemIDs: command.itemIDs,
                    source: .visible,
                    target: command.section,
                    previousTargetOrder: [],
                    targetOrder: command.itemIDs
                ))
            }
        }
        return selection
    }
}

/// A drag that a Layout drop view can read: a source, a location and a pasteboard, and nothing to animate.
@MainActor
final class TestDrag: NSObject, NSDraggingInfo {
    let draggingSource: Any?
    var draggingLocation: NSPoint
    let draggingPasteboard: NSPasteboard
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1

    init(
        source: Any? = nil,
        location: NSPoint = .zero,
        pasteboard: NSPasteboard = NSPasteboard(name: NSPasteboard.Name("ThawTests.TestDrag"))
    ) {
        draggingSource = source
        draggingLocation = location
        draggingPasteboard = pasteboard
    }

    var draggingDestinationWindow: NSWindow? {
        nil
    }

    var draggingSourceOperationMask: NSDragOperation {
        .move
    }

    var draggedImageLocation: NSPoint {
        draggingLocation
    }

    var draggedImage: NSImage? {
        nil
    }

    var draggingSequenceNumber: Int {
        1
    }

    var springLoadingHighlight: NSSpringLoadingHighlight {
        .none
    }

    /// The dragging calls passed on to this drag, in order.
    private(set) var calls: [String] = []

    func slideDraggedImage(to _: NSPoint) {
        calls.append("slideDraggedImage")
    }

    func enumerateDraggingItems(
        options _: NSDraggingItemEnumerationOptions = [],
        for _: NSView?,
        classes _: [AnyClass],
        searchOptions _: [NSPasteboard.ReadingOptionKey: Any] = [:],
        using _: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {
        calls.append("enumerateDraggingItems")
    }

    func resetSpringLoading() {
        calls.append("resetSpringLoading")
    }
}

extension NSView {
    /// The view's pixels as it draws its bounds now.
    func cachedPixels() throws -> Data {
        let bitmap = try #require(bitmapImageRepForCachingDisplay(in: bounds))
        cacheDisplay(in: bounds, to: bitmap)
        let bytes = try #require(bitmap.bitmapData)
        return Data(bytes: bytes, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
    }
}
