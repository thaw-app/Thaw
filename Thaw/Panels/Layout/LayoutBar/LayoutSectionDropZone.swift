//
//  LayoutSectionDropZone.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// A Layout section's header and the room around its bar as one drop target, behind the section's views.
struct LayoutSectionDropZone: NSViewRepresentable {
    let section: MenuBarSection.Name

    func makeNSView(context _: Context) -> LayoutSectionDropZoneView {
        LayoutSectionDropZoneView(section: section)
    }

    func updateNSView(_: LayoutSectionDropZoneView, context _: Context) {
        // A section's zone is made for that section and never changes it.
    }
}

/// Passes a drag over a section's header to its bar as if over the first item, so the drop lands at the section's
/// left end. The bar's own views sit in front of this one and take a drag over the bar themselves.
final class LayoutSectionDropZoneView: NSView {
    let section: MenuBarSection.Name
    /// Found once per bar: a drag updates many times a second.
    private weak var bar: LayoutBarScrollView?

    init(section: MenuBarSection.Name) {
        self.section = section
        super.init(frame: .zero)
        registerForDraggedTypes([.layoutBarItem, .layoutBarGroupHandle, .layoutBarSelection])
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The section's bar in this window, and the view of it that takes this drag: the bar for a selection, which
    /// it registers for, and its items' view for an item or a group's handle.
    private func destination(for sender: NSDraggingInfo) -> (view: NSView, relay: LayoutDropRelay)? {
        guard let bar = sectionBar() else { return nil }
        let isSelection = sender.draggingPasteboard.types?.contains(.layoutBarSelection) == true
        guard let view = isSelection ? bar : bar.documentView else { return nil }
        return (view, LayoutDropRelay(sender, at: bar.leadingDropLocation))
    }

    private func sectionBar() -> LayoutBarScrollView? {
        if let bar, bar.window != nil, bar.window === window {
            return bar
        }
        bar = window?.contentView.flatMap { Self.bars(in: $0).first { $0.section == section } }
        return bar
    }

    private static func bars(in view: NSView) -> [LayoutBarScrollView] {
        (view as? LayoutBarScrollView).map { [$0] } ?? view.subviews.flatMap(bars(in:))
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let destination = destination(for: sender) else { return [] }
        return destination.view.draggingEntered(destination.relay)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let destination = destination(for: sender) else { return [] }
        return destination.view.draggingUpdated(destination.relay)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        guard let sender, let destination = destination(for: sender) else { return }
        destination.view.draggingExited(destination.relay)
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        guard let destination = destination(for: sender) else { return }
        destination.view.draggingEnded(destination.relay)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let destination = destination(for: sender) else { return false }
        return destination.view.performDragOperation(destination.relay)
    }
}

/// A drag as the bar reads it: the real one, at another place in the window.
@MainActor
final class LayoutDropRelay: NSObject, NSDraggingInfo {
    private let base: NSDraggingInfo
    let draggingLocation: NSPoint

    init(_ base: NSDraggingInfo, at location: NSPoint) {
        self.base = base
        draggingLocation = location
    }

    var draggingSource: Any? {
        base.draggingSource
    }

    var draggingPasteboard: NSPasteboard {
        base.draggingPasteboard
    }

    var draggingDestinationWindow: NSWindow? {
        base.draggingDestinationWindow
    }

    var draggingSourceOperationMask: NSDragOperation {
        base.draggingSourceOperationMask
    }

    var draggedImageLocation: NSPoint {
        base.draggedImageLocation
    }

    var draggedImage: NSImage? {
        base.draggedImage
    }

    var draggingSequenceNumber: Int {
        base.draggingSequenceNumber
    }

    var draggingFormation: NSDraggingFormation {
        get { base.draggingFormation }
        set { base.draggingFormation = newValue }
    }

    var animatesToDestination: Bool {
        get { base.animatesToDestination }
        set { base.animatesToDestination = newValue }
    }

    var numberOfValidItemsForDrop: Int {
        get { base.numberOfValidItemsForDrop }
        set { base.numberOfValidItemsForDrop = newValue }
    }

    var springLoadingHighlight: NSSpringLoadingHighlight {
        base.springLoadingHighlight
    }

    func slideDraggedImage(to screenPoint: NSPoint) {
        base.slideDraggedImage(to: screenPoint)
    }

    func enumerateDraggingItems(
        options enumOpts: NSDraggingItemEnumerationOptions = [],
        for view: NSView?,
        classes classArray: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
        using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {
        base.enumerateDraggingItems(options: enumOpts, for: view, classes: classArray, searchOptions: searchOptions, using: block)
    }

    func resetSpringLoading() {
        base.resetSpringLoading()
    }
}
