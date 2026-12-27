//
//  SettingsLinkLayoutEditsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// The link between a page and the app's share of it, which can lose the app's answers.
@MainActor
private final class Wire {
    let feature: SettingsAppFeature
    var losesAnswers = false
    private(set) var requests: [Data] = []
    private(set) lazy var remote = SettingsRemote { [weak self] in self?.carry($0) }

    init(_ feature: SettingsAppFeature) {
        self.feature = feature
    }

    private func carry(_ message: SettingsLinkMessage) {
        guard case let .request(id, name, payload) = message, let handler = feature.requests[name] else { return }
        requests.append(payload)
        Task {
            let answer = try? await handler(payload)
            if !losesAnswers {
                remote.answered(id: id, payload: answer, failure: answer == nil ? "failed" : nil)
            }
        }
    }
}

/// The bar on the page an edit is made on.
@MainActor
private final class PageBar: LayoutEditSurface {
    var isStabilizing = false
    var badgeNeighbors: LayoutEdit<MenuBarItem>.BadgeNeighbors?
    private(set) var isDimmed = false
    private(set) var finishes = 0

    func setDimmed(_ isDimmed: Bool) {
        self.isDimmed = isDimmed
    }

    func resetStabilizingStateIfNeeded() {
        isStabilizing = false
    }

    func finish() {
        finishes += 1
    }

    var isFree: Bool {
        !isStabilizing && !isDimmed && finishes == 1
    }
}

/// The menu bar in the app, which holds each move until it is let go.
@MainActor
private final class HeldBar {
    private(set) var moves = 0
    private(set) var refreshes = 0
    private var held = [CheckedContinuation<Void, Never>]()
    /// Whether the watchdog's wait is over at once.
    var watchdogBites = false

    /// Ends the move held longest.
    func letGo() {
        held.removeFirst().resume()
    }

    var engine: LayoutEditEngine {
        LayoutEditEngine(
            move: { _, _, _ in
                self.moves += 1
                await withCheckedContinuation { self.held.append($0) }
                return true
            },
            seat: { _, _, _, commit in commit() },
            scheduleOrderApply: { _ in },
            refresh: { self.refreshes += 1 },
            readLiveItems: { _ in nil },
            dropStalePictures: {},
            recapture: {},
            sleep: { duration in
                if duration > .seconds(5), !self.watchdogBites { try await Task.sleep(for: .seconds(60)) }
            }
        )
    }
}

@MainActor
@Suite("Settings process link, Layout edits", .serialized, .scratchDefaults)
struct SettingsLinkLayoutEditsTests {
    private typealias Link = LayoutSettingsLink

    private let world = LayoutEditorWorld()
    private let page = AppState()
    private let controller = RecordingSectionController()
    private let menuBar = HeldBar()
    private let bar = PageBar()
    private let items = ["A", "B", "C"].map { LayoutEditorWorld.item($0) }

    private var appState: AppState {
        world.appState
    }

    init() {
        world.seat(items)
        appState.menuBarManager.sectionController = controller
    }

    private func makeWire() -> Wire {
        let relay = LayoutStateRelay(app: .live(appState), pace: .milliseconds(1))
        relay.listen(true)
        return Wire(.layout(appState, relay: relay) { [appState, menuBar] in
            LayoutEditRunner(appState: appState, engine: menuBar.engine)
        })
    }

    /// The page's side, sending over the wire.
    private func connect(_ wire: Wire, patience: Duration = .seconds(30)) -> LayoutStateMirror {
        let mirror = LayoutStateMirror(appState: page, remote: LayoutRemote(patience: patience) { wire.remote }) { _ in }
        page.menuBarManager.sectionController = mirror.controller
        return mirror
    }

    /// Hands the page the app's word on its edits.
    private func sendProgress(_ wire: Wire, to mirror: LayoutStateMirror) {
        if let payload = wire.feature.statuses[Link.edits]?() {
            mirror.feature.statuses[Link.edits]?(payload)
        }
    }

