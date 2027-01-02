//
//  CustomItemExtra.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// What Thaw sends one of the user's own items. Must match CustomItemDescription in Thaw.
struct CustomItemDescription: Codable, Equatable {
    var name: String
    /// Whether the icon is drawn in the menu bar's own color.
    var isTemplate: Bool
    /// The menu's entries, in order; nil when a click runs the item's one action.
    var menu: [String]?
    /// The Dock badge of the app the item opens, drawn in the icon's corner.
    var badge: String?
}

/// Must match Thaw's copy in CustomItemSlot.
enum CustomItemChannel {
    static func descriptionFile(in folder: URL, item: Int) -> URL {
        folder.appending(path: "custom\(item).json")
    }

    static func imageFile(in folder: URL, item: Int) -> URL {
        folder.appending(path: "custom\(item).png")
    }

    static func updateName(parent: String, item: Int) -> Notification.Name {
        Notification.Name("\(parent).extra.custom\(item).update")
    }

    static func chosenName(parent: String) -> Notification.Name {
        Notification.Name("\(parent).extra.custom.chosen")
    }

    /// What a click or a menu choice tells Thaw: which item, and for a menu, the entry's index.
    static func chosenInfo(item: Int, entry: Int?) -> [String: Int] {
        var info = ["item": item]
        info["entry"] = entry
        return info
    }

    /// Nil when Thaw hasn't written the file yet or it can't be read.
    static func read(from file: URL) -> CustomItemDescription? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(CustomItemDescription.self, from: data)
    }
}

/// Reports only which item and entry was picked. Thaw runs the action, so the helper never learns what it is.
@MainActor
final class CustomItemExtra: NSObject, NSMenuDelegate {
    private let item: Int
    private let parentBundleIdentifier: String
    private let statusItem: NSStatusItem
    private var shown: CustomItemDescription?

    init(item: Int, parentBundleIdentifier: String, statusItem: NSStatusItem) {
        self.item = item
        self.parentBundleIdentifier = parentBundleIdentifier
        self.statusItem = statusItem
        super.init()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(clicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(reload),
            name: CustomItemChannel.updateName(parent: parentBundleIdentifier, item: item),
            object: nil
        )
        reload()
    }

    @objc private func reload() {
        let folder = ExtraVisibilityChannel.folder(parent: parentBundleIdentifier)
        shown = CustomItemChannel.read(from: CustomItemChannel.descriptionFile(in: folder, item: item))
        let label = shown?.name ?? ""
        let image = NSImage(contentsOf: CustomItemChannel.imageFile(in: folder, item: item))
            ?? NSImage(systemSymbolName: "star", accessibilityDescription: label)
        image?.isTemplate = shown?.isTemplate ?? true
        if let image, image.size.height > 18 {
            image.size = NSSize(width: image.size.width * 18 / image.size.height, height: 18)
        }
        statusItem.button?.image = image.map { CustomItemBadge.badged($0, label: shown?.badge) }
        statusItem.button?.toolTip = label
        statusItem.button?.setAccessibilityLabel(label)
        statusItem.button?.setAccessibilityValue(shown?.badge)
        // With a menu, the status item opens it and highlights the way any item's menu does.
        if shown?.menu == nil {
            statusItem.menu = nil
        } else if statusItem.menu == nil {
            let menu = NSMenu()
            menu.delegate = self
            statusItem.menu = menu
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for (index, title) in (shown?.menu ?? []).enumerated() {
            let entry = NSMenuItem(title: title, action: #selector(chosen(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = index
            menu.addItem(entry)
        }
    }

    @objc private func clicked() {
        post(entry: nil)
    }

    @objc private func chosen(_ sender: NSMenuItem) {
        post(entry: sender.tag)
    }

    private func post(entry: Int?) {
        DistributedNotificationCenter.default().postNotificationName(
            CustomItemChannel.chosenName(parent: parentBundleIdentifier),
            object: nil,
            userInfo: CustomItemChannel.chosenInfo(item: item, entry: entry),
            deliverImmediately: true
        )
    }
}
