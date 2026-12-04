//
//  PunktoDividerItem.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// The zero-width Hidden divider beside the icon (hidden | divider | visible | icon), only while the order engine is on.
/// The engine finds items by their button's accessibility identifier, so both carry Thaw's control item names.
final class PunktoDividerItem {
    static let visibleName = ControlItemIdentifier.visible.rawValue
    static let hiddenName = ControlItemIdentifier.hidden.rawValue

    /// Called when either window appears, goes away or is replaced.
    var onWindowsChange: (() -> Void)?

    private let statusItem: NSStatusItem
    private let visibleItem: NSStatusItem
    private let defaults: UserDefaults
    private var constraint: NSLayoutConstraint?
    private var observations: [NSKeyValueObservation] = []

    var visibleWindow: NSWindow? { visibleItem.button?.window }
    var hiddenWindow: NSWindow? { statusItem.button?.window }

    /// Created after the icon's item, so the system seats it to the icon's left.
    init(visibleItem: NSStatusItem, defaults: UserDefaults = .standard) {
        self.visibleItem = visibleItem
        self.defaults = defaults
        Self.prepareDefaults(in: defaults)
        statusItem = NSStatusBar.system.statusItem(withLength: 0)
        statusItem.autosaveName = Self.hiddenName
        if let button = statusItem.button {
            button.setAccessibilityIdentifier(Self.hiddenName)
            if let contentView = button.window?.contentView {
                constraint = contentView.constraintsAffectingLayout(for: .horizontal)
                    .first { $0.secondItem === button.superview }
                button.centerYAnchor.constraint(equalTo: contentView.centerYAnchor).isActive = true
            }
        }
        collapse()
        observeWindows()
    }

    /// Both items need their visibility flags true before they register: AppKit won't publish an
    /// item whose stored flag is false, and unregistering one stores false.
    static func prepareDefaults(in defaults: UserDefaults) {
        for name in [visibleName, hiddenName] {
            for key in visibilityKeys(for: name) {
                defaults.set(true, forKey: key)
            }
        }
    }

    static func visibilityKeys(for autosaveName: String) -> [String] {
        ["NSStatusItem Visible \(autosaveName)", "NSStatusItem VisibleCC \(autosaveName)"]
    }

    /// Removes the divider and puts the visibility flags back, which removal clears.
    func tearDown() {
        observations = []
        NSStatusBar.system.removeStatusItem(statusItem)
        Self.prepareDefaults(in: defaults)
    }

    /// The divider stays on the bar at no width: its place is what sorts the items around it.
    private func collapse() {
        constraint?.isActive = false
        statusItem.length = 0
        if let window = hiddenWindow {
            window.setContentSize(NSSize(width: 1, height: window.frame.height))
        }
    }

    private func observeWindows() {
        for item in [statusItem, visibleItem] {
            guard let button = item.button else { continue }
            let isDivider = item === statusItem
            observations.append(button.observe(\.window) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    if isDivider { self?.collapse() }
                    self?.onWindowsChange?()
                }
            })
        }
    }
}
