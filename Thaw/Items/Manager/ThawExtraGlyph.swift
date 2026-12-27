//
//  ThawExtraGlyph.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// The picture of one of Thaw's own stand-in items, for surfaces that fall
/// back to an app icon: the stand-in bundles have none.
///
/// A slot shows the icon Thaw handed it; an Apple extra's stand-in shows the
/// symbol its helper draws, read from the helper's own bundle.
@MainActor
enum ThawExtraGlyph {
    /// slotFolder is where Thaw writes the icons it hands its slots.
    static func image(for item: MenuBarItem, slotFolder: URL = ItemStandInSlot.folder) -> NSImage? {
        guard let bundleID = item.tag.namespace.bundleIdentifier else { return nil }
        if let slot = ItemStandInSlot(bundleIdentifier: bundleID) {
            return slotImage(slot, in: slotFolder)
        }
        if let custom = CustomItemSlot(bundleIdentifier: bundleID) {
            return customItemImage(custom, in: slotFolder)
        }
        if bundleID == ModuleItemHiding.bundleIdentifier {
            return cardImage(itemTitle: item.tag.title)
        }
        let prefix = "\(ThawMenuBarIdentity.bundleIdentifier).extra."
        guard bundleID.hasPrefix(prefix),
              let standIn = SystemExtraStandIn(rawValue: String(bundleID.dropFirst(prefix.count)))
        else { return nil }
        let image = privateSymbolName(for: standIn).flatMap(SystemModuleGlyph.privateSymbol)
            ?? NSImage(systemSymbolName: symbolName(for: standIn), accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }

    /// The symbol of a Widgets card that has no picture yet, or nil for a card this version doesn't know. The names
    /// match Card.symbol in the cards' package, which Thaw doesn't link.
    private static func cardImage(itemTitle: String) -> NSImage? {
        let name: String? = switch itemTitle {
        case "Thaw.Card.cpu": "cpu"
        case "Thaw.Card.memory": "memorychip"
        case "Thaw.Card.network": "network"
        case "Thaw.Card.battery": "battery.75percent"
        case "Thaw.Card.storage": "internaldrive"
        case "Thaw.Card.dock": "cable.connector"
        case "Thaw.Card.audio": "speaker.wave.2.fill"
        case "Thaw.Card.devices": "battery.100percent.circle"
        case "Thaw.Card.ports": "server.rack"
        default: nil
        }
        let image = name.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        image?.isTemplate = true
        return image
    }

    /// Whether an item is one of Thaw's stand-ins or the user's own items. Their images are bare
    /// symbols with no margin of their own, so previews draw them at their own size, not tile-filling.
    nonisolated static func drawsBareGlyph(_ tag: MenuBarItemTag) -> Bool {
        guard let bundleID = tag.namespace.bundleIdentifier else { return false }
        return SystemExtraStandIn.owns(bundleIdentifier: bundleID) || ItemStandInSlot(bundleIdentifier: bundleID) != nil
            || CustomItemSlot.owns(bundleIdentifier: bundleID)
    }

    /// Slot images are capped at the height the menu bar draws them.
    private static let slotImageMaxHeight: CGFloat = 18

    private static func slotImage(_ slot: ItemStandInSlot, in folder: URL) -> NSImage? {
        guard let image = cappedImage(at: folder.appending(path: "slot\(slot.number).png")) else { return nil }
        image.isTemplate = FileManager.default.fileExists(atPath: folder.appending(path: "slot\(slot.number).template").path)
        return image
    }

    private static func customItemImage(_ slot: CustomItemSlot, in folder: URL) -> NSImage? {
        guard let image = cappedImage(at: slot.imageFile(in: folder)) else { return nil }
        let description = (try? Data(contentsOf: slot.descriptionFile(in: folder)))
            .flatMap { try? JSONDecoder().decode(CustomItemDescription.self, from: $0) }
        image.isTemplate = description?.isTemplate ?? true
        return image
    }

    private static func cappedImage(at url: URL) -> NSImage? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        if image.size.height > slotImageMaxHeight {
            image.size = NSSize(width: image.size.width * slotImageMaxHeight / image.size.height, height: slotImageMaxHeight)
        }
        return image
    }

    /// The symbol the helper's own bundle names; see
    /// scripts/assemble-extra-helper.sh.
    private static func symbolName(for standIn: SystemExtraStandIn) -> String {
        Bundle(url: standIn.bundleURL)?.object(forInfoDictionaryKey: "ThawExtraSymbol") as? String
            ?? "questionmark.circle"
    }

    /// AirDrop's and Bluetooth's own glyphs are private system symbols; see
    /// PrivateSymbolGlyph in ThawExtraHelper.
    private static func privateSymbolName(for standIn: SystemExtraStandIn) -> String? {
        switch standIn {
        case .airDrop: "airdrop"
        case .bluetooth: "bluetooth"
        default: nil
        }
    }
}
