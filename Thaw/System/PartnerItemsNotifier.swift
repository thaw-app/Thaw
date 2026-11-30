//
//  PartnerItemsNotifier.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import AsyncAlgorithms
import Observation

/// Tells partner apps that the Thaw Bar's items or their pictures changed, so they fetch again with
/// thaw://get-items. The distributed notification carries no payload.
@MainActor
final class PartnerItemsNotifier {
    nonisolated static let didChangeNotification = Notification.Name("com.stonerl.Thaw.itemsDidChange")

    /// The app's one notifier, started once the item manager is set up.
    static let shared = PartnerItemsNotifier()

    /// What a partner can see: the ids the Thaw Bar lists and the capture each one shows, nil for an icon.
    nonisolated struct Snapshot: Equatable, Sendable {
        var ids: [String] = []
        var captures: [MenuBarItemGlyphCapture?] = []
    }

    private var task: Task<Void, Never>?

    /// Posts once a burst of changes has been quiet for interval. A snapshot equal to the last one,
    /// such as a cache walk that only moved bounds, posts nothing, and neither does the first.
    func start(
        interval: Duration = .milliseconds(500),
        snapshot: @escaping @MainActor @Sendable () -> some Equatable & Sendable,
        post: @escaping @MainActor @Sendable () -> Void = { PartnerItemsNotifier.postDistributed() }
    ) {
        task?.cancel()
        task = Task {
            let changes = Observations { snapshot() }
            for await _ in changes.removeDuplicates().dropFirst().debounce(for: interval) {
                post()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    /// Reads sources while Observations tracks it, so a change to their entries or pictures arms the next snapshot.
    static func snapshot(of sources: [any ThawBarSource], on display: CGDirectDisplayID) -> Snapshot {
        sources.reduce(into: Snapshot()) { snapshot, source in
            for entry in source.entries(on: display) {
                snapshot.ids.append(entry.id)
                if case let .capture(capture) = source.picture(for: entry) {
                    snapshot.captures.append(capture)
                } else {
                    snapshot.captures.append(nil)
                }
            }
        }
    }

    private nonisolated static func postDistributed() {
        DistributedNotificationCenter.default().postNotificationName(didChangeNotification, object: nil, userInfo: nil, deliverImmediately: true)
    }
}

extension PartnerItemsNotifier {
    /// Watches what get-items and get-item-image would answer on the display the Thaw Bar opens on.
    func start(watching appState: AppState) {
        start { [weak appState] in
            guard let appState else { return Snapshot() }
            let sources = PartnerItemsEnvironment.sections.map { ThawBarItemSource(appState: appState, section: $0) }
            return Self.snapshot(of: sources, on: NSScreen.activeMenuBarScreenOrMain?.displayID ?? CGMainDisplayID())
        }
    }
}
