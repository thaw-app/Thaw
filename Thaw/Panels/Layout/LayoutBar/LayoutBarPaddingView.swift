//
//  LayoutBarPaddingView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import Combine
import MenuBarModel

/// A Cocoa view that manages the menu bar layout interface.
final class LayoutBarPaddingView: NSView {
    let container: LayoutBarContainer
    var isStabilizing = false
    /// Whether the bar wraps its items onto rows as wide as this view, rather than scrolling one row.
    let wrapsRows: Bool

    var notchView: NotchIndicatorView?
    var notchWidthConstraint: NSLayoutConstraint?
    var notchTrailingConstraint: NSLayoutConstraint?
    var minWidthConstraint: NSLayoutConstraint?
    var containerLeadingAfterNotchConstraint: NSLayoutConstraint?
    var containerLeadingInsetConstraint: NSLayoutConstraint?
    var notchObservers = Set<AnyCancellable>()

    /// Creates a layout bar view with the given app state, section, and spacing.
    ///
    /// - Parameters:
    ///   - appState: The shared app state instance.
    ///   - section: The section whose items are represented.
    ///   - wrapsRows: Whether items wrap onto rows as wide as this view.
    init(appState: AppState, section: MenuBarSection.Name, wrapsRows: Bool = false) {
        self.container = LayoutBarContainer(appState: appState, section: section)
        self.wrapsRows = wrapsRows

        super.init(frame: .zero)

        addSubview(container)
        self.translatesAutoresizingMaskIntoConstraints = false

        let leadingInsetConstraint = leadingAnchor.constraint(lessThanOrEqualTo: container.leadingAnchor, constant: -7.5)
        self.containerLeadingInsetConstraint = leadingInsetConstraint

        NSLayoutConstraint.activate([
            container.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 7.5),
            leadingInsetConstraint,
        ])

        registerForDraggedTypes([.layoutBarItem, .layoutBarGroupHandle])

        configureNotchObservers(appState: appState)
        updateNotchPresentation()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            updateNotchPresentation()
        }
    }
}
