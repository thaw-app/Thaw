//
//  ThawBarSource.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

public nonisolated struct ThawBarEntry: Identifiable, Equatable, Sendable {
    public let item: MenuBarItem

    public var id: String {
        item.uniqueIdentifier
    }

    public init(item: MenuBarItem) {
        self.item = item
    }
}

/// A link under one of the bar's messages. The bar closes the section first, then performs it.
public struct ThawBarAction {
    public let title: LocalizedStringResource
    public let perform: @MainActor () -> Void

    public init(title: LocalizedStringResource, perform: @escaping @MainActor () -> Void) {
        self.title = title
        self.perform = perform
    }
}

/// What a bar with no entries says instead of waiting for items.
public struct ThawBarEmptyState {
    public let message: LocalizedStringResource
    public let action: ThawBarAction?

    public init(message: LocalizedStringResource, action: ThawBarAction?) {
        self.message = message
        self.action = action
    }
}

/// What the Thaw Bar shows and what its items do, supplied by the app that hosts the bar.
@MainActor
public protocol ThawBarSource: AnyObject {
    /// Read while the bar draws, so observable state read here redraws the bar when it changes.
    func entries(on display: CGDirectDisplayID) -> [ThawBarEntry]

    /// A bar with no entries and an emptyState shows that instead, so only another empty bar reads this:
    /// until true, it shows a loading row, then a failure row once loading times out.
    var hasFoundItems: Bool { get }

    /// Read while the bar draws, like entries(on:). Nil draws an empty tile.
    func picture(for entry: ThawBarEntry) -> MenuBarItemDisplayImage?

    /// While false, a bar with entries shows a loading row, then a failure row once loading times out.
    var canShowPictures: Bool { get }

    /// Whether the bar stays open when the entry is clicked, as for a folder that opens under it. Defaults to false.
    func keepsBarOpen(for entry: ThawBarEntry) -> Bool

    /// Whether what the entry opens under the bar is showing, so the bar marks it. Read while the bar draws.
    /// Defaults to false.
    func isOpen(_ entry: ThawBarEntry) -> Bool

    /// Called once the bar has closed, unless the entry keeps it open; returns whether the entry opened.
    func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool

    /// Nil leaves Option-right-click to the item's app. An entry that keeps the bar open has no app, so a plain
    /// right-click shows its menu too.
    func menu(for entry: ThawBarEntry) -> NSMenu?

    /// Read while the bar draws, so keep it cheap.
    func name(for entry: ThawBarEntry) -> String

    /// Read while the bar draws, so keep it cheap. Defaults to the name.
    func tooltip(for entry: ThawBarEntry) -> String

    /// The places of each group's entries, for the split arrangement. Read while the bar draws.
    /// Defaults to the apps with more than one item.
    func groups(in entries: [ThawBarEntry]) -> [[Int]]

    /// The entry's app's own icon, for a list row whose picture is a reading. Read while the bar draws, so
    /// keep it cheap. Defaults to nil, which leaves its place empty.
    func appIcon(for entry: ThawBarEntry) -> NSImage?

    /// Read while the bar draws. When there are no entries and this is non-nil, the bar shows a loading row
    /// for its grace period, then this message. Nil keeps the loading row, then the failure row.
    var emptyState: ThawBarEmptyState? { get }

    /// The link on the failure row, for what most often makes loading fail. Nil shows the message alone.
    var failureAction: ThawBarAction? { get }

    /// The badge on the item's app, such as an unread count. Read while the bar draws, like entries(on:).
    func badge(for entry: ThawBarEntry) -> String?

    /// Defaults to false.
    var canReorder: Bool { get }

    /// Returns whether the move was taken.
    func reorder(_ entry: ThawBarEntry, nextTo target: ThawBarEntry, after: Bool) -> Bool
}

public extension ThawBarSource {
    func badge(for _: ThawBarEntry) -> String? {
        nil
    }

    func groups(in entries: [ThawBarEntry]) -> [[Int]] {
        MenuBarItemGrouping.groups(in: entries.map(\.item.tag)).map(\.memberIndices)
    }

    func appIcon(for _: ThawBarEntry) -> NSImage? {
        nil
    }

    func tooltip(for entry: ThawBarEntry) -> String {
        name(for: entry)
    }

    var canReorder: Bool {
        false
    }

    func reorder(_: ThawBarEntry, nextTo _: ThawBarEntry, after _: Bool) -> Bool {
        false
    }

    func keepsBarOpen(for _: ThawBarEntry) -> Bool {
        false
    }

    func isOpen(_: ThawBarEntry) -> Bool {
        false
    }
}
