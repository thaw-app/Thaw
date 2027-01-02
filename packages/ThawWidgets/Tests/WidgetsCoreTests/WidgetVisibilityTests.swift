//
//  WidgetVisibilityTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
import Thwidgets
@testable import WidgetsCore

@Suite("Hiding the module's items for Thaw")
struct WidgetVisibilityTests {
    private let own = "com.example.thaw.module.widgets"

    private func withFile(_ data: Data?, _ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "WidgetVisibilityTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        if let data {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appending(path: "hidden-extras.txt"))
        }
        try body(folder)
    }

    @Test("The bundle's own line hides everything")
    func wholeBundle() throws {
        try withFile(Data("com.example.thaw.extra.space\n\(own)".utf8)) { folder in
            let visibility = WidgetVisibility(of: own, in: folder)
            #expect(visibility.hidesIcon && visibility.hiddenCards == Set(Card.allCases))
            #expect(WidgetVisibility(of: "com.example.thaw.module.widget", in: folder) == WidgetVisibility(of: own, listed: []))
        }
    }

    @Test("A line for one item hides that item alone")
    func singleItems() {
        let cards = WidgetVisibility(of: own, listed: ["\(own):Thaw.Card.cpu", "\(own):Thaw.Card.ports"])
        #expect(cards.hiddenCards == [.cpu, .ports] && !cards.hidesIcon)
        let icon = WidgetVisibility(of: own, listed: ["\(own):Thaw.Widget.Preview"])
        #expect(icon.hidesIcon && icon.hiddenCards.isEmpty)
    }

    @Test("Lines that name no item of this module change nothing", arguments: [
        "com.example.other:Thaw.Card.cpu", "com.example.thaw.module.widgets:", "com.example.thaw.module.widgets:Thaw.Card.future",
        "com.example.thaw.module.widgets:Thaw.Card.cpu; quit", "Thaw.Card.cpu", " com.example.thaw.module.widgets",
    ])
    func foreignLines(line: String) {
        #expect(WidgetVisibility(of: own, listed: [line]) == WidgetVisibility(of: own, listed: []))
    }

    @Test("A file that is missing, too large, not text or not a file hides nothing")
    func unusableFiles() throws {
        let nothing = WidgetVisibility(of: own, listed: [])
        try withFile(nil) { #expect(WidgetVisibility(of: own, in: $0) == nothing) }
        try withFile(Data([0xFF, 0xFE, 0x00])) { #expect(WidgetVisibility(of: own, in: $0) == nothing) }
        let padding = String(repeating: "x\n", count: WidgetVisibility.maximumFileSize)
        try withFile(Data((padding + own).utf8)) { #expect(WidgetVisibility(of: own, in: $0) == nothing) }
        try withFile(Data(own.utf8)) { folder in
            let file = folder.appending(path: "hidden-extras.txt")
            try FileManager.default.removeItem(at: file)
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
            #expect(WidgetVisibility(of: own, in: folder) == nothing)
        }
    }

    @Test("The file and the signal have the names Thaw uses")
    func names() {
        #expect(WidgetVisibility.notification(host: "com.example.thaw").rawValue == "com.example.thaw.extra.visibility")
        #expect(WidgetVisibility.folder(host: "com.example.thaw").path.hasSuffix("com.example.thaw/StandIns"))
    }

    @Test("A card is held shown and let go with the links Thaw documents")
    func attentionLinks() {
        let item = WidgetVisibility.itemID(of: .battery, bundleID: own)
        #expect(AttentionRequest.url(itemID: item, isNeeded: true)?.absoluteString == "thaw://reveal-item?item-id=\(own):Thaw.Card.battery&hold=true")
        #expect(AttentionRequest.url(itemID: item, isNeeded: false)?.absoluteString == "thaw://release-item?item-id=\(own):Thaw.Card.battery")
    }

    @Test("Only a module signed like Thaw asks, as Thaw would question the user about another")
    func attentionTrust() {
        #expect(AttentionRequest.isTrusted(ownTeam: "TEAM", hostTeam: "TEAM"))
        #expect(!AttentionRequest.isTrusted(ownTeam: nil, hostTeam: nil))
        #expect(!AttentionRequest.isTrusted(ownTeam: "TEAM", hostTeam: "OTHER"))
    }
}
