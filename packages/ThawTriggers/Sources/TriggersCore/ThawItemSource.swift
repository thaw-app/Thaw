//
//  ThawItemSource.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation

/// The menu bar items Thaw last reported, asked for with thaw://list-items.
@MainActor
@Observable
public final class ThawItemSource {
    public private(set) var items: [ThawItem] = []
    public private(set) var problem: String?
    @ObservationIgnored public var request: ((String) -> Void)?
    private var pendingRequestID: String?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    private let replyTimeout: Duration

    /// Whether the current request is still waiting for Thaw.
    public var isRefreshing: Bool {
        pendingRequestID != nil
    }

    public convenience init() {
        self.init(replyTimeout: .seconds(10))
    }

    init(replyTimeout: Duration) {
        self.replyTimeout = replyTimeout
    }

    deinit {
        deadline?.cancel()
    }

    public func refresh() {
        let requestID = UUID().uuidString
        pendingRequestID = requestID
        problem = nil
        deadline?.cancel()
        deadline = Task { [weak self, replyTimeout] in
            do {
                try await Task.sleep(for: replyTimeout)
            } catch {
                return
            }
            guard let self, pendingRequestID == requestID else { return }
            pendingRequestID = nil
            deadline = nil
            problem = String(localized: "Thaw did not send the menu bar item list. Try Refresh again.")
        }
        request?(requestID)
    }

    /// Only a reply to the request in flight counts. Any app can open the module's URL
    /// scheme, so a reply with no request ID never matches, even before the first request.
    public func receive(_ reply: ThawItemList.Reply) {
        guard let pendingRequestID, reply.requestID == pendingRequestID else { return }
        self.pendingRequestID = nil
        deadline?.cancel()
        deadline = nil
        switch reply.items {
        case let .success(items):
            self.items = items
            problem = nil
        case let .failure(.thaw(_, details)):
            problem = details
        }
    }
}
