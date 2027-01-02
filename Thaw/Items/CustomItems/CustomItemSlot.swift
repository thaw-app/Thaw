//
//  CustomItemSlot.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// One of the fixed helper bundles that draw the user's own items: macOS 27 hides and orders items per bundle.
/// Must match ExtraRole and CustomItemChannel in ThawExtraHelper.
nonisolated struct CustomItemSlot: Hashable, Comparable {
    static let numbers = 1 ... 4
    static let all = numbers.map(CustomItemSlot.init(checked:))

    let number: Int

    init?(number: Int) {
        guard Self.numbers.contains(number) else { return nil }
        self.number = number
    }

    init?(bundleIdentifier: String?, parent: String = ThawMenuBarIdentity.bundleIdentifier) {
        let prefix = "\(parent).extra.custom"
        guard let bundleIdentifier, bundleIdentifier.hasPrefix(prefix),
              let number = Int(bundleIdentifier.dropFirst(prefix.count))
        else { return nil }
        self.init(number: number)
    }

    init?(tag: MenuBarItemTag) {
        self.init(bundleIdentifier: tag.namespace.bundleIdentifier)
    }

    private init(checked number: Int) {
        self.number = number
    }

    var bundleIdentifier: String {
        "\(ThawMenuBarIdentity.bundleIdentifier).extra.custom\(number)"
    }

    var autosaveName: String {
        "Thaw.Extra.Custom\(number)"
    }

    var itemIdentifier: String {
        "\(bundleIdentifier):\(autosaveName)"
    }

    var bundleURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Library/Extras/Thaw Item \(number).app")
    }

    static var folder: URL {
        ExtraVisibilityChannel.folder
    }

    func descriptionFile(in folder: URL = Self.folder) -> URL {
        folder.appending(path: "custom\(number).json")
    }

    func imageFile(in folder: URL = Self.folder) -> URL {
        folder.appending(path: "custom\(number).png")
    }

    var updateNotification: Notification.Name {
        Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.custom\(number).update")
    }

    static var chosenNotification: Notification.Name {
        Notification.Name("\(ThawMenuBarIdentity.bundleIdentifier).extra.custom.chosen")
    }

    /// Where the item names live for MenuBarItem.displayName, by bundle identifier.
    static let labelsKey = "CustomMenuBarItems.labels"

    static func label(for tag: MenuBarItemTag) -> String? {
        guard let slot = CustomItemSlot(tag: tag),
              let labels = Defaults.store.dictionary(forKey: labelsKey) as? [String: String],
              let label = labels[slot.bundleIdentifier], !label.isEmpty
        else { return nil }
        return label
    }

    static func owns(bundleIdentifier: String?) -> Bool {
        CustomItemSlot(bundleIdentifier: bundleIdentifier) != nil
    }

    static func < (lhs: CustomItemSlot, rhs: CustomItemSlot) -> Bool {
        lhs.number < rhs.number
    }
}

extension CustomItemSlot: ExtraHelperBundle {
    var logName: String {
        "custom item \(number)"
    }
}

/// What Thaw writes for one of the user's own items. Must match CustomItemDescription in ThawExtraHelper.
nonisolated struct CustomItemDescription: Codable, Equatable {
    var name: String
    var isTemplate: Bool
    /// The menu's entries, in order; nil when a click runs the item's one action.
    var menu: [String]?
    /// The Dock badge of the app the item opens, drawn in the icon's corner.
    var badge: String?
}