    private func reorder(to order: [MenuBarItem]) -> LayoutEdit<MenuBarItem> {
        .reorder(.init(item: items[2], order: order, previousOrder: items, section: .visible))
    }

    private var drop: LayoutEdit<MenuBarItem> {
        .itemDrop(.init(
            item: items[2], order: [items[2], items[0], items[1]], place: 0, previousOrder: items, source: .visible, section: .visible
        ))
    }

    @Test("An edit made on the page runs in the app, once however often it arrives, and one whose item is gone is refused with a reason")
    func runsOnce() async throws {
        let wire = makeWire()
        let mirror = connect(wire)
        defer { withExtendedLifetime(mirror) {} }
        var accepted = 0
        let order = [items[2], items[0], items[1]]
        LayoutEditRunner(appState: page).run(reorder(to: order), accepted: { accepted += 1 })
        #expect(await settingsLinkWait { accepted == 1 })
        #expect(controller.sectionOrderCalls.last?.1 == order.map(\.uniqueIdentifier))
        let saves = controller.sectionOrderCalls.count

        let sent = try #require(wire.requests.first)
        let answer = try #require(await wire.feature.requests[Link.edit]?(sent))
        #expect(SettingsLinkPayload.decode(LayoutEditLink.Settled.self, from: answer)?.outcome == .accepted)
        #expect(controller.sectionOrderCalls.count == saves)

        world.seat([items[0], items[1]])
        LayoutEditRunner(appState: page).run(reorder(to: items), on: bar, finish: bar.finish)
        #expect(await settingsLinkWait { bar.isFree })
        #expect(accepted == 1 && controller.sectionOrderCalls.count == saves)
        #expect(appState.layoutFeedback.refusal != nil)
    }

