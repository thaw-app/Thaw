//
//  CardOverview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation
import SwiftUI

/// One reading of several cards, taken when asked for and left alone after that.
@MainActor
@Observable
public final class CardOverview {
    public static let usualCards: [Card] = [.cpu, .memory, .network, .battery, .storage]

    let models: [CardModel]

    @ObservationIgnored private let reader: any CardReader
    @ObservationIgnored private let measuringTime: Duration
    @ObservationIgnored private var reading: Task<Void, Never>?

    public convenience init(cards: [Card] = CardOverview.usualCards) {
        self.init(cards: cards, reader: SystemReader())
    }

    init(cards: [Card], reader: any CardReader, measuringTime: Duration = .milliseconds(500)) {
        self.reader = reader
        self.measuringTime = measuringTime
        models = cards.filter(reader.has).map(CardModel.init)
    }

    /// Reads each card once. A rate comes last, as it is measured between two moments.
    public func take() {
        reading?.cancel()
        reading = Task { [weak self, reader, measuringTime, cards = models.map(\.card)] in
            let (rates, others) = (cards.filter(\.isRate), cards.filter { !$0.isRate })
            if !rates.isEmpty {
                await reader.restart()
            }
            await self?.show(reader.samples(for: others))
            guard !rates.isEmpty, (try? await Task.sleep(for: measuringTime)) != nil else { return }
            await self?.show(reader.samples(for: rates))
        }
    }

    private func show(_ samples: [Card: CardSample]) {
        guard !Task.isCancelled else { return }
        for model in models {
            guard let sample = samples[model.card] else { continue }
            var content = CardContent(sample, after: nil, condition: reader.condition(of: model.card))
            // One reading makes no chart.
            if case let .chart(values) = content.graphic {
                content.graphic = model.card == .cpu ? .gauge(values.last ?? 0) : .status(isProblem: content.condition == .offline)
            }
            model.content = content
        }
    }
}

public struct CardOverviewGrid: View {
    private let overview: CardOverview

    public init(_ overview: CardOverview) {
        self.overview = overview
    }

    public var body: some View {
        CardRows(models: overview.models, longest: 3)
    }
}
