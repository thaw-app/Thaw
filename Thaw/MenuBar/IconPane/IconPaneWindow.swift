//
//  IconPaneWindow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawBar

/// The pane's window, which grows out of the icon as the Thaw Bar and search grow out of theirs, or slides in
/// from the screen's edge as a sidebar.
final class IconPaneWindow: MenuBarPanelWindow, MorphingPanel {
    lazy var morph = PanelMorphAnimator(window: self)
}

/// Pins the pane's view to the window's top at a fixed height. A host that resized with the window would jump by
/// half the growth when a card unfolds, since the window grows at once and the views follow.
final class IconPaneHostFrame: NSView {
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
