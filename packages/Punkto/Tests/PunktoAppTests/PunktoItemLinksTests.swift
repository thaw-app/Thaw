//
//  PunktoItemLinksTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoApp
import Testing

@MainActor
struct PunktoItemLinksTests {
    @MainActor
    private final class Fake {
        var entries = [
            PunktoHiddenItem(id: "a:Item", bundleID: "com.example.a", name: "A", method: .native, item: nil),
            PunktoHiddenItem(id: "wifi", bundleID: PunktoInventory.systemPrefix + "wifi", name: "Wi-Fi", method: .native, item: nil),
        ]
        var opened: [String] = []
        var sent: [URL] = []
        var posts = 0

        func makeHandler() -> PunktoItemLinkHandler {
            PunktoItemLinkHandler(environment: .init(
                entries: { self.entries },
                open: { entry, secondary in
                    self.opened.append(entry.id + (secondary ? " right" : ""))
                    return true
                },
                symbol: { _ in "wifi" },
                send: { self.sent.append($0) },
                post: { self.posts += 1 }
            ))
        }
    }

    private func request(_ link: String) throws -> PunktoItemRequest? {
        try PunktoItemRequest(url: #require(URL(string: link)))
    }

    @Test
    func `the item links name a list request with its callback, and an open with its item and button`() throws {
        let callback = try #require(URL(string: "partner://reply/items"))
        #expect(try request("punkto://get-items?callback=partner://reply/items&requestId=7") == .list(callback: callback, requestID: "7"))
        #expect(try request("punkto://get-items") == nil)
        #expect(try request("punkto://open-item?id=a%3AItem") == .open(id: "a:Item", secondary: false))
        #expect(try request("PUNKTO://Open-Item?id=a%3AItem&button=RIGHT") == .open(id: "a:Item", secondary: true))
        #expect(try request("punkto://open-item") == nil)
        #expect(try request("punkto://bar") == nil)
    }

    @Test
    func `the list is answered on the callback in Thaw's shape, with a symbol for one of Apple's items`() throws {
        let fake = Fake()
        let asked = try #require(try request("punkto://get-items?callback=partner://reply/items&requestId=7"))
        fake.makeHandler().handle(asked)

        let sent = try #require(fake.sent.first)
        let reply = try #require(URLComponents(url: sent, resolvingAgainstBaseURL: false))
        #expect(reply.scheme == "partner")
        let data = try #require(reply.queryItems?.first { $0.name == "data" }?.value)
        let root = try #require(JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any])
        #expect(root["requestId"] as? String == "7")
        #expect(root["status"] as? String == "success")
        let items = try #require((root["data"] as? [String: Any])?["items"] as? [[String: String]])
        #expect(items == [
            ["id": "a:Item", "name": "A", "section": "hidden", "bundleId": "com.example.a"],
            ["id": "wifi", "name": "Wi-Fi", "section": "hidden", "symbol": "wifi"],
        ])
    }

    @Test(arguments: ["https://example.com/items", "file:///tmp/items", "punkto://bar"])
    func `no list goes to a web address, a file or Punkto itself`(callback: String) throws {
        let fake = Fake()
        let callback = try #require(URL(string: callback))
        fake.makeHandler().handle(.list(callback: callback, requestID: nil))
        #expect(fake.sent.isEmpty)
    }

    @Test
    func `an open reaches the listed item with that id, one after the other, and nothing else`() async {
        let fake = Fake()
        let handler = fake.makeHandler()

        handler.handle(.open(id: "a:Item", secondary: false))
        handler.handle(.open(id: "wifi", secondary: true))
        handler.handle(.open(id: "com.example.unlisted", secondary: false))
        await handler.finishOpening()
        #expect(fake.opened == ["a:Item", "wifi right"])
    }

    @Test
    func `the change notice is posted when the list changes, and not for the first look or the same list`() throws {
        let fake = Fake()
        let handler = fake.makeHandler()

        handler.noteChange()
        handler.noteChange()
        #expect(fake.posts == 0)

        fake.entries.removeLast()
        handler.noteChange()
        handler.noteChange()
        #expect(fake.posts == 1)

        // A list that was answered is the one the next look is held against.
        let callback = try #require(URL(string: "partner://reply/items"))
        let asked = fake.makeHandler()
        asked.handle(.list(callback: callback, requestID: nil))
        fake.entries.removeLast()
        asked.noteChange()
        #expect(fake.posts == 2)
    }
}
