//
//  PunktoBarSource.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawBar

/// The Punkto Bar's items: the hidden apps' items as the bar was last read, each shown with its app's icon.
/// Read once per open, since the bar asks on every draw.
final class PunktoBarSource: ThawBarSource {
    private let listed: [ThawBarEntry]
    private let hiddenItems: [String: PunktoHiddenItem]
    private let icons: [String: NSImage]
    private let opener: PunktoItemOpener
    /// The Dock badge of the app with a bundle identifier.
    private let badge: (String) -> String?

    init(
        entries: [PunktoHiddenItem],
        opener: PunktoItemOpener,
        icon: (PunktoHiddenItem) -> NSImage?,
        badge: @escaping (String) -> String? = { _ in nil }
    ) {
        var listed: [ThawBarEntry] = []
        var hiddenItems: [String: PunktoHiddenItem] = [:]
        var icons: [String: NSImage] = [:]
        for entry in entries {
            let barEntry = ThawBarEntry(item: entry.item ?? Self.placeholder(for: entry))
            listed.append(barEntry)
            hiddenItems[barEntry.id] = entry
            if icons[entry.bundleID] == nil {
                icons[entry.bundleID] = icon(entry)
            }
        }
        self.listed = listed
        self.hiddenItems = hiddenItems
        self.icons = icons
        self.opener = opener
        self.badge = badge
    }

    /// Native entries and Full's stand-ins have no item on the bar, but a bar entry needs one.
    private static func placeholder(for entry: PunktoHiddenItem) -> MenuBarItem {
        MenuBarItem(
            tag: MenuBarItemTag(namespace: .string(entry.id), title: entry.bundleID),
            windowID: 0,
            ownerPID: 0,
            sourcePID: nil,
            bounds: .zero,
            title: entry.name,
            isOnScreen: false
        )
    }

    func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
        listed
    }

    /// Only an empty bar reads this, and it shows emptyState instead.
    var hasFoundItems: Bool {
        true
    }

    func picture(for entry: ThawBarEntry) -> MenuBarItemDisplayImage? {
        hiddenItems[entry.id].flatMap { icons[$0.bundleID] }.map { .icon($0) }
    }

    /// App icons need no Screen Recording, so pictures never wait on a capture.
    var canShowPictures: Bool {
        true
    }

    func open(_ entry: ThawBarEntry, with button: CGMouseButton, on _: CGDirectDisplayID) async -> Bool {
        guard let hiddenItem = hiddenItems[entry.id] else { return false }
        let opened = await opener.open(hiddenItem, secondary: button == .right)
        if !opened {
            PunktoModel.log.error("bar couldn't open \(hiddenItem.id, privacy: .public)")
        }
        return opened
    }

    func badge(for entry: ThawBarEntry) -> String? {
        hiddenItems[entry.id].flatMap { badge($0.bundleID) }
    }

    func menu(for _: ThawBarEntry) -> NSMenu? {
        nil
    }

    func name(for entry: ThawBarEntry) -> String {
        hiddenItems[entry.id]?.name ?? ""
    }

    var emptyState: ThawBarEmptyState? {
        ThawBarEmptyState(message: LocalizedStringResource("No hidden apps to show. Right-click Punkto's icon to choose apps to hide.", bundle: .module), action: nil)
    }

    /// Loading never fails: the entries are read before the bar opens.
    var failureAction: ThawBarAction? {
        nil
    }
}
