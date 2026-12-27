//
//  StatusItemHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The real items.
@MainActor
final class StatusItemHost: NSObject, CardItemHost {
    var onOpen: ((Card) -> Void)?
    /// The card's menu or panel opens, or its menu did something.
    var onLook: ((Card) -> Void)?
    var onPointer: ((PointerEvent) -> Void)?
    private var items: [Card: NSStatusItem] = [:]
    private var views: [Card: BarItemView] = [:]
    private var descriptions: [Card: String] = [:]
    private var sensors: [Card: PointerSensor] = [:]
    private var watchesPointer = false
    private let panel = CardPanelWindow()
    private let actions: any CardActions
    private let report: (Card) -> [CardSection]
    private lazy var actionMenu = CardActionMenu(actions: actions, onDone: { [weak self] in self?.lookLater($0) })
    private let openSettings: () -> Void

    init(report: @escaping (Card) -> [CardSection], actions: any CardActions = MacActions(), openSettings: @escaping () -> Void) {
        self.report = report
        self.actions = actions
        self.openSettings = openSettings
        super.init()
        panel.onPointer = { [weak self] in self?.onPointer?($0 ? .enteredPanel : .leftPanel) }
    }

    func add(_ card: Card) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = card.itemIdentifier
        item.button?.imagePosition = .imageOnly
        let view = BarItemView()
        if let button = item.button {
            view.frame = button.bounds
            view.autoresizingMask = [.width, .height]
            button.addSubview(view)
        }
        views[card] = view
        item.button?.setAccessibilityIdentifier(card.itemIdentifier)
        item.isVisible = false
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        items[card] = item
        watchPointer(card)
    }

    /// A process takes a moment to end.
    private func lookLater(_ card: Card) {
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            self?.onLook?(card)
        }
    }

    func remove(_ card: Card) {
        views[card] = nil
        sensors[card] = nil
        if let item = items.removeValue(forKey: card) {
            NSStatusBar.system.removeStatusItem(item)
        }
    }

    func draw(_ content: BarContent, in card: Card, isComplete: Bool) {
        guard let item = items[card], let view = views[card] else { return }
        let image = content.image()
        // Other displays show the system's copies, so there each picture has to reach them.
        let isCopied = NSScreen.screens.count > 1
        if view.isHidden != isCopied || isCopied {
            view.isHidden = isCopied
            item.button?.image = isCopied ? image : nil
        }
        let length = isCopied ? NSStatusItem.variableLength : image.size.width
        if item.length != length {
            item.length = length
        }
        if !isCopied {
            view.show(image, isComplete: isComplete)
        }
        item.button?.setAccessibilityLabel(content.description)
        descriptions[card] = content.description
    }

    func setVisible(_ isVisible: Bool, _ card: Card) {
        items[card]?.isVisible = isVisible
    }

    func setWatchesPointer(_ isOn: Bool) {
        guard watchesPointer != isOn else { return }
        watchesPointer = isOn
        items.keys.forEach(watchPointer)
    }

    private func watchPointer(_ card: Card) {
        sensors.removeValue(forKey: card)?.stop()
        guard watchesPointer, let button = items[card]?.button else { return }
        sensors[card] = PointerSensor(button) { [weak self] in self?.onPointer?($0 ? .entered(card) : .left(card)) }
    }

    func show(_ open: OpenPanel?, of model: CardModel?) {
        guard let open, let model else {
            panel.hide()
            return
        }
        let isHover = open.reason == .hover
        if isHover {
            onLook?(open.card)
        }
        let content = CardPanelView(model: model, report: isHover ? report(open.card) : [], actions: isHover ? actions : nil)
        panel.show(content.id(open.card), below: frame(of: open.card), takesPointer: isHover)
    }

    /// Nil for an item that is hidden, here or by an app that moves items off the screen.
    private func frame(of card: Card) -> NSRect? {
        guard let item = items[card], item.isVisible, let button = item.button, let window = button.window else { return nil }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        return NSScreen.screens.contains { $0.frame.intersects(frame) } ? frame : nil
    }

    @objc private func showSettings() {
        openSettings()
    }
}

/// Filled as it opens, so nothing is put together for a menu nobody looks at.
extension StatusItemHost: NSMenuDelegate {
    private func card(of menu: NSMenu) -> Card? {
        items.first { $0.value.menu === menu }?.key
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let card = card(of: menu) else { return }
        onOpen?(card)
        CardMenu.fill(menu, description: descriptions[card] ?? card.title, sections: report(card))
        actionMenu.prepare(menu, for: card)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Widget Settings…", action: #selector(showSettings), keyEquivalent: "").target = self
    }

    func menuWillOpen(_ menu: NSMenu) {
        if let card = card(of: menu) {
            onPointer?(.openedMenu(card))
            onLook?(card)
        }
        actionMenu.open()
    }

    func menuDidClose(_ menu: NSMenu) {
        actionMenu.close(menu)
        if let card = card(of: menu) {
            onPointer?(.closedMenu(card, isOverItem: frame(of: card)?.contains(NSEvent.mouseLocation) == true))
        }
    }
}

/// Tells when the pointer comes to an item and leaves it. The system does the watching.
@MainActor
private final class PointerSensor: NSResponder {
    private weak var view: NSView?
    private var area: NSTrackingArea?
    private let onChange: (Bool) -> Void

    init(_ view: NSView, onChange: @escaping (Bool) -> Void) {
        self.view = view
        self.onChange = onChange
        super.init()
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        self.area = area
        view.addTrackingArea(area)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func stop() {
        area.map { view?.removeTrackingArea($0) }
        area = nil
    }

    override func mouseEntered(with _: NSEvent) {
        onChange(true)
    }

    override func mouseExited(with _: NSEvent) {
        onChange(false)
    }
}

@MainActor
enum CardMenu {
    static func fill(_ menu: NSMenu, description: String, sections: [CardSection]) {
        menu.removeAllItems()
        menu.addItem(withTitle: description, action: nil, keyEquivalent: "").isEnabled = false
        for section in sections where !section.lines.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: section.title))
            for line in section.lines {
                menu.addItem(withTitle: line, action: nil, keyEquivalent: "").isEnabled = false
            }
        }
    }
}
