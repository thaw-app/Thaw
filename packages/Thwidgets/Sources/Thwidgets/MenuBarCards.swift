//
//  MenuBarCards.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Where the menu bar's items are made: the menu bar in the app, a stand-in in tests.
@MainActor
protocol CardItemHost: AnyObject {
    func add(_ card: Card)
    func remove(_ card: Card)
    /// A complete draw is dearer and renews everything the system keeps of the item.
    func draw(_ content: BarContent, in card: Card, isComplete: Bool)
    func setVisible(_ isVisible: Bool, _ card: Card)
    /// Whether the pointer's visits to the items are told.
    func setWatchesPointer(_ isOn: Bool)
    func show(_ panel: OpenPanel?, of model: CardModel?)
}

/// Keeps one live item in the menu bar for each card placed there.
@MainActor
public final class MenuBarCards {
    private let engine: CardEngine
    private let store: CardSettingsStore
    private let host: any CardItemHost
    private let refreshInterval: Duration
    private var drawn: [Card: Drawing] = [:]
    private var visible: [Card: Bool] = [:]
    /// The cards that show only when needed.
    private var alerts: [Card: CardAlert] = [:]
    /// What the hidden cards ask for, while they may ask.
    private var attention: [Card: CardAttention] = [:]
    /// Cards that are about to show and wait for their reading.
    private var arriving: Set<Card> = []
    /// For cards whose next reading may be far off.
    private var checks: [Card: Task<Void, Never>] = [:]
    private lazy var panels = CardPanels { [weak self] panel in
        guard let self else { return }
        host.show(panel, of: engine.placed.first { $0.card == panel?.card })
    }

    private var isAwake = true
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    private struct Drawing {
        let bar: BarContent
        let content: CardContent?
        let refreshed: ContinuousClock.Instant
    }

    /// A card that takes longer to read shows what it last knew, so nobody waits for it.
    private static let arrivalLimit = Duration.milliseconds(250)

    /// The cards whose items are hidden, for when the menu bar is being tidied. They keep their place and are read at a
    /// slow pace, and one that is let out again is read before it shows.
    public var hiddenCards: Set<Card> = [] {
        didSet {
            if oldValue != hiddenCards {
                changeVisibility(from: oldValue)
            }
        }
    }

    /// Told that a hidden card should be shown, and later that it no longer has to be. Only with the option on.
    public var onAttention: ((Card, Bool) -> Void)?

    public convenience init(store: CardSettingsStore = .shared, openSettings: @escaping () -> Void) {
        let reader = SystemReader()
        let host = StatusItemHost(report: reader.report, openSettings: openSettings)
        self.init(engine: CardEngine(surface: .menuBar, store: store, reader: reader), store: store, host: host)
        host.onOpen = { [weak self] in self?.redraw($0) }
        host.onLook = { [weak self] in self?.renew($0) }
        host.onPointer = { [weak self] in self?.panels.handle($0) }
    }

    init(engine: CardEngine, store: CardSettingsStore, host: any CardItemHost, refreshInterval: Duration = .seconds(30)) {
        self.engine = engine
        self.store = store
        self.host = host
        self.refreshInterval = refreshInterval
    }

    isolated deinit {
        for (center, observer) in observers {
            center.removeObserver(observer)
        }
    }

