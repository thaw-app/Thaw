//
//  CardSettingsRows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// The saved choices as the settings show and change them.
@MainActor
@Observable
public final class CardChoices {
    private(set) var settings: CardSettings
    @ObservationIgnored private let store: CardSettingsStore

    public init(store: CardSettingsStore = .shared) {
        self.store = store
        settings = store.load()
    }

    /// Whether any widget is in the menu bar, as the options are about those.
    public var hasMenuBarCards: Bool {
        !settings.cards(on: .menuBar).isEmpty
    }

    func setVisibility(_ visibility: CardVisibility, of card: Card) {
        save { try $0.setVisibility(visibility, of: card) }
    }

    func set(_ option: CardOption, _ isOn: Bool) {
        save { try $0.set(option, isOn) }
    }

    /// A choice that could not be saved goes back to what the file says.
    private func save(_ change: (CardSettingsStore) throws -> CardSettings) {
        settings = (try? change(store)) ?? store.load()
    }
}

/// One row for each widget, with everything about when it shows in a single menu.
public struct CardVisibilityRows: View {
    /// As wide as the widest symbol, so the names line up.
    private static let iconWidth: CGFloat = 24

    private let choices: CardChoices

    public init(_ choices: CardChoices) {
        self.choices = choices
    }

    public var body: some View {
        ForEach(Card.allCases) { card in
            Picker(selection: Binding(get: { choices.settings.visibility(of: card) }, set: { choices.setVisibility($0, of: card) })) {
                Text("Off").tag(CardVisibility.off)
                Text("Always").tag(CardVisibility.always)
                Divider()
                ForEach(card.alertReasons, id: \.self) { Text(card.alertTitle($0)).tag(CardVisibility.onlyWhen($0)) }
            } label: {
                Label {
                    Text(card.title)
                } icon: {
                    Image(systemName: card.symbol)
                        .foregroundStyle(.secondary)
                        .frame(width: Self.iconWidth)
                }
            }
        }
    }
}

/// The options for every widget in the menu bar.
public struct CardOptionRows: View {
    private let choices: CardChoices
    private let canAskForAttention: Bool

    /// canAskForAttention says whether the app can have a hidden menu bar card shown.
    public init(_ choices: CardChoices, canAskForAttention: Bool = false) {
        self.choices = choices
        self.canAskForAttention = canAskForAttention
    }

    public var body: some View {
        option(.openOnHover, "Open on hover", detail: "Rest the pointer on a card in the menu bar to see more. Clicking still opens its menu.")
        option(.peek, "Show changes briefly", detail: "A menu bar card appears for a moment when the sound, the charger or the connection changes, or a device’s battery runs low.")
        if canAskForAttention {
            option(.asksForAttention, "Show hidden cards that need attention", detail: "A card Thaw hides comes back while something is wrong, such as a low battery, a lost connection or a hot Mac, for five minutes at most.")
        }
    }

    private func option(_ option: CardOption, _ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        Toggle(isOn: Binding(get: { choices.settings.isOn(option) }, set: { choices.set(option, $0) })) {
            Text(title)
            Text(detail)
        }
    }
}