    @Test("An edit the app never answers is neither undone nor sent again: its bar waits for the app's next word")
    func unanswered() async {
        let wire = makeWire()
        wire.losesAnswers = true
        let mirror = connect(wire, patience: .milliseconds(20))
        let runner = LayoutEditRunner(appState: page)
        #expect(runner.run(drop, on: bar, finish: bar.finish) == .moving)
        #expect(await settingsLinkWait { menuBar.moves == 1 })
        sendProgress(wire, to: mirror)
        #expect(bar.isDimmed)

        try? await Task.sleep(for: .milliseconds(100))
        #expect(bar.isStabilizing && bar.finishes == 0)
        #expect(runner.run(reorder(to: items)) == .refused, "the section takes nothing else until then")
        #expect(wire.requests.count == 1)

        menuBar.letGo()
        #expect(await settingsLinkWait {
            sendProgress(wire, to: mirror)
            return bar.isFree
        })
    }

    @Test("The settings process ending in the middle of a move leaves nothing held in the app, and the next one can move the same bar")
    func pageEnds() async {
        let first = makeWire()
        let mirror = connect(first)
        LayoutEditRunner(appState: page).run(drop, on: bar, finish: bar.finish)
        #expect(await settingsLinkWait { menuBar.moves == 1 })
        #expect(first.feature.statuses[Link.edits]?() != nil)

        first.feature.processEnded()
        menuBar.letGo()
        #expect(await settingsLinkWait { first.feature.statuses[Link.edits]?() == nil })

        withExtendedLifetime(mirror) {}
        let next = connect(first)
        let nextBar = PageBar()
        LayoutEditRunner(appState: page).run(drop, on: nextBar, finish: nextBar.finish)
        #expect(await settingsLinkWait { menuBar.moves == 2 })
        menuBar.letGo()
        #expect(await settingsLinkWait { nextBar.isFree })
        withExtendedLifetime(next) {}
    }

    @Test("The next settings process's edit is refused while a move from the last one runs")
    func nextPageWaits() async {
        let wire = makeWire()
        let mirror = connect(wire)
        LayoutEditRunner(appState: page).run(drop, on: bar, finish: bar.finish)
        #expect(await settingsLinkWait { menuBar.moves == 1 })
        wire.feature.processEnded()

        withExtendedLifetime(mirror) {}
        let next = connect(wire)
        let nextBar = PageBar()
        LayoutEditRunner(appState: page).run(drop, on: nextBar, finish: nextBar.finish)
        #expect(await settingsLinkWait { nextBar.isFree })
        #expect(menuBar.moves == 1)
        #expect(appState.layoutFeedback.refusal != nil)
        menuBar.letGo()
        withExtendedLifetime(next) {}
    }

    @Test("A move that never ends lets go of the bar in both processes")
    func watchdog() async {
        let wire = makeWire()
        let mirror = connect(wire)
        menuBar.watchdogBites = true
        LayoutEditRunner(appState: page).run(drop, on: bar, finish: bar.finish)
        #expect(await settingsLinkWait { bar.isFree })
        sendProgress(wire, to: mirror)
        #expect(!bar.isDimmed)
        menuBar.letGo()
    }

    @Test("The late end of a move the watchdog gave up leaves the next move of the bar held")
    func lateEnd() async throws {
        let wire = makeWire()
        let mirror = connect(wire)
        defer { withExtendedLifetime(mirror) {} }
        menuBar.watchdogBites = true
        LayoutEditRunner(appState: page).run(drop, on: bar, finish: bar.finish)
        #expect(await settingsLinkWait { bar.isFree && menuBar.moves == 1 })
        menuBar.watchdogBites = false

        let nextBar = PageBar()
        LayoutEditRunner(appState: page).run(drop, on: nextBar, finish: nextBar.finish)
        #expect(await settingsLinkWait { menuBar.moves == 2 })
        menuBar.letGo()
        // The watchdog reads the bar once and the late end twice, the last time after it lets go of its section.
        #expect(await settingsLinkWait { menuBar.refreshes == 3 })
        let payload = try #require(wire.feature.statuses[Link.edits]?())
        #expect(SettingsLinkPayload.decode(LayoutEditLink.Progress.self, from: payload)?.moving == [.visible])
        menuBar.letGo()
        #expect(await settingsLinkWait { nextBar.isFree })
    }

    @Test("Another section's edits don't push out an outcome the page may still wait for")
    func outcomesStay() async throws {
        let wire = makeWire()
        world.seat(items, in: .hidden)
        func edit(_ section: MenuBarSectionName) async throws -> UUID {
            let names = items.map(\.uniqueIdentifier)
            let request = LayoutEditLink.Request(edit: .reorder(.init(item: names[2], order: names, previousOrder: names, section: section)), badge: nil)
            _ = try await wire.feature.requests[Link.edit]?(#require(SettingsLinkPayload.encode(request)))
            return request.id
        }
        let waiting = try await edit(.visible)
        for _ in 0 ..< 40 { _ = try await edit(.hidden) }
        let payload = try #require(wire.feature.statuses[Link.edits]?())
        let ended = try #require(SettingsLinkPayload.decode(LayoutEditLink.Progress.self, from: payload)?.ended)
        #expect(ended.contains { $0.id == waiting })
        #expect(ended.count < 10)
    }

    @Test("The places of the folders a drop passed are sent once the app has taken the drop")
    func folderPlaces() async {
        let wire = makeWire()
        let mirror = connect(wire)
        defer { withExtendedLifetime(mirror) {} }
        world.seat([])
        world.seat(items, in: .hidden)
        let runner = LayoutEditRunner(appState: page)
        let places: LayoutEdit<MenuBarItem> = .folderPlaces(inHiddenOrder: items.map(\.uniqueIdentifier))
        runner.run(.itemDrop(.init(item: items[2], order: [items[2], items[0], items[1]], place: 0, source: .hidden, section: .hidden)), on: bar, finish: bar.finish)
        #expect(runner.run(places) == .moving)
        #expect(await settingsLinkWait { wire.requests.count == 2 })
        #expect(bar.isFree)
    }
}
