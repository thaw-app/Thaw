//
//  CardPanels.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// A card in a small panel below the menu bar.
struct OpenPanel: Equatable {
    enum Reason {
        case hover
        case peek
    }

    let card: Card
    let reason: Reason
}

enum PointerEvent: Equatable {
    case entered(Card)
    case left(Card)
    case enteredPanel
    case leftPanel
    case openedMenu(Card)
    /// An open menu keeps the pointer's moves to itself, so where the pointer is comes along.
    case closedMenu(Card, isOverItem: Bool)
}

/// Turns the pointer and the readings into the one panel that is open. It sleeps until something is due, so an idle
/// menu bar costs nothing.
@MainActor
final class CardPanels {
    private let show: (OpenPanel?) -> Void
    private var hover = CardHover()
    private var peek = CardPeek()
    private var open: OpenPanel?
    private var openMenu: Card?
    private var alarm: Task<Void, Never>?

    var opensOnHover = false {
        didSet {
            guard oldValue != opensOnHover else { return }
            hover = CardHover()
            update()
        }
    }

    var peeks = false {
        didSet {
            guard oldValue != peeks else { return }
            peek = CardPeek()
            update()
        }
    }

    init(show: @escaping (OpenPanel?) -> Void) {
        self.show = show
    }

    isolated deinit {
        alarm?.cancel()
    }

    func handle(_ event: PointerEvent) {
        let now = ContinuousClock.now
        switch event {
        case let .entered(card): hover.enter(card, now: now)
        case let .left(card): hover.leave(card, now: now)
        case .enteredPanel: hover.setOverPanel(true, now: now)
        case .leftPanel: hover.setOverPanel(false, now: now)
        case let .openedMenu(card):
            openMenu = card
            hover.click(card)
        // Sliding along the menu bar may open the next menu before the last one says it closed.
        case let .closedMenu(card, isOverItem) where openMenu == card:
            openMenu = nil
            if !isOverItem {
                hover.leave(card, now: now)
            }
        case .closedMenu: break
        }
        update()
    }

    func absorb(_ state: PeekState, of card: Card) {
        guard peeks else { return }
        peek.update(card, state, now: .now)
        update()
    }

    /// For a card whose item is gone.
    func forget(_ card: Card) {
        hover.leave(card, now: .now)
        peek.forget(card, now: .now)
        if openMenu == card {
            openMenu = nil
        }
        if hover.shown == card {
            hover = CardHover()
        }
        update()
    }

    /// For when nothing is read. What changes meanwhile is no news afterwards.
    func close() {
        hover = CardHover()
        peek = CardPeek()
        update()
    }

    private func update() {
        let now = ContinuousClock.now
        if opensOnHover {
            hover.advance(now: now)
        }
        // Whoever looks at a panel or a menu already doesn't need another.
        if hover.shown != nil || openMenu != nil {
            peek.dismiss()
        }
        peek.advance(now: now)
        let next = hover.shown.map { OpenPanel(card: $0, reason: .hover) } ?? peek.shown.map { OpenPanel(card: $0, reason: .peek) }
        if next != open {
            open = next
            show(next)
        }
        schedule()
    }

    private func schedule() {
        alarm?.cancel()
        alarm = nil
        guard let deadline = [opensOnHover ? hover.deadline : nil, peek.deadline].compactMap(\.self).min() else { return }
        alarm = Task { [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            if !Task.isCancelled {
                self?.update()
            }
        }
    }
}
