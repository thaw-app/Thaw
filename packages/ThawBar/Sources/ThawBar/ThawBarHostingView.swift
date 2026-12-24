//
//  ThawBarHostingView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Accessibility
import MenuBarModel
import SwiftUI

final class ThawBarHostingView: NSHostingView<ThawBarContentView> {
    override var safeAreaInsets: NSEdgeInsets {
        NSEdgeInsets()
    }

    /// The size the panel was last fitted to. See ThawBarContentFit.
    private var contentFit = ThawBarContentFit()

    override func layout() {
        super.layout()
        let ideal = intrinsicContentSize
        guard let panel = window as? ThawBarPanel, contentFit.needsResize(ideal: ideal, frameSize: panel.frame.size) else {
            return
        }
        panel.resizeToContent()
        // Without a screen the panel did not resize, so the next pass tries again.
        if panel.screen != nil {
            contentFit.noteResize(ideal: ideal, frameSize: panel.frame.size)
        }
    }

    /// What one showing of the Thaw Bar is built from.
    struct Inputs {
        let host: any ThawBarHost
        let source: any ThawBarSource
        let keyboardFocus: ThawBarKeyboardFocus
        /// The bar the content is in; weak, because the panel holds this view.
        weak var panel: ThawBarPanel?
        let screen: NSScreen
        let section: MenuBarSectionName
        let isInMenuBar: Bool
    }

    init(_ inputs: Inputs) {
        super.init(rootView: Self.makeContentView(inputs))
    }

    /// Reuse the hosting graph with new inputs; rebuilding on each show grows process-lifetime SwiftUI caches.
    func update(_ inputs: Inputs) {
        rootView = Self.makeContentView(inputs)
    }

    private static func makeContentView(_ inputs: Inputs) -> ThawBarContentView {
        ThawBarContentView(
            host: inputs.host,
            source: inputs.source,
            keyboardFocus: inputs.keyboardFocus,
            panel: inputs.panel,
            screen: inputs.screen,
            section: inputs.section,
            isInMenuBar: inputs.isInMenuBar
        )
    }

    /// The bar has closed: its beam stops until the next showing replaces the inputs.
    func barDidClose() {
        rootView.isOpen = false
    }

    var source: any ThawBarSource {
        rootView.source
    }

    var displayID: CGDirectDisplayID {
        rootView.screen.thawBarDisplayID
    }

    func leaveMenuBar() {
        rootView.isInMenuBar = false
    }

    /// The name VoiceOver reads for the item at index among the bar's items.
    func itemName(at index: Int) -> String? {
        let entries = source.entries(on: displayID)
        guard entries.indices.contains(index) else { return nil }
        return source.tooltip(for: entries[index])
    }

    func clickView(for id: String) -> ThawBarItemClickView.Represented? {
        func find(in view: NSView) -> ThawBarItemClickView.Represented? {
            if let match = view as? ThawBarItemClickView.Represented, match.item.uniqueIdentifier == id { return match }
            return view.subviews.lazy.compactMap(find).first
        }
        return find(in: self)
    }

    /// Voice Control and Full Keyboard Access have no switch to ask about, but each says who it is as it reads.
    override func accessibilityChildren() -> [Any]? {
        if let technology = AccessibilityRequest.current?.technology {
            rootView.host.barWasRead(by: technology)
        }
        return super.accessibilityChildren()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @available(*, unavailable)
    required init(rootView _: ThawBarContentView) {
        fatalError("init(rootView:) has not been implemented")
    }

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        return true
    }
}

extension ThawBarPanel {
    /// Show cached data immediately; Observation renders background updates as they arrive.
    func installContent(host: any ThawBarHost, source: any ThawBarSource, screen: NSScreen, section: MenuBarSectionName) {
        let inputs = ThawBarHostingView.Inputs(
            host: host,
            source: source,
            keyboardFocus: keyboardFocus,
            panel: self,
            screen: screen,
            section: section,
            isInMenuBar: isInMenuBar
        )
        if let hostingView = contentView as? ThawBarHostingView {
            hostingView.update(inputs)
        } else {
            contentView = ThawBarHostingView(inputs)
        }
    }
}
