//
//  ExtraVisibilityChannelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw

/// The file and signal that tell Thaw's extra helpers which of them to hide.
/// Every write here goes to a scratch folder and nothing is posted.
@MainActor
@Suite("Extra visibility channel", .serialized)
struct ExtraVisibilityChannelTests {
    @Test("Only changes in backup watch demand notify the helper")
    func backupWatch() throws {
        try withScratchFolder { folder in
            var changes = 0
            let flag = folder.appending(path: "watch-backup-starts")
            for enabled in [false, true, true, false] {
                ExtraVisibilityChannel.watchBackupStarts(enabled, folder: folder) { changes += 1 }
                #expect(FileManager.default.fileExists(atPath: flag.path) == enabled)
            }
            #expect(changes == 2)
        }
    }

    private func withScratchFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(ScratchDefaults.name("ExtraVisibilityChannelTests"), isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    /// Bundle identifiers no earlier test hid, so the unchanged-set check starts clean.
    private func freshBundles(_ names: String...) -> Set<String> {
        let run = UUID().uuidString
        return Set(names.map { "\(ThawMenuBarIdentity.bundleIdentifier).extra.\($0).\(run)" })
    }

    private func hiddenExtras(in folder: URL) throws -> String {
        try String(contentsOf: ExtraVisibilityChannel.file(in: folder), encoding: .utf8)
    }

    @Test("Only Thaw's own extra and module bundles belong to the channel")
    func ownsOnlyExtraBundles() {
        let own = ThawMenuBarIdentity.bundleIdentifier
        #expect(ExtraVisibilityChannel.ownsBundle("\(own).extra.wifi"))
        #expect(ExtraVisibilityChannel.ownsBundle("\(own).module.widgets"), "the widget icon is hidden here too")
        #expect(!ExtraVisibilityChannel.ownsBundle("\(own).modules"))
        #expect(!ExtraVisibilityChannel.ownsBundle(own))
        #expect(!ExtraVisibilityChannel.ownsBundle("\(own).extras"))
        #expect(!ExtraVisibilityChannel.ownsBundle("com.example.app.extra.wifi"))
    }

    @Test("Thaw and its extras are never handed to the system's Menu Bar list")
    func thawIsKeptOffTheSystemList() {
        let own = ThawMenuBarIdentity.bundleIdentifier
        #expect(ExtraVisibilityChannel.keepsOffSystemList(own))
        #expect(ExtraVisibilityChannel.keepsOffSystemList("\(own).extra.timer"))
        #expect(!ExtraVisibilityChannel.keepsOffSystemList("\(own)Helper"))
        #expect(!ExtraVisibilityChannel.keepsOffSystemList("com.example.app"))
    }

    @Test("Thaw's own bundle, kept off the system list, is not written to the extras list either")
    func ownBundleIsNotWrittenAsAnExtra() throws {
        try withScratchFolder { folder in
            let extras = freshBundles("timer")
            let own = ThawMenuBarIdentity.bundleIdentifier

            ExtraVisibilityChannel.hide(extras.union([own]), folder: folder) {}

            let written = try hiddenExtras(in: folder)
            #expect(written == extras.sorted().joined(separator: "\n"))
        }
    }

    @Test("The helper finds the list and the signal under the names it derives from its parent")
    func fileAndSignalNamesMatchTheHelper() {
        let own = ThawMenuBarIdentity.bundleIdentifier
        #expect(ExtraVisibilityChannel.file == ExtraVisibilityChannel.folder.appending(path: "hidden-extras.txt"))
        #expect(ExtraVisibilityChannel.notification.rawValue == "\(own).extra.visibility")
    }

    @Test("Hiding writes the bundles one per line, sorted, then announces once")
    func hideWritesSortedListAndAnnounces() throws {
        try withScratchFolder { folder in
            let bundles = freshBundles("wifi", "battery", "clock")
            var announcements = 0

            ExtraVisibilityChannel.hide(bundles, folder: folder) { announcements += 1 }

            let written = try hiddenExtras(in: folder)
            #expect(written == bundles.sorted().joined(separator: "\n"))
            #expect(announcements == 1)
        }
    }

    @Test("Hiding the same set again neither rewrites the list nor announces")
    func unchangedSetIsNotRepublished() throws {
        try withScratchFolder { folder in
            let bundles = freshBundles("wifi")
            var announcements = 0
            ExtraVisibilityChannel.hide(bundles, folder: folder) { announcements += 1 }
            try FileManager.default.removeItem(at: ExtraVisibilityChannel.file(in: folder))

            ExtraVisibilityChannel.hide(bundles, folder: folder) { announcements += 1 }

            #expect(announcements == 1)
            #expect(!FileManager.default.fileExists(atPath: ExtraVisibilityChannel.file(in: folder).path))
        }
    }

    @Test("Single items are listed beside the bundles, and not for a bundle that hides whole")
    func singleItemsAreListed() {
        let module = ModuleItemHiding.bundleIdentifier
        let cards: Set = ["\(module):Thaw.Card.cpu", "\(module):Thaw.Card.memory"]
        func entries(_ bundles: Set<String>, _ hidden: Set<String>, revealed: Set<String> = []) -> Set<String> {
            ExtraVisibilityChannel.entries(bundles: bundles, hiddenItems: hidden, revealedItems: revealed)
        }
        #expect(entries(["extra"], cards) == cards.union(["extra"]))
        #expect(entries([module], cards) == [module])
        #expect(entries([module, "extra"], ["\(module):Thaw.Card.cpu"], revealed: ["\(module):Thaw.Card.memory"]) == ["extra", "\(module):Thaw.Card.cpu"])
        #expect(entries([], ["\(module):x\ncom.example.extra"]).isEmpty)
    }

    @Test("Single items reach the file as lines of their own")
    func singleItemsAreWritten() throws {
        try withScratchFolder { folder in
            let items: Set = ["\(ModuleItemHiding.bundleIdentifier):Thaw.Card.\(UUID().uuidString)", "com.example.app:Item"]
            ExtraVisibilityChannel.hide(items, folder: folder) {}
            let written = try hiddenExtras(in: folder)
            #expect(written == items.first { $0.hasPrefix(ModuleItemHiding.bundleIdentifier) })
        }
    }

    @Test("Showing everything again replaces the list with an empty one")
    func emptySetClearsTheList() throws {
        try withScratchFolder { folder in
            var announcements = 0
            ExtraVisibilityChannel.hide(freshBundles("wifi"), folder: folder) { announcements += 1 }

            ExtraVisibilityChannel.hide([], folder: folder) { announcements += 1 }

            let written = try hiddenExtras(in: folder)
            #expect(written.isEmpty)
            #expect(announcements == 2)
        }
    }

    @Test("A list that could not be written is not announced, and is retried next time")
    func failedWriteIsRetried() throws {
        try withScratchFolder { folder in
            let blocked = folder.appendingPathComponent("not-a-folder")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data().write(to: blocked)
            let bundles = freshBundles("wifi")
            var announcements = 0

            ExtraVisibilityChannel.hide(bundles, folder: blocked) { announcements += 1 }
            #expect(announcements == 0)

            ExtraVisibilityChannel.hide(bundles, folder: folder) { announcements += 1 }
            #expect(announcements == 1, "A failed write must not be remembered as published")
            let written = try hiddenExtras(in: folder)
            #expect(written == bundles.sorted().joined(separator: "\n"))
        }
    }
}

/// The message the Text Input stand-in sends for "Show Emoji & Symbols", and the shortcut Thaw presses for it.
/// Nothing here is posted.
@MainActor
@Suite("Character Viewer relay")
struct CharacterViewerRelayTests {
    @Test("The message is named after the Thaw that started the stand-in, as the helper names it")
    func messageName() {
        #expect(CharacterViewerRelay.notification(parent: "com.example.thaw").rawValue == "com.example.thaw.extra.characterViewer")
        // It never reaches the visibility listeners.
        #expect(CharacterViewerRelay.notification(parent: ThawMenuBarIdentity.bundleIdentifier) != ExtraVisibilityChannel.notification)
    }

