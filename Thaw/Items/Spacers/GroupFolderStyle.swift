//
//  GroupFolderStyle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension GroupFolders {
    /// How a folder icon looks: an SF Symbol, one of Thaw's own icons or a picked image, and its color.
    struct Style: Equatable {
        static let defaultSymbol = "folder"

        /// Public SF Symbols legible at menu bar size, with folder-like shapes first.
        static let symbols = [
            "folder", "folder.fill", "tray.full", "archivebox", "shippingbox",
            "briefcase", "bag", "star", "heart", "bolt", "flag", "tag",
            "bookmark", "bell", "gearshape", "hammer", "paintbrush", "music.note",
            "gamecontroller", "cloud", "leaf", "circle.grid.2x2", "square.stack",
        ]

        /// Thaw's own icons, drawn with their hidden image. The arrows and chevrons are left out:
        /// on a folder they would read as Thaw's show and hide control.
        static let thawIcons = ControlItemImageSet.userSelectableThawIcons.filter {
            ![.arrow, .chevron, .chevronDown].contains($0.name)
        }

        /// A symbol, one of Thaw's icons, or picked image data.
        var image = ControlItemImage.symbol(defaultSymbol)
        /// nil draws a one-color icon as a template, in the menu bar's own color.
        var color: NSColor?
        /// Draws a picked image in one color, like a symbol, instead of in its own colors.
        var customIsTemplate = false
        /// The last picked image, still offered after another icon is chosen.
        var lastCustomImage: Data?
        /// Lists the folder in Hidden instead of putting its icon in the menu bar.
        var keepsInHidden = false
        /// The items before the folder in Hidden, which has no saved place for it: Thaw's icons have none there.
        /// Nil until it is first dropped there; empty when it is first.
        var hiddenPlace: [String]?

        mutating func choose(_ newImage: ControlItemImage) {
            if case let .data(data) = newImage {
                lastCustomImage = data
            }
            image = newImage
        }

        /// Picked image data as the icon, kept small enough for preferences. A library icon also
        /// sets whether it draws in one color; a picked file leaves that as it is.
        mutating func choosePicked(_ data: Data, isTemplate: Bool? = nil) throws {
            try choose(.data(StoredImageData.prepared(data)))
            if let isTemplate {
                customIsTemplate = isTemplate
            }
        }

        var showsPickedImage: Bool {
            if case .data = image { true } else { false }
        }

        /// A picked image in its own colors keeps them; everything drawn in one color takes the color.
        var takesColor: Bool {
            !showsPickedImage || customIsTemplate
        }

        /// The icon as the menu bar draws it, before the item spacing is added. A symbol or image
        /// that no longer resolves draws the fallback symbol, so the item stays findable.
        func menuBarImage(fallbackSymbol: String = defaultSymbol) -> NSImage? {
            let color = takesColor ? self.color : nil
            let drawn: NSImage? = switch image {
            case let .symbol(name): Self.symbolImage(name, color: color)
            case let .data(data): ControlItemImage.menuBarImage(data: data, isTemplate: customIsTemplate)
            case .catalog, .builtin: image.nsImage(dataIsTemplate: customIsTemplate)
            }
            guard let drawn else {
                return Self.symbolImage(fallbackSymbol, color: color)
            }
            guard let color, drawn.isTemplate else {
                return drawn
            }
            return drawn.tinted(with: color)
        }

        private static func symbolImage(_ name: String, color: NSColor?) -> NSImage? {
            var image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            if let color {
                image = image?.withSymbolConfiguration(.init(paletteColors: [color]))
                image?.isTemplate = false
            } else {
                image?.isTemplate = true
            }
            return image
        }
    }
}

// MARK: - Stored form

extension GroupFolders.Style {
    /// Reads an entry as persist() writes it. Entries from before folders took Thaw's icons and
    /// picked images hold only a symbol and a color, which keep their keys and meaning.
    init(storedEntry entry: [String: String]) {
        if let picked = entry["image"].flatMap({ Data(base64Encoded: $0) }) {
            choose(.data(picked))
        } else if let catalog = entry["catalog"] {
            image = .catalog(catalog)
        } else if let symbol = entry["symbol"] {
            image = .symbol(symbol)
        }
        color = entry["color"].flatMap(NSColor.init(hexString:))
        customIsTemplate = entry["template"] == "true"
        keepsInHidden = entry["keepsInHidden"] == "true"
        hiddenPlace = entry["hiddenAfter"].map { $0.split(separator: "\n").map(String.init) }
    }

    /// Strings only, so a build that knows just symbol and color still reads the entry and draws a folder.
    /// The last picked image is not kept once another icon shows, the way the Thaw icon forgets it.
    var storedEntry: [String: String] {
        var entry: [String: String] = [:]
        switch image {
        case let .symbol(name): entry["symbol"] = name
        case let .catalog(name): entry["catalog"] = name
        case let .data(data): entry["image"] = data.base64EncodedString()
        case .builtin: break
        }
        entry["color"] = color?.hexString
        if customIsTemplate {
            entry["template"] = "true"
        }
        if keepsInHidden {
            entry["keepsInHidden"] = "true"
        }
        entry["hiddenAfter"] = hiddenPlace?.joined(separator: "\n")
        return entry
    }
}

private extension NSColor {
    /// #RRGGBB in sRGB, for storing a color in defaults.
    var hexString: String? {
        guard let rgb = usingColorSpace(.sRGB) else { return nil }
        let components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
            .map { Int(($0 * 255).rounded()).clamped(to: 0 ... 255) }
        return String(format: "#%02X%02X%02X", components[0], components[1], components[2])
    }

    convenience init?(hexString: String) {
        let hex = hexString.hasPrefix("#") ? String(hexString.dropFirst()) : hexString
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}
