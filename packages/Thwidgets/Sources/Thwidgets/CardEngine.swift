//
//  CardEngine.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation

/// One card on screen. Each is observed by itself, so a new reading redraws its card alone.
@MainActor
@Observable
public final class CardModel: Identifiable {
    public let card: Card
    /// The last reading, kept while hidden so a card is never blank when it comes back.
    public internal(set) var content: CardContent?
    /// Whether there is nothing to show, as with the batteries of devices while none is connected.
    var isAbsent = false

    /// Told after each reading, for a surface that isn't drawn by SwiftUI.
    @ObservationIgnored var onReading: (() -> Void)?

    public nonisolated var id: Card {
        card
    }

    init(card: Card) {
        self.card = card
    }

    /// Only a change is told to who observes it.
    func set(isAbsent: Bool) {
        if self.isAbsent != isAbsent {
            self.isAbsent = isAbsent
        }
    }
}

/// Feeds the cards of one surface, only while that surface can be seen.
@MainActor
@Observable
public final class CardEngine {
    /// The chosen cards, with those that have nothing to show at the moment.
    private(set) var placed: [CardModel] = []

    public var models: [CardModel] {
        placed.filter { !$0.isAbsent }
    }

    @ObservationIgnored private let surface: CardSurface
    @ObservationIgnored private let store: CardSettingsStore
    @ObservationIgnored private let reader: any CardReader
    @ObservationIgnored private let firstReadingDelay: Duration
    @ObservationIgnored private var loop: Task<Void, Never>?
    /// The wait for the next reading, by itself so it can be cut short.
    @ObservationIgnored private var pause: Task<Void, Never>?
    /// The latest reading asked for by each card's menu.
    @ObservationIgnored private var menuReadings: [Card: Task<Void, Never>] = [:]
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    /// When each card is read next, planned once the first readings are in.
    @ObservationIgnored private var due: [Card: ContinuousClock.Instant] = [:]
    @ObservationIgnored private var isPlanned = false
    /// The cards whose chart goes on with their next reading.
    @ObservationIgnored private var charted: Set<Card> = []
    /// How long the cards that nobody can see go between two readings.
    @ObservationIgnored var quietInterval = Duration.seconds(60)
    @ObservationIgnored private(set) var readsRatesSlowly = false

    /// Cards nobody can see, though the others can be. They are read when the system announces something about them,
    /// and those it tells nothing about at a slow pace, all together.
    @ObservationIgnored package var quiet: Set<Card> = [] {
        didSet {
            if oldValue != quiet {
                changePace(from: oldValue)
            }
        }
    }

    /// Whether the window or menu that holds the cards is on screen.
    @ObservationIgnored public var isPresented = false {
        didSet {
            guard oldValue != isPresented else { return }
            if isPresented {
                reload()
            }
            update()
        }
    }

    /// Whether the cards are part of what that window shows now.
    @ObservationIgnored public var isMounted = false {
        didSet { update() }
    }

    public var isReading: Bool {
        loop != nil
    }

    public init(
        surface: CardSurface,
        store: CardSettingsStore = .shared,
        reader: any CardReader = SystemReader(),
        firstReadingDelay: Duration = .milliseconds(300)
    ) {
        self.surface = surface
        self.store = store
        self.reader = reader
        self.firstReadingDelay = firstReadingDelay
        reload()
    }

    /// Takes over what was saved. Cards that stay keep their model and with it their reading.
    public func reload() {
        let settings = store.load()
        readsRatesSlowly = settings.isOn(.readsRatesSlowly)
        let chosen = settings.cards(on: surface)
        let present = Set(chosen.filter(reader.has))
        let cards = chosen.filter { $0.isRemovable || present.contains($0) }
        defer {
            for model in placed {
                model.set(isAbsent: !present.contains(model.card))
            }
        }
        guard cards != placed.map(\.card) else { return }
        let current = Dictionary(uniqueKeysWithValues: placed.map { ($0.card, $0) })
        placed = cards.map { current[$0] ?? CardModel(card: $0) }
        stop()
        update()
    }

    /// Reads a card before its time, for who opened its menu. Its chart goes on.
    func read(_ card: Card) {
        guard isReading, let model = placed.first(where: { $0.card == card }) else { return }
        menuReadings[card]?.cancel()
        menuReadings[card] = Task(priority: .utility) { [reader, charted] in
            await Self.refresh([model], from: reader, continuing: charted)
        }
    }

    private func update() {
        if isPresented, isMounted, !placed.isEmpty {
            start()
        } else {
            stop()
        }
    }