    @Test("Thaw presses and releases ⌃⌘Space")
    func pressesTheShortcut() throws {
        let events = CharacterViewerRelay.shortcutEvents()
        try #require(events.count == 2)
        #expect(events.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [49, 49])
        #expect(events.map(\.type) == [.keyDown, .keyUp])
        for event in events {
            #expect(event.flags.contains(.maskControl) && event.flags.contains(.maskCommand))
            #expect(!event.flags.contains(.maskShift) && !event.flags.contains(.maskAlternate))
        }
    }

    @Test("A request is answered only while the stand-in runs, right after real input, and once a second")
    func answersOnlyRealRequests() {
        #expect(CharacterViewerRelay.answers(standInIsRunning: true, secondsSinceInput: 0.1, sinceLastOpen: nil))
        #expect(CharacterViewerRelay.answers(standInIsRunning: true, secondsSinceInput: 0.1, sinceLastOpen: .seconds(2)))
        #expect(!CharacterViewerRelay.answers(standInIsRunning: false, secondsSinceInput: 0.1, sinceLastOpen: nil))
        #expect(!CharacterViewerRelay.answers(standInIsRunning: true, secondsSinceInput: 5, sinceLastOpen: nil))
        #expect(!CharacterViewerRelay.answers(standInIsRunning: true, secondsSinceInput: 0.1, sinceLastOpen: .milliseconds(200)))
    }
}