    public func start() {
        guard observers.isEmpty else { return }
        observe(DistributedNotificationCenter.default(), CardSettingsStore.changed, object: store.path) { $0.reload() }
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.setAwake(false) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.setAwake(true) }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { bar in
            bar.engine.placed.forEach { bar.redraw($0.card) }
        }
        engine.isMounted = true
        reload()
        updateReading()
    }

    /// Adds and removes items to match what was chosen.
    func reload() {
        engine.reload()
        let cards = engine.placed.map(\.card)
        for card in visible.keys where !cards.contains(card) {
            host.remove(card)
            panels.forget(card)
            checks.removeValue(forKey: card)?.cancel()
            stopAsking(card)
            visible[card] = nil
            drawn[card] = nil
        }
        let settings = store.load()
        alerts = Dictionary(uniqueKeysWithValues: engine.placed.compactMap { model in
            guard let reason = settings.alertReason(for: model.card) else { return nil }
            if let current = alerts[model.card], current.reason == reason { return (model.card, current) }
            // The next reading may be far off, so the last one decides.
            return (model.card, updated(CardAlert(reason: reason), with: model))
        })
        followAttention(of: cards, settings)
        // A new item goes to the left of the others, so the last card is added first.
        for model in engine.placed.reversed() where visible[model.card] == nil {
            host.add(model.card)
            model.onReading = { [weak self, weak model] in
                if let self, let model { absorb(model) }
            }
        }
        engine.placed.forEach(show)
        panels.opensOnHover = settings.isOn(.openOnHover)
        panels.peeks = settings.isOn(.peek)
        host.setWatchesPointer(panels.opensOnHover)
    }

    /// Nobody can see the bar while the displays sleep, so nothing is read for it.
    func setAwake(_ isAwake: Bool) {
        self.isAwake = isAwake
        updateReading()
    }

    private func updateReading() {
        engine.quiet = hiddenCards
        engine.isPresented = isAwake
        if !engine.isPresented {
            panels.close()
        }
    }

    private func changeVisibility(from old: Set<Card>) {
        // Before the start there are no items yet, and they come hidden.
        guard !observers.isEmpty else { return }
        let cards = Set(engine.placed.map(\.card))
        hiddenCards.intersection(cards).forEach(panels.forget)
        let returning = old.subtracting(hiddenCards).intersection(cards)
        arriving = arriving.subtracting(hiddenCards)
        if engine.isReading, !returning.isEmpty {
            arriving.formUnion(returning)
            returning.forEach { drawn[$0] = nil }
            Task { [weak self] in
                try? await Task.sleep(for: Self.arrivalLimit)
                self?.arrive(returning)
            }
        }
        updateReading()
        engine.placed.forEach(show)
    }

    private func arrive(_ cards: Set<Card>) {
        let late = arriving.intersection(cards)
        arriving.subtract(late)
        engine.placed.filter { late.contains($0.card) }.forEach(show)
    }

    private func updated(_ alert: CardAlert, with model: CardModel) -> CardAlert {
        var alert = alert
        alert.update(isNeeded: model.content?.isNeeded(for: alert.reason) ?? false, delay: model.card.alertDelay(alert.reason), now: .now)
        return alert
    }

    private func absorb(_ model: CardModel) {
        // A reading asked for by a menu can end after its card was removed.
        guard engine.placed.contains(where: { $0 === model }) else { return }
        alerts[model.card] = alerts[model.card].map { updated($0, with: model) }
        updateAttention(model)
        checkAgain(model)
        arriving.remove(model.card)
        show(model)
        if !hiddenCards.contains(model.card), let state = model.content?.peekState {
            panels.absorb(state, of: model.card)
        }
    }

    private func followAttention(of cards: [Card], _ settings: CardSettings) {
        guard settings.isOn(.asksForAttention) else {
            attention.keys.forEach(stopAsking)
            return
        }
        for card in cards {
            let reason = card.attentionReason(chosen: settings.alertReason(for: card))
            if attention[card]?.reason != reason {
                stopAsking(card)
                attention[card] = reason.map(CardAttention.init)
            }
        }
    }

    private func stopAsking(_ card: Card) {
        if attention.removeValue(forKey: card)?.isAsking == true {
            onAttention?(card, false)
        }
    }

    private func updateAttention(_ model: CardModel) {
        let card = model.card
        guard var new = attention[card] else { return }
        let wasAsking = new.isAsking
        let isNeeded = model.content?.isNeeded(for: new.reason) ?? false
        new.update(isNeeded: isNeeded, isHidden: hiddenCards.contains(card), delay: card.alertDelay(new.reason), now: .now)
        attention[card] = new
        if new.isAsking != wasAsking {
            onAttention?(card, new.isAsking)
        }
    }

    private func checkAgain(_ model: CardModel) {
        checks.removeValue(forKey: model.card)?.cancel()
        let alert = model.card.interval == nil ? alerts[model.card]?.goesAt : nil
        let request = attention[model.card].flatMap { $0.changesAt(delay: model.card.alertDelay($0.reason)) }
        guard let date = [alert, request].compactMap(\.self).min() else { return }
        checks[model.card] = Task { [weak self, weak model] in
            try? await Task.sleep(until: date, clock: .continuous)
            if !Task.isCancelled, let self, let model {
                absorb(model)
            }
        }
    }

    /// The menu lists the servers as they are now, so the count beside it has to be as new.
    func renew(_ card: Card) {
        if card == .ports {
            engine.read(card)
        }
    }

    /// Draws the latest reading now, however small the change.
    func redraw(_ card: Card) {
        drawn[card] = nil
        if let model = engine.placed.first(where: { $0.card == card }) {
            show(model)
        }
    }

    /// Like an e-reader's page: drawn when a change is worth seeing, and brought fully up to date now and then.
    private func show(_ model: CardModel) {
        guard !arriving.contains(model.card) else { return }
        let isVisible = !hiddenCards.contains(model.card) && !model.isAbsent && alerts[model.card]?.isShown != false
        defer {
            if visible[model.card] != isVisible {
                visible[model.card] = isVisible
                host.setVisible(isVisible, model.card)
                if !isVisible {
                    panels.handle(.left(model.card))
                }
            }
        }
        guard isVisible else { return }
        let bar = BarContent(model.card, model.content)
        let last = drawn[model.card]
        guard last?.bar != bar else { return }
        let now = ContinuousClock.now
        let isComplete = last.map { now - $0.refreshed >= refreshInterval } ?? true
        if !isComplete, let new = model.content, let old = last?.content, !new.isWorthDrawing(after: old) {
            return
        }
        drawn[model.card] = Drawing(bar: bar, content: model.content, refreshed: isComplete ? now : last?.refreshed ?? now)
        host.draw(bar, in: model.card, isComplete: isComplete)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, object: String? = nil, _ action: @escaping @MainActor (MenuBarCards) -> Void) {
        let observer = center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        observers.append((center, observer))
    }
}
