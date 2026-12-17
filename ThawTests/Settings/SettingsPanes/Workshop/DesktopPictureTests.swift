//
//  DesktopPictureTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// Which desktop pictures the drawing of the desktop reads, and which it leaves alone.
@Suite("Desktop picture")
struct DesktopPictureTests {
    private static let home = URL(filePath: "/Users/someone")

    @Test(
        "Desktop pictures macOS ships or keeps itself are read",
        arguments: [
            "/System/Library/Desktop Pictures/Sky.heic",
            "/Library/Desktop Pictures/Lake.jpg",
            "/System/Library/CoreServices/DefaultDesktop.heic",
            "/System/Library/Wallpapers/.default/DefaultAerial.heic",
            "/Users/someone/Library/Application Support/com.apple.wallpaper/Store/Sky.heic",
        ]
    )
    func readablePicture(_ path: String) {
        #expect(DesktopPicture.readableFile(URL(filePath: path), home: Self.home) != nil)
    }

    @Test(
        "A picture anywhere macOS might ask about first is left unread",
        arguments: [
            "/Users/someone/Desktop/Beach.jpg",
            "/Users/someone/Documents/Beach.jpg",
            "/Users/someone/Downloads/Beach.jpg",
            "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/Beach.jpg",
            "/Volumes/Card/Beach.jpg",
            "/System/Volumes/Data/Users/someone/Desktop/Beach.jpg",
            "/System/Library/Desktop Pictures/../../../Users/someone/Desktop/Beach.jpg",
            "/Users/someone/Library/Application Support/com.apple.wallpaper.other/Beach.jpg",
        ]
    )
    func unreadablePicture(_ path: String) {
        #expect(DesktopPicture.readableFile(URL(filePath: path), home: Self.home) == nil)
    }

    @Test("A link in a readable folder is not followed out of it")
    func linkOut() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = home.appending(path: "Library/Application Support/com.apple.wallpaper")
        let desktop = home.appending(path: "Desktop")
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        try Data().write(to: desktop.appending(path: "Beach.jpg"))
        try FileManager.default.createSymbolicLink(at: store.appending(path: "Beach.jpg"), withDestinationURL: desktop.appending(path: "Beach.jpg"))
        try Data().write(to: store.appending(path: "Sky.heic"))

        #expect(DesktopPicture.readableFile(store.appending(path: "Beach.jpg"), home: home) == nil)
        #expect(DesktopPicture.readableFile(store.appending(path: "Sky.heic"), home: home) != nil)
    }
}
