//
//  CustomItemChannelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import ThawExtraHelper

@Suite("Custom item channel")
struct CustomItemChannelTests {
    private let parent = "com.example.thaw"

    @Test("Each custom role has its own number and a permanent autosave name")
    func roles() {
        let custom = ExtraRole.allCases.filter { $0.customItem != nil }
        #expect(custom.compactMap(\.customItem) == [1, 2, 3, 4])
        #expect(custom.map(\.autosaveName) == (1 ... 4).map { "Thaw.Extra.Custom\($0)" })
        #expect(custom.allSatisfy { $0.slot == nil })
        #expect(ExtraRole(bundleIdentifier: "\(parent).extra.custom3") == .custom3)
    }

    @Test("Names match the ones Thaw listens on and writes")
    func names() {
        let folder = URL(filePath: "/tmp/StandIns")
        #expect(CustomItemChannel.descriptionFile(in: folder, item: 2).lastPathComponent == "custom2.json")
        #expect(CustomItemChannel.imageFile(in: folder, item: 2).lastPathComponent == "custom2.png")
        #expect(CustomItemChannel.updateName(parent: parent, item: 2).rawValue == "com.example.thaw.extra.custom2.update")
        #expect(CustomItemChannel.chosenName(parent: parent).rawValue == "com.example.thaw.extra.custom.chosen")
    }

    @Test("A click carries only the item; a menu choice adds the entry's index")
    func chosenInfo() {
        #expect(CustomItemChannel.chosenInfo(item: 4, entry: nil) == ["item": 4])
        #expect(CustomItemChannel.chosenInfo(item: 1, entry: 2) == ["item": 1, "entry": 2])
    }

    @Test("Reads what Thaw wrote, and nothing from a missing or damaged file")
    func read() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = CustomItemChannel.descriptionFile(in: folder, item: 1)

        #expect(CustomItemChannel.read(from: file) == nil)

        try Data(#"{"name":"Work","isTemplate":false,"menu":["Mail","Notes"]}"#.utf8).write(to: file)
        #expect(CustomItemChannel.read(from: file) == CustomItemDescription(
            name: "Work",
            isTemplate: false,
            menu: ["Mail", "Notes"]
        ))

        try Data(#"{"name":"Work","isTemplate":true}"#.utf8).write(to: file)
        #expect(CustomItemChannel.read(from: file)?.menu == nil)
        #expect(CustomItemChannel.read(from: file)?.badge == nil)

        try Data(#"{"name":"Mail","isTemplate":true,"badge":"3"}"#.utf8).write(to: file)
        #expect(CustomItemChannel.read(from: file)?.badge == "3")

        try Data("not json".utf8).write(to: file)
        #expect(CustomItemChannel.read(from: file) == nil)
    }

    @Test("A badge sits in the icon's corner and keeps how the menu bar inks the icon", arguments: [true, false])
    func badge(isTemplate: Bool) {
        let icon = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in true }
        icon.isTemplate = isTemplate

        #expect(CustomItemBadge.badged(icon, label: nil) === icon)
        #expect(CustomItemBadge.badged(icon, label: "  ") === icon)

        let count = CustomItemBadge.badged(icon, label: "3")
        #expect(count !== icon && count.size == icon.size && count.isTemplate == isTemplate)
        #expect(CustomItemBadge.badged(icon, label: "999").size.width > icon.size.width, "a wide count widens the item")
        #expect(CustomItemBadge.badged(icon, label: "Updates").size == icon.size, "a word draws as a dot")
    }
}
