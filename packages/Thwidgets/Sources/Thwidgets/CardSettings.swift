//
//  CardSettings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Which cards show where.
public struct CardSettings: Equatable, Sendable {
    /// Kept as text, so a card or place that only a newer version knows survives a save by an older one.
    struct Entry: Codable, Equatable {
        var card: String
        var placement: String
        /// Whether its menu bar item shows only when there is something to see. Missing means always.
        var onlyWhenNeeded: Bool?
        /// What it waits for. Missing means the card's own limit.
        var alert: String?
    }

    var entries: [Entry]

    public init() {
        entries = []
    }

    /// Off until chosen.
    public func placement(of card: Card) -> CardPlacement {
        guard let entry = entries.first(where: { $0.card == card.rawValue }) else { return .off }
        return CardPlacement(rawValue: entry.placement) ?? .off
    }

    /// The saved choice as the settings can show it.
    func offeredPlacement(of card: Card) -> CardPlacement {
        placement(of: card).shows(on: .menuBar) ? .menuBar : .off
    }

    public mutating func place(_ card: Card, _ placement: CardPlacement) {
        if let index = entries.firstIndex(where: { $0.card == card.rawValue }) {
            entries[index].placement = placement.rawValue
        } else {
            entries.append(Entry(card: card.rawValue, placement: placement.rawValue))
        }
    }

    public func showsOnlyWhenNeeded(_ card: Card) -> Bool {
        entries.first { $0.card == card.rawValue }?.onlyWhenNeeded ?? false
    }

    public mutating func setShowsOnlyWhenNeeded(_ card: Card, _ isOn: Bool) {
        if let index = entries.firstIndex(where: { $0.card == card.rawValue }) {
            entries[index].onlyWhenNeeded = isOn
        } else {
            entries.append(Entry(card: card.rawValue, placement: CardPlacement.off.rawValue, onlyWhenNeeded: isOn))
        }
    }

    /// Nil for an item that always shows. A reason only a newer version knows reads as the card's own limit.
    func alertReason(for card: Card) -> CardAlertReason? {
        guard showsOnlyWhenNeeded(card) else { return nil }
        let saved = entries.first { $0.card == card.rawValue }?.alert.flatMap(CardAlertReason.init)
        return saved.flatMap { card.alertReasons.contains($0) ? $0 : nil } ?? .usual
    }

    mutating func setAlertReason(_ reason: CardAlertReason?, for card: Card) {
        setShowsOnlyWhenNeeded(card, reason != nil)
        if let index = entries.firstIndex(where: { $0.card == card.rawValue }) {
            entries[index].alert = reason == .usual ? nil : reason?.rawValue
        }
    }

    func visibility(of card: Card) -> CardVisibility {
        guard offeredPlacement(of: card) == .menuBar else { return .off }
        return alertReason(for: card).map(CardVisibility.onlyWhen) ?? .always
    }

    /// A card that already shows in the menu bar keeps where else it shows.
    mutating func setVisibility(_ visibility: CardVisibility, of card: Card) {
        if visibility == .off {
            place(card, .off)
            return
        }
        if offeredPlacement(of: card) == .off {
            place(card, .menuBar)
        }
        if case let .onlyWhen(reason) = visibility {
            setAlertReason(reason, for: card)
        } else {
            setAlertReason(nil, for: card)
        }
    }

    public func cards(on surface: CardSurface) -> [Card] {
        Card.allCases.filter { placement(of: $0).shows(on: surface) }
    }
}

/// When a card's menu bar item shows: where the card is and what it waits for, as one choice.
enum CardVisibility: Hashable {
    case off
    case always
    case onlyWhen(CardAlertReason)
}

/// A choice for all the items in the menu bar.
enum CardOption: String {
    /// The pointer resting on an item opens its panel.
    case openOnHover = "option.openOnHover"
    /// A card shows itself for a moment when something changes.
    case peek = "option.peek"
    /// A card the menu bar's manager hides asks to be shown while something is wrong.
    case asksForAttention = "option.asksForAttention"
    /// The cards that measure a rate are read half as often.
    case readsRatesSlowly = "option.readsRatesSlowly"
}

/// An option is saved as if it were a card, since a version from before there were any keeps the cards it doesn't know.
extension CardSettings {
    private static let on = "on"

    func isOn(_ option: CardOption) -> Bool {
        entries.first { $0.card == option.rawValue }?.placement == Self.on
    }

    mutating func set(_ option: CardOption, _ isOn: Bool) {
        let state = isOn ? Self.on : CardPlacement.off.rawValue
        if let index = entries.firstIndex(where: { $0.card == option.rawValue }) {
            entries[index].placement = state
        } else {
            entries.append(Entry(card: option.rawValue, placement: state))
        }
    }
}

/// The settings file. A change is announced to every process that reads it, so none has to watch the file.
public struct CardSettingsStore: Sendable {
    public static let shared = CardSettingsStore(
        file: URL.applicationSupportDirectory.appending(path: "ThawCards/Cards.json")
    )

    static let changed = Notification.Name("org.thaw.cards.changed")

    private let file: URL

    var path: String {
        file.path(percentEncoded: false)
    }

    public init(file: URL) {
        self.file = file
    }

    public func load() -> CardSettings {
        var settings = CardSettings()
        if let data = try? Data(contentsOf: file), let entries = try? JSONDecoder().decode([CardSettings.Entry].self, from: data) {
            settings.entries = entries
        }
        return settings
    }

    @discardableResult
    public func place(_ card: Card, _ placement: CardPlacement) throws -> CardSettings {
        try update { $0.place(card, placement) }
    }

    @discardableResult
    func setVisibility(_ visibility: CardVisibility, of card: Card) throws -> CardSettings {
        try update { $0.setVisibility(visibility, of: card) }
    }

    @discardableResult
    func set(_ option: CardOption, _ isOn: Bool) throws -> CardSettings {
        try update { $0.set(option, isOn) }
    }

    /// Keeps a file that makes no sense instead of saving over it. One that can't be read at all stops the save.
    private func setAsideIfDamaged() throws {
        guard FileManager.default.fileExists(atPath: path) else { return }
        let data = try Data(contentsOf: file)
        guard (try? JSONDecoder().decode([CardSettings.Entry].self, from: data)) == nil else { return }
        try data.write(to: unusedDamagedFile(), options: .atomic)
    }

    /// A name no earlier damaged file has: Cards.json.damaged, then Cards.json.damaged-2 and so on.
    private func unusedDamagedFile() -> URL {
        var candidate = file.appendingPathExtension("damaged")
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = file.appendingPathExtension("damaged-\(number)")
            number += 1
        }
        return candidate
    }

    /// Holds off saves by any process until the result is closed. Each save replaces the file, so the folder is locked.
    private func lockFolder() throws -> Int32 {
        let folder = open(file.deletingLastPathComponent().path(percentEncoded: false), O_RDONLY | O_CLOEXEC)
        guard folder >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        // On a disk that cannot lock, saving without it beats not saving.
        while flock(folder, LOCK_EX) != 0, errno == EINTR {
            continue
        }
        return folder
    }

    /// Changes the file as it is now, so what another process saved stays.
    private func update(_ change: (inout CardSettings) -> Void) throws -> CardSettings {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let lock = try lockFolder()
        defer { close(lock) }
        try setAsideIfDamaged()
        var settings = load()
        change(&settings)
        try JSONEncoder().encode(settings.entries).write(to: file, options: .atomic)
        DistributedNotificationCenter.default().postNotificationName(Self.changed, object: path, userInfo: nil, deliverImmediately: true)
        return settings
    }
}
