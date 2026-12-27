//
//  CardViews.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// A window's row of cards.
public struct CardGrid: View {
    private let engine: CardEngine

    public init(engine: CardEngine) {
        self.engine = engine
    }

    public var body: some View {
        CardRows(models: engine.models)
            .onAppear { engine.isMounted = true }
            .onDisappear { engine.isMounted = false }
    }
}

struct CardRows: View {
    let models: [CardModel]
    var longest = 4

    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows, id: \.first?.card) { row in
                HStack(spacing: 8) {
                    ForEach(row) { CardView(model: $0) }
                }
            }
        }
    }

    /// One row, or two when the cards would get too narrow to read.
    private var rows: [[CardModel]] {
        guard models.count > longest else { return [models] }
        let middle = (models.count + 1) / 2
        return [Array(models[..<middle]), Array(models[middle...])]
    }
}

struct CardView: View {
    static let height: CGFloat = 76

    let model: CardModel

    var body: some View {
        let content = model.content
        VStack(alignment: .leading, spacing: 4) {
            Label(model.card.title, systemImage: content?.symbol ?? model.card.symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(content?.value ?? "–")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                Text(content?.detail ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            CardGraphic(graphic: content?.graphic ?? .gauge(0))
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .topLeading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.card.title)
        .accessibilityValue(content.map { "\($0.value) \($0.detail)" } ?? "No reading")
    }
}

/// Drawn as single shapes, so a card adds few layers.
private struct CardGraphic: View {
    let graphic: CardContent.Graphic

    var body: some View {
        switch graphic {
        case let .chart(values):
            ChartLine(values: values)
                .stroke(.tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .frame(height: 16)
        case let .gauge(percent):
            ZStack {
                Bar(percent: 100).fill(.quaternary)
                Bar(percent: percent).fill(.tint)
            }
            .frame(height: 4)
        case let .status(isProblem):
            Bar(percent: 100)
                .fill(isProblem ? AnyShapeStyle(.orange) : AnyShapeStyle(.tint))
                .frame(width: 24, height: 4)
        }
    }
}

private struct Bar: Shape {
    let percent: Int

    nonisolated func path(in rect: CGRect) -> Path {
        guard percent > 0 else { return Path() }
        let width = max(rect.width * CGFloat(percent) / 100, rect.height)
        return Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height), cornerRadius: rect.height / 2)
    }
}

struct ChartLine: Shape {
    let values: [Int]

    /// The newest value sits at the right edge, so a short history grows in from there.
    nonisolated func path(in rect: CGRect) -> Path {
        guard values.count > 1 else { return Path() }
        let step = rect.width / CGFloat(CardContent.historyLength - 1)
        let start = rect.maxX - step * CGFloat(values.count - 1)
        var path = Path()
        path.addLines(values.enumerated().map { index, value in
            CGPoint(x: start + step * CGFloat(index), y: rect.maxY - rect.height * CGFloat(value) / 100)
        })
        return path
    }
}

/// Which cards show in the menu bar, for the settings.
public struct CardPlacementRows: View {
    private let store: CardSettingsStore
    private let canAskForAttention: Bool
    @State private var settings: CardSettings

    /// canAskForAttention says whether the app can have a hidden menu bar card shown.
    public init(store: CardSettingsStore = .shared, canAskForAttention: Bool = false) {
        self.store = store
        self.canAskForAttention = canAskForAttention
        _settings = State(initialValue: store.load())
    }

    public var body: some View {
        ForEach(Card.allCases) { card in
            Picker(card.title, selection: Binding(get: { settings.offeredPlacement(of: card) }, set: { place(card, $0) })) {
                ForEach(CardPlacement.offered, id: \.self) { Text($0.title).tag($0) }
            }
            if settings.placement(of: card).shows(on: .menuBar) {
                alertChoice(card)
                    .padding(.leading, 16)
            }
        }
        if !settings.cards(on: .menuBar).isEmpty {
            option(.openOnHover, "Open on hover", detail: "Rest the pointer on a card in the menu bar to see more. Clicking still opens its menu.")
            option(.peek, "Show changes briefly", detail: "A menu bar card appears for a moment when the sound, the charger or the connection changes, or a device’s battery runs low.")
            if canAskForAttention {
                option(.asksForAttention, "Show hidden cards that need attention", detail: "A card Thaw hides comes back while something is wrong, such as a low battery, a lost connection or a hot Mac, for five minutes at most.")
            }
        }
    }

    private func option(_ option: CardOption, _ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        Toggle(isOn: Binding(get: { settings.isOn(option) }, set: { set(option, $0) })) {
            Text(title)
            Text(detail)
        }
    }

    private func set(_ option: CardOption, _ isOn: Bool) {
        settings = (try? store.set(option, isOn)) ?? store.load()
    }

    @ViewBuilder
    private func alertChoice(_ card: Card) -> some View {
        if card.alertReasons.count > 1 {
            Picker("Show", selection: Binding(get: { settings.alertReason(for: card) }, set: { setAlertReason($0, for: card) })) {
                Text("Always").tag(CardAlertReason?.none)
                ForEach(card.alertReasons, id: \.self) { Text(card.alertTitle($0)).tag(Optional($0)) }
            }
        } else {
            Toggle(card.alertTitle(.usual), isOn: Binding(get: { settings.showsOnlyWhenNeeded(card) }, set: { setAlertReason($0 ? .usual : nil, for: card) }))
        }
    }

    private func setAlertReason(_ reason: CardAlertReason?, for card: Card) {
        settings = (try? store.setAlertReason(reason, for: card)) ?? store.load()
    }

    /// A choice that could not be saved goes back to what the file says.
    private func place(_ card: Card, _ placement: CardPlacement) {
        settings = (try? store.place(card, placement)) ?? store.load()
    }
}
