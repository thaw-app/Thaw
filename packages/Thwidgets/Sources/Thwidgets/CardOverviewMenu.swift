//
//  CardOverviewMenu.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The rows of an item that stands for several cards, each with its card's own menu behind it. It reads only as it opens.
@MainActor
public final class CardOverviewMenu: NSObject {
    public static let usualCards: [Card] = [.cpu, .memory, .network, .battery, .storage]

    private let cards: [Card]
    private let reader: any CardReader
    private let actions: any CardActions
    private let measuringTime: Duration
    private var rows: [Row] = []
    private var reading: Task<Void, Never>?
    private var slowdownItem: NSMenuItem?
    private var slowdownMenu: CardActionMenu?
    private var search: Task<Void, Never>?

    private struct Row {
        let card: Card
        let item: NSMenuItem
        let menu: NSMenu
        /// One for each row, as the system may prepare every submenu before it opens one.
        let actionMenu: CardActionMenu
    }

    public convenience init(cards: [Card] = CardOverviewMenu.usualCards) {
        self.init(cards: cards, reader: SystemReader(), actions: MacActions())
    }

    init(cards: [Card], reader: any CardReader, actions: any CardActions, measuringTime: Duration = .milliseconds(500)) {
        self.cards = cards
        self.reader = reader
        self.actions = actions
        self.measuringTime = measuringTime
        super.init()
    }

    /// Adds the rows at the end, without their readings. For the menu's menuNeedsUpdate, once the last rows are gone.
    public func add(to menu: NSMenu) {
        close()
        let slowdownItem = NSMenuItem(title: Slowdown.placeholder, action: nil, keyEquivalent: "")
        slowdownItem.isEnabled = false
        menu.addItem(slowdownItem)
        self.slowdownItem = slowdownItem
        rows = cards.filter(reader.has).map { card in
            let item = NSMenuItem(title: card.title, action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: card.symbol, accessibilityDescription: nil)
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            submenu.delegate = self
            item.submenu = submenu
            menu.addItem(item)
            return Row(card: card, item: item, menu: submenu, actionMenu: CardActionMenu(actions: actions))
        }
    }

    /// Reads the cards. For the menu's menuWillOpen.
    public func open() {
        reading?.cancel()
        search?.cancel()
        search = Task { [weak self, actions] in
            if let slowdown = await actions.slowdown() {
                self?.show(slowdown)
            }
        }
        let shown = rows.map(\.card)
        reading = Task { [weak self, reader, measuringTime] in
            let (rates, others) = (shown.filter(\.isRate), shown.filter { !$0.isRate })
            if !rates.isEmpty {
                await reader.restart()
            }
            await self?.show(reader.samples(for: others))
            guard !rates.isEmpty else { return }
            do {
                try await Task.sleep(for: measuringTime)
            } catch {
                return
            }
            await self?.show(reader.samples(for: rates))
        }
    }

    /// Stops what is still being read. For the menu's menuDidClose.
    public func close() {
        reading?.cancel()
        reading = nil
        search?.cancel()
        search = nil
    }

    /// The other causes and what can be done go behind the row, so the rows below stay where they are.
    private func show(_ slowdown: Slowdown) {
        guard !Task.isCancelled, let slowdownItem else { return }
        slowdownItem.title = slowdown.headline
        guard !slowdown.more.isEmpty else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        CardMenu.fill(menu, description: slowdown.headline, sections: [])
        let actionMenu = CardActionMenu(actions: actions)
        actionMenu.add(slowdown.more, to: menu)
        slowdownMenu = actionMenu
        slowdownItem.submenu = menu
        slowdownItem.isEnabled = true
    }

    private func show(_ samples: [Card: CardSample]) {
        guard !Task.isCancelled else { return }
        for row in rows {
            if let sample = samples[row.card] {
                let content = CardContent(sample, after: nil, condition: reader.condition(of: row.card))
                row.item.title = BarContent(row.card, content).description
            }
        }
    }
}

extension CardOverviewMenu: NSMenuDelegate {
    private func row(of menu: NSMenu) -> Row? {
        rows.first { $0.menu === menu }
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        guard let row = row(of: menu) else { return }
        CardMenu.fill(menu, description: row.item.title, sections: reader.report(for: row.card))
        row.actionMenu.prepare(menu, for: row.card)
    }

    public func menuWillOpen(_ menu: NSMenu) {
        row(of: menu)?.actionMenu.open()
    }

    public func menuDidClose(_ menu: NSMenu) {
        row(of: menu)?.actionMenu.close(menu)
    }
}
