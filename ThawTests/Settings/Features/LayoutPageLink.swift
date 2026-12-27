//
//  LayoutPageLink.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import Thaw

/// An app and a Layout page of its settings process, joined by the link without its pipes.
@MainActor
final class LayoutPageLink {
    let world = LayoutEditorWorld()
    let page = AppState()
    let relay: LayoutStateRelay
    let feature: SettingsAppFeature
    /// Whether what the page sends is lost.
    var isCut = false
    private(set) var commands = [Data]()
    private lazy var remote = SettingsRemote { [weak self] in self?.carry($0) }
    private(set) lazy var mirror = LayoutStateMirror(
        appState: page,
        remote: LayoutRemote { [weak self] in self?.remote }
    ) { _ in }

    var app: AppState {
        world.appState
    }

    var toApp: LayoutRemote {
        mirror.controller.remote
    }

    init() {
        relay = LayoutStateRelay(app: .live(world.appState), pace: .milliseconds(1))
        feature = .layout(world.appState, relay: relay)
        relay.listen(true)
        page.menuBarManager.sectionController = mirror.controller
    }

    private func carry(_ message: SettingsLinkMessage) {
        guard !isCut else { return }
        switch message {
        case let .command(name, payload):
            commands.append(payload)
            feature.commands[name]?(payload)
        case let .request(id, name, payload):
            guard let handler = feature.requests[name] else { return }
            Task {
                do {
                    try await remote.answered(id: id, payload: handler(payload), failure: nil)
                } catch {
                    remote.answered(id: id, payload: nil, failure: error.localizedDescription)
                }
            }
        default:
            break
        }
    }

    /// Closes the undo step the app has open, as the end of an event does.
    func endStep() {
        while app.layoutUndo.groupingLevel > 0 {
            app.layoutUndo.endUndoGrouping()
        }
        app.layoutHistory.refresh()
    }

    /// Everything the app would send now.
    func statuses() -> [String: Data] {
        feature.statuses.compactMapValues { $0() }
    }

    /// Hands the page what the app sends, or sent earlier.
    func deliver(_ payloads: [String: Data]? = nil) {
        for (topic, payload) in payloads ?? statuses() {
            mirror.feature.statuses[topic]?(payload)
        }
    }
}
