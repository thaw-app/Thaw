//
//  PunktoRequest.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What other apps can ask of Punkto, by a punkto:// link or a Shortcuts action. None changes
/// anything saved, so any app may ask.
public nonisolated enum PunktoRequest: String, CaseIterable, Equatable {
    /// Shows the hidden apps, or hides them again.
    case toggle
    case show
    case hide
    /// Opens the Punkto Bar, or closes it. With the bar off in settings, or while the hidden apps are
    /// shown, this shows or hides them instead, as `toggle` does.
    case bar
    /// Opens the panel, the way back without a menu bar icon.
    case panel

    init?(url: URL) {
        guard url.scheme?.lowercased() == "punkto", let host = url.host?.lowercased() else { return nil }
        self.init(rawValue: host)
    }
}

/// Where requests go. The app delegate sets the handler at launch; a Shortcuts action can arrive
/// before that, so requests wait until it does.
@MainActor
public enum PunktoRequests {
    private static var handler: ((PunktoRequest) -> Void)?
    private static var waiting: [PunktoRequest] = []

    public static func send(_ request: PunktoRequest) {
        guard let handler else {
            waiting.append(request)
            return
        }
        handler(request)
    }

    static func handle(with handler: @escaping (PunktoRequest) -> Void) {
        self.handler = handler
        let early = waiting
        waiting = []
        early.forEach(handler)
    }

    /// For tests: back to no handler and nothing waiting.
    static func reset() {
        handler = nil
        waiting = []
    }
}

extension PunktoModel {
    /// Runs a punkto:// link that the model answers. The bar and the panel belong to the menu bar item.
    @discardableResult
    func handle(_ url: URL) -> Bool {
        guard let request = PunktoRequest(url: url) else {
            Self.log.warning("no such request: \(url.absoluteString, privacy: .public)")
            return false
        }
        return handle(request)
    }

    /// Show and hide leave the apps in that state, however they were.
    @discardableResult
    func handle(_ request: PunktoRequest) -> Bool {
        switch request {
        case .toggle: toggleIfPossible()
        case .show where canToggle && !isShowingHidden: toggleHiding()
        case .hide where canToggle && isShowingHidden: toggleHiding()
        case .show, .hide: break
        case .bar, .panel: return false
        }
        return true
    }
}
