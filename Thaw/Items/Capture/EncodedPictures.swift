//
//  EncodedPictures.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation

/// The PNG data of the pictures last saved, so a save after one icon changed encodes that icon only.
nonisolated struct EncodedPictures: @unchecked Sendable {
    private struct Entry {
        /// Weak, so a picture the cache let go of is not kept in memory for its next save.
        weak var image: CGImage?
        let png: Data
    }

    private var entries = [String: Entry]()

    /// The picture's PNG data, encoded only when it is not the one saved under this identifier before.
    mutating func png(of image: CGImage, for identifier: String, encode: (CGImage) -> Data? = { $0.pngData() }) -> Data? {
        if let entry = entries[identifier], entry.image === image {
            return entry.png
        }
        guard let png = encode(image) else { return nil }
        entries[identifier] = Entry(image: image, png: png)
        return png
    }

    /// Drops the data of every picture that is not in the file any more.
    mutating func keepOnly(_ identifiers: Set<String>) {
        entries = entries.filter { identifiers.contains($0.key) }
    }
}
