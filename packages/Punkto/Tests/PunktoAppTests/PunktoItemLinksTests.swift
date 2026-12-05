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
        var isHiding = true
        var hasRead = true
        var opened: [String] = []
        var sent: [URL] = []
        var posts = 0

        func makeHandler() -> PunktoItemLinkHandler {
            PunktoItemLinkHandler(environment: .init(
                entries: { self.entries },
                isHiding: { self.isHiding },
                hasRead: { self.hasRead },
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

    /// The answer the fake sent, with the callback's own query items.
    private func answer(_ fake: Fake) throws -> (root: [String: Any], query: [URLQueryItem]) {
        let sent = try #require(fake.sent.last)
        let reply = try #require(URLComponents(url: sent, resolvingAgainstBaseURL: false))
        #expect(reply.scheme == "partner")
        let query = reply.queryItems ?? []
        let data = try #require(query.first { $0.name == "data" }?.value)
        return try (#require(JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any]), query)
    }

    @Test
    func `the list is answered on the callback in Thaw's shape, with a symbol for one of Apple's items`() throws {
        let fake = Fake()
        let asked = try #require(try request("punkto://get-items?callback=partner://reply/items&requestId=7"))
        fake.makeHandler().handle(asked)

        let root = try answer(fake).root
        #expect(root["requestId"] as? String == "7")
        #expect(root["status"] as? String == "success")
        let data = try #require(root["data"] as? [String: Any])
        #expect(data["hasFoundItems"] as? Bool == true)
        let items = try #require(data["items"] as? [[String: String]])
        #expect(items == [
            ["id": "a:Item", "name": "A", "section": "hidden", "bundleId": "com.example.a"],
            ["id": "wifi", "name": "Wi-Fi", "section": "hidden", "symbol": "wifi"],
        ])
    }

    @Test
    func `the answer replaces a data the callback carries, and says when the bar hasn't been read`() throws {
        let fake = Fake()
        fake.hasRead = false
        let callback = try #require(URL(string: "partner://reply?data=old&keep=1"))
        fake.makeHandler().handle(.list(callback: callback, requestID: nil))

        let (root, query) = try answer(fake)
        #expect(query.filter { $0.name == "data" }.count == 1)
        #expect(query.contains(URLQueryItem(name: "keep", value: "1")))
        #expect((root["data"] as? [String: Any])?["hasFoundItems"] as? Bool == false)
    }

    @Test
    func `while the apps are shown the list is empty, and an open still reaches its item`() async throws {
        let fake = Fake()
        fake.isHiding = false
        let handler = fake.makeHandler()
        let callback = try #require(URL(string: "partner://reply"))

        handler.handle(.list(callback: callback, requestID: nil))
        handler.handle(.open(id: "a:Item", secondary: false))
        await handler.finishOpening()

        let items = try #require((answer(fake).root["data"] as? [String: Any])?["items"] as? [Any])
        #expect(items.isEmpty)
        #expect(fake.opened == ["a:Item"])
    }

    @Test
    func `no list goes to a browser, whatever scheme it registered`() throws {
        let browser = URL(fileURLWithPath: "/Applications/Browser.app")
        let partner = URL(fileURLWithPath: "/Applications/Partner.app")
        let link = try #require(URL(string: "browsers://example.com/collect"))
        #expect(PunktoItemLinks.opensInBrowser(link, handler: browser, browsers: [browser]))
        #expect(!PunktoItemLinks.opensInBrowser(link, handler: partner, browsers: [browser]))
        #expect(!PunktoItemLinks.opensInBrowser(link, handler: nil, browsers: [browser]))
    }

    @Test(arguments: ["https://example.com/items", "ftp://example.com/items", "mailto:someone@example.com", "sms:123", "file:///tmp/items", "punkto://bar"])
    func `no list goes to a web address, a message, a file or Punkto itself`(callback: String) throws {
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
