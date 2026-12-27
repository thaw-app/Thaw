//
//  StatusItemImagesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

@Suite("Images of Thaw's own status items")
@MainActor
struct StatusItemImagesTests {
    private let icon = ControlItemImageSet.defaultThawIcon

    @Test("Showing and hiding again and again makes each image once")
    func redrawsReuseTheImages() {
        var images = StatusItemImages()
        let shown = StatusItemImages.Look(source: icon.visible, isBadged: true, padding: 16)
        let hidden = StatusItemImages.Look(source: icon.hidden, isBadged: true, padding: 16)
        let first = images.image(for: shown)
        for _ in 0 ..< 50 {
            _ = images.image(for: hidden)
            let again = images.image(for: shown)
            #expect(again === first)
        }
        #expect(first != nil)
        #expect(images.count == 2)
    }

    @Test("The badge dot and another spacing each give a new image")
    func changedLooksAreDrawnAgain() throws {
        var images = StatusItemImages()
        let look = StatusItemImages.Look(source: icon.visible, padding: 16)
        let drawn = images.image(for: look)
        let plain = try #require(drawn)
        var badged = look
        badged.isBadged = true
        let withDot = images.image(for: badged)
        #expect(withDot != nil && withDot !== plain)
        var narrow = look
        narrow.padding = 12
        let narrower = images.image(for: narrow)
        #expect(narrower?.size.width == plain.size.width - 4)
    }

    @Test("A picked file is fitted to the menu bar and follows its template setting")
    func pickedFileIsFitted() throws {
        let bitmap = try #require(NSBitmapImageRep.rgba(width: 100, height: 100))
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        var images = StatusItemImages()
        let template = images.image(for: StatusItemImages.Look(source: .data(data), dataIsTemplate: true, isFitted: true))
        #expect(template?.size == CGSize(width: 17, height: 17))
        #expect(template?.isTemplate == true)
        let colored = images.image(for: StatusItemImages.Look(source: .data(data), isFitted: true))
        #expect(colored?.isTemplate == false)
    }

    @Test("Data that is not an image gives none, and old looks are dropped at the limit")
    func staysSmall() {
        var images = StatusItemImages()
        let broken = images.image(for: StatusItemImages.Look(source: .data(Data([1, 2, 3])), isFitted: true))
        #expect(broken == nil)
        for padding in 1 ... 30 {
            _ = images.image(for: StatusItemImages.Look(source: icon.visible, padding: CGFloat(padding)))
        }
        #expect(images.count <= StatusItemImages.limit)
    }
}
