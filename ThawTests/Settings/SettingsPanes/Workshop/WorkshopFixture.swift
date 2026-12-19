//
//  WorkshopFixture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// A bar the workshop tests share: Alpha, Timer and Clock showing, which macOS keeps in place, and Beta and Gamma
/// hidden. On a 400 pt stage, revealed, the apps sit at Beta 228, Gamma 248, Alpha 272, Timer 302 and Clock 342.
@MainActor
enum WorkshopFixture {
    static let alpha = ItemsFixture.item("Alpha", width: 30)
    static let timer = ItemsFixture.item("Timer", width: 40)
    static let clock = ItemsFixture.item("Clock", width: 50)
    static let beta = ItemsFixture.item("Beta", width: 20)
    static let gamma = ItemsFixture.item("Gamma", width: 24)

    static let stageWidth: CGFloat = 400

    static let bar: [MenuBarSectionName: [MenuBarItem]] = [
        .visible: [alpha, timer, clock],
        .hidden: [beta, gamma],
    ]

    static func content(_ bar: [MenuBarSectionName: [MenuBarItem]] = bar) -> IconPaneContent {
        IconPaneFixture.content(bar, snapshot: IconPaneFixture.snapshot(bar, assignable: [clock: [.visible]], fixed: [clock]))
    }

    static func app(_ item: MenuBarItem, in content: IconPaneContent = content()) throws -> IconPaneApp {
        try #require(content.apps.first { $0.id == id(item) })
    }

    static func id(_ item: MenuBarItem) -> String {
        IconPaneApp.key(for: item)
    }

    static func moves(_ change: WorkshopChange) -> [LayoutBatchMove] {
        IconPaneFixture.moves(change.command)
    }

    static func widths(_ content: IconPaneContent) -> [String: CGFloat] {
        Dictionary(uniqueKeysWithValues: content.apps.map { ($0.id, WorkshopBar.width(of: [$0.item])) })
    }

    static func bar(
        _ content: IconPaneContent = content(),
        reveal: WorkshopReveal = .hidden,
        stageWidth: CGFloat = stageWidth,
        carried: Set<String> = [],
        gap: WorkshopBar.Gap? = nil
    ) -> WorkshopBar {
        WorkshopBar(
            rows: WorkshopPending.rows(content.sections, content: content, pending: []),
            widths: widths(content),
            reveal: reveal,
            stageWidth: stageWidth,
            carried: carried,
            gap: gap
        )
    }

    /// The handle on the drawn bar's first boundary, between Hidden and Visible unless Always Hidden is revealed.
    static func handle(_ content: IconPaneContent = content(), reveal: WorkshopReveal = .hidden) throws -> WorkshopHandle {
        let drawn = Self.bar(content, reveal: reveal)
        return try WorkshopHandle(boundary: #require(drawn.boundaries.first), bar: drawn, content: content)
    }

    /// A source that reads content, records the moves it is asked for, and lands them unless told not to.
    @MainActor
    final class Source {
        var content: IconPaneContent
        var lands = true
        private(set) var moves = [[LayoutBatchMove]]()
        private(set) var undos = [(forward: [LayoutBatchMove], restoring: [LayoutBatchMove])]()
        private(set) var taps = [ThawTap]()
        private(set) var remembered = [WorkshopStyle]()

        init(_ content: IconPaneContent = WorkshopFixture.content()) {
            self.content = content
        }

        func model(style: WorkshopStyle = .sections) -> WorkshopModel {
            let model = WorkshopModel(environment: WorkshopModel.Environment(
                source: IconPaneSource(
                    content: { [unowned self] in content },
                    refusal: { nil },
                    perform: { _ in /* Nothing else runs. */ },
                    picture: { _, _ in AnyView(EmptyView()) },
                    move: { [unowned self] moves, _ in
                        self.moves.append(moves)
                        return lands ? moves : []
                    }
                ),
                recordUndo: { [unowned self] in undos.append(($0, $1)) },
                play: { [unowned self] in
                    if let tap = $0 {
                        taps.append(tap)
                    }
                },
                style: style,
                rememberStyle: { [unowned self] in remembered.append($0) },
                springDelay: .zero
            ))
            model.show(content)
            model.stageFrame = CGRect(x: 0, y: 0, width: WorkshopFixture.stageWidth, height: WorkshopStage.height)
            return model
        }
    }

    /// Lets the main actor run until condition holds, a turn at a time.
    static func turns(until condition: () -> Bool) async {
        var turns = 0
        while !condition(), turns < 100 {
            await Task.yield()
            turns += 1
        }
    }
}