    private func stop() {
        loop?.cancel()
        loop = nil
        pause?.cancel()
        menuReadings.values.forEach { $0.cancel() }
        menuReadings = [:]
        listeners.forEach { $0.cancel() }
        listeners = []
        due = [:]
        isPlanned = false
        charted = []
    }

    private func start() {
        guard loop == nil else { return }
        let models = placed
        let reader = reader
        let delay = firstReadingDelay
        listeners = models.compactMap { model in
            reader.announcements(for: model.card).map { listen(to: $0, for: model) }
        }
        loop = Task(priority: .utility) { [weak self] in
            await reader.restart()
            // A rate needs two readings, so the first is taken once a little time has passed.
            await Self.refresh(models.filter { !$0.card.isRate }, from: reader)
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.plan()
            while !Task.isCancelled, let next = await self?.readDue() {
                await self?.wait(until: next)
            }
        }
    }

    private func plan() {
        let now = ContinuousClock.now
        isPlanned = true
        for card in placed.map(\.card) {
            due[card] = card.isRate && !quiet.contains(card) ? now : next(card, after: now)
        }
    }

    /// The cards nobody can see share their moment, so together they wake the app once.
    private func next(_ card: Card, after now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        guard quiet.contains(card) else { return card.interval(readsRatesSlowly: readsRatesSlowly).map { now + $0 } }
        guard card.isSampledUnseen else { return nil }
        let shared = due.filter { quiet.contains($0.key) && $0.value > now + Self.leeway }.values.min()
        return shared ?? now + quietInterval
    }

    /// Reads the cards that are due and returns when the next one is.
    private func readDue() async -> ContinuousClock.Instant {
        // Cards due within the leeway join this pass instead of waking the app again.
        let now = ContinuousClock.now
        let ready = placed.filter { model in due[model.card].map { $0 <= now + Self.leeway } ?? false }
        await Self.refresh(ready, from: reader, continuing: charted)
        guard !Task.isCancelled else { return now }
        for card in ready.map(\.card) {
            due[card] = next(card, after: now)
            if !quiet.contains(card) {
                charted.insert(card)
            }
        }
        return due.values.min() ?? now + Self.idle
    }

    private func wait(until next: ContinuousClock.Instant) async {
        let pause = Task(priority: .utility) {
            _ = try? await Task.sleep(until: next, tolerance: Self.leeway, clock: .continuous)
        }
        self.pause = pause
        await withTaskCancellationHandler { await pause.value } onCancel: { pause.cancel() }
    }

    /// A card that can be seen again is read at once. The others keep their pace and their charts.
    private func changePace(from old: Set<Card>) {
        guard isPlanned else { return }
        let now = ContinuousClock.now
        for card in placed.map(\.card) where old.contains(card) != quiet.contains(card) {
            charted.remove(card)
            due[card] = quiet.contains(card) ? next(card, after: now) : now
        }
        pause?.cancel()
    }

    private static let leeway = Duration.milliseconds(500)
    /// With only cards that wait for an announcement, there is nothing to wake up for.
    private static let idle = Duration.seconds(24 * 60 * 60)
    /// One change can be announced several times in a row. The first is read at once and the rest together.
    private static let announcementPause = Duration.milliseconds(200)

    private func listen(to announcements: AsyncStream<Void>, for model: CardModel) -> Task<Void, Never> {
        Task(priority: .utility) { [weak self, reader, announcementPause = Self.announcementPause] in
            for await _ in announcements {
                // A rate is read often enough while it can be seen, and a short measure would only make it jump.
                if model.card.isRate, self?.quiet.contains(model.card) == false { continue }
                await Self.refresh([model], from: reader)
                try? await Task.sleep(for: announcementPause)
            }
        }
    }

    /// The first pass after a gap starts the chart over, so it never joins readings from before and after it.
    private static func refresh(_ models: [CardModel], from reader: any CardReader, continuing charted: Set<Card> = []) async {
        guard !models.isEmpty, !Task.isCancelled else { return }
        let samples = await reader.samples(for: models.map(\.card))
        guard !Task.isCancelled else { return }
        for model in models {
            guard let sample = samples[model.card] else { continue }
            if case let .devices(devices) = sample {
                model.set(isAbsent: devices.isEmpty)
            }
            let content = CardContent(sample, after: charted.contains(model.card) ? model.content : nil, condition: reader.condition(of: model.card))
            if content != model.content {
                model.content = content
            }
            model.onReading?()
        }
    }
}
