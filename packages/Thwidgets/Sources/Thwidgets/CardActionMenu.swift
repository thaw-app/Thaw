//
//  CardActionMenu.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The part of a card's menu that does something. It is found as the menu opens and filled in below what is there.
@MainActor
final class CardActionMenu: NSObject {
    private let actions: any CardActions
    private let confirm: @MainActor (CardQuestion) -> Bool
    private let onDone: (Card) -> Void
    private let onFailure: () -> Void
    private var search: Task<Void, Never>?
    private var card: Card?
    private weak var menu: NSMenu?
    private var position = 0
    private var items: [NSMenuItem] = []

    init(
        actions: any CardActions,
        onFailure: @escaping () -> Void = { NSSound.beep() },
        confirm: @escaping @MainActor (CardQuestion) -> Bool = CardActionMenu.ask,
        onDone: @escaping (Card) -> Void = { _ in }
    ) {
        self.actions = actions
        self.confirm = confirm
        self.onDone = onDone
        self.onFailure = onFailure
    }

    /// Marks the end of the menu as the place for the actions. Nothing is looked up yet.
    func prepare(_ menu: NSMenu, for card: Card) {
        cancel()
        self.menu = menu
        self.card = card
        position = menu.numberOfItems
        items = []
        if let placeholder = card.actionPlaceholder {
            let item = NSMenuItem(title: placeholder, action: nil, keyEquivalent: "")
            item.isEnabled = false
            insert([.separator(), item])
        }
    }

    /// Puts actions that are known already at the end of the menu.
    func add(_ sections: [CardMenuSection], to menu: NSMenu) {
        cancel()
        self.menu = menu
        card = nil
        position = menu.numberOfItems
        items = []
        show(sections)
    }

    func open() {
        guard let card else { return }
        search?.cancel()
        search = Task { [weak self, actions] in
            let sections = await actions.sections(for: card)
            guard !Task.isCancelled, let self else { return }
            show(sections)
            guard let placeholder = card.measuringPlaceholder else { return }
            let rest = append([CardMenuSection(items: [CardMenuItem(line: placeholder)])])
            let measured = await actions.measured(for: card)
            guard !Task.isCancelled else { return }
            remove(rest)
            append(measured)
        }
    }

    /// Sliding along the menu bar may open the next menu before the last one says it closed.
    func close(_ menu: NSMenu) {
        if menu === self.menu {
            cancel()
        }
    }

    private func cancel() {
        search?.cancel()
        search = nil
    }

    private func show(_ sections: [CardMenuSection]) {
        remove(items)
        append(sections)
    }

    /// What is there already stays as it is, also under the pointer.
    @discardableResult
    private func append(_ sections: [CardMenuSection]) -> [NSMenuItem] {
        let new = sections.filter { !$0.items.isEmpty }.flatMap { section in
            [.separator()] + (section.title.map { [.sectionHeader(title: $0)] } ?? []) + section.items.map(menuItem)
        }
        insert(new)
        return new
    }

    private func insert(_ new: [NSMenuItem]) {
        for (offset, item) in new.enumerated() {
            menu?.insertItem(item, at: position + items.count + offset)
        }
        items += new
    }

    private func remove(_ old: [NSMenuItem]) {
        for item in old {
            menu?.removeItem(item)
        }
        items.removeAll(where: old.contains)
    }

    /// An action with a title of its own waits in a submenu, so no app quits from a stray click.
    private func menuItem(_ content: CardMenuItem) -> NSMenuItem {
        let item = NSMenuItem(title: content.title, action: #selector(choose), keyEquivalent: "")
        item.state = content.isOn ? .on : .off
        guard content.choices.isEmpty else {
            item.action = nil
            item.submenu = submenu(content.choices.map(menuItem))
            return item
        }
        guard let action = content.action else {
            item.action = nil
            item.isEnabled = false
            return item
        }
        guard let actionTitle = content.actionTitle else {
            return ready(item, for: action)
        }
        item.action = nil
        item.submenu = submenu([ready(NSMenuItem(title: actionTitle, action: #selector(choose), keyEquivalent: ""), for: action)])
        return item
    }

    private func submenu(_ items: [NSMenuItem]) -> NSMenu {
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        items.forEach(submenu.addItem)
        return submenu
    }

    private func ready(_ item: NSMenuItem, for action: CardAction) -> NSMenuItem {
        item.target = self
        item.representedObject = action
        return item
    }

    @objc private func choose(_ item: NSMenuItem) {
        guard let action = item.representedObject as? CardAction, action.question.map(confirm) ?? true else { return }
        Task { [actions, onDone, onFailure, card] in
            if await !actions.perform(action) {
                onFailure()
            } else if let card {
                onDone(card)
            }
        }
    }

    /// Asked while the menu's click is handled and not in a task, which would hold up every other one meanwhile.
    private static func ask(_ question: CardQuestion) -> Bool {
        let alert = NSAlert()
        alert.messageText = question.title
        alert.informativeText = question.detail
        alert.addButton(withTitle: question.button).hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
