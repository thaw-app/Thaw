//
//  DiskCacheDigest.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// A save PNG-encodes the whole cache, so the question worth asking before
/// paying for one is whether the pixels differ from what is already on
/// disk. Image identity answers it: a pass that reads an unchanged glyph
/// does not republish it, so an entry whose
/// CGImage is still the same object is an entry the file already holds.
/// The dimensions ride along because an address freed by one image and
/// reused by the next would otherwise read as unchanged.
nonisolated struct DiskCacheDigest: Equatable {
    private nonisolated struct Entry: Equatable {
        let image: ObjectIdentifier
        let scale: CGFloat
        let width: Int
        let height: Int
        let isFromEarlierBuild: Bool
    }

    private let entries: [String: Entry]

    init(_ snapshot: [MenuBarItemTag: MenuBarItemGlyphCapture]) {
        entries = snapshot.reduce(into: [:]) { result, element in
            result[element.key.tagIdentifier] = Entry(
                image: ObjectIdentifier(element.value.cgImage),
                scale: element.value.scale,
                width: element.value.cgImage.width,
                height: element.value.cgImage.height,
                isFromEarlierBuild: element.value.isFromEarlierBuild
            )
        }
    }
}
