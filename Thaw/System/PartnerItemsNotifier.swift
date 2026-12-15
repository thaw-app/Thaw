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

    /// What a partner can see, one entry per section so an item moving between sections changes it.
    /// Stand-in icons are made again on each read, so only whether an item has a picture and its
    /// capture are compared, along with the names get-items sends and which icons people picked.
    nonisolated struct Snapshot: Equatable, Sendable {
        var hasFoundItems: [Bool] = []
        var ids: [[String]] = []
        var names: [[String]] = []
        var hasPicture: [[Bool]] = []
        var captures: [[MenuBarItemGlyphCapture?]] = []
        var iconChoices = 0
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

    /// Reads sources while Observations tracks it, so a change to their entries, pictures or names arms the next snapshot.
    static func snapshot(of sources: [any ThawBarSource], on display: CGDirectDisplayID, iconChoices: Int = 0) -> Snapshot {
        // Custom names live in user defaults, which Observations can't see; the revision counts their changes.
        _ = MenuBarItemCustomNamesRevision.shared.value
        let customNames = MenuBarItemDisplayName.customNames()
        return sources.reduce(into: Snapshot(iconChoices: iconChoices)) { snapshot, source in
            let entries = source.entries(on: display)
            let pictures = entries.map { source.picture(for: $0) }
            snapshot.hasFoundItems.append(source.hasFoundItems)
            snapshot.ids.append(entries.map(\.id))
            snapshot.names.append(entries.map { MenuBarItemDisplayName.displayName(for: $0.item, customNames: customNames) })
            snapshot.hasPicture.append(pictures.map { $0 != nil })
            snapshot.captures.append(pictures.map { picture in
                if case let .capture(capture) = picture { capture as? MenuBarItemGlyphCapture } else { nil }
            })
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
            return Self.snapshot(
                of: sources,
                on: NSScreen.activeMenuBarScreenOrMain?.displayID ?? CGMainDisplayID(),
                iconChoices: MenuBarItemIconChoices.shared.revision
            )
        }
    }
}
