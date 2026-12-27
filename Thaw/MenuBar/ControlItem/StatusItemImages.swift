//
//  StatusItemImages.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The images one status item shows, each made once, so a redraw assigns the object the button already has.
/// AppKit keeps rendered copies with every image it draws, so making a new one per redraw adds up.
@MainActor
struct StatusItemImages {
    /// Everything that decides how an image looks.
    nonisolated struct Look: Hashable {
        var source: ControlItemImage
        /// Whether image data is drawn as a template.
        var dataIsTemplate = false
        /// Whether the image is brought down to the menu bar's size, as a picked file has to be.
        var isFitted = false
        var isBadged = false
        var padding: CGFloat = 0
    }

    /// An icon has two images, each with and without the badge dot. The rest is room for a change of icon.
    static let limit = 8

    private var made: [Look: NSImage] = [:]

    var count: Int {
        made.count
    }

    mutating func image(for look: Look) -> NSImage? {
        if let image = made[look] {
            return image
        }
        guard let image = Self.make(look) else { return nil }
        if made.count >= Self.limit {
            made.removeAll()
        }
        made[look] = image
        return image
    }

    private static func make(_ look: Look) -> NSImage? {
        guard var image = look.source.nsImage(dataIsTemplate: look.dataIsTemplate) else { return nil }
        if look.isFitted {
            guard let fitted = ControlItemImage.scaledToFitMenuBar(image) else { return nil }
            image = fitted
        }
        return OwnStatusItemSpacing.padded(BadgeDot.badged(image, showsDot: look.isBadged), by: look.padding)
    }
}
