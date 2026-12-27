//
//  CardReport.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What a card knows beyond its reading, for the menu its item opens.
public struct CardSection: Equatable, Sendable {
    public let title: String
    public let lines: [String]
}

/// The last few things that happened, newest first.
struct RecentEvents {
    static let limit = 8

    private var events: [(date: Date, message: String)] = []

    mutating func add(_ messages: [String], at date: Date) {
        events = Array((messages.reversed().map { (date, $0) } + events).prefix(Self.limit))
    }

    var section: CardSection? {
        guard !events.isEmpty else { return nil }
        return CardSection(title: "Recent", lines: events.map { "\($0.date.formatted(date: .omitted, time: .shortened))  \($0.message)" })
    }
}
