//
//  PartnerItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Observation
import os
import Testing
@testable import Thaw

extension SettingsURIResponseSuites {
    /// get-items, get-item-image and open-item, answered from stand-in Thaw Bar sources.
    @MainActor
    @Suite("Partner items")
    struct PartnerItemsTests {
        private typealias World = LayoutEditorWorld

        private let fake = FakeLauncherEnvironment()
        private let hidden: FakeThawBarSource
        private let alwaysHidden: FakeThawBarSource
        private let alpha = World.item("Alpha")
        private let beta = World.item("Beta")
        private let callback = "callback=myapp://thaw-response"
        /// The requester's own app, which here also handles web addresses, as a browser would.
        private let senderApp = URL(fileURLWithPath: "/Applications/Example.app")

        init() {
            hidden = FakeThawBarSource([alpha])
            alwaysHidden = FakeThawBarSource([beta])
            fake.thawBar = PartnerItemsEnvironment(
                source: { [hidden, alwaysHidden] in $0 == .alwaysHidden ? alwaysHidden : hidden },
                display: { $0 == nil ? 7 : ($0 == "B1B1B1B1-0000-0000-0000-000000000000" ? 9 : nil) },
                callbackApp: { [senderApp] url, _ in ["myapp", "https"].contains(url.scheme) ? senderApp : nil }
            )
        }

        private func payload(of capture: URIDeliveryCapture) throws -> [String: Any] {
            try #require(capture.callbackResponse()["data"] as? [String: Any])
        }

        @Test("get-items lists the Thaw Bar's hidden items, or another section's when asked")
        func getItemsListsTheBar() async throws {
            hidden.hasFoundItems = false
            let response = try await fake.send("thaw://get-items?\(callback)&requestId=r1").callbackResponse()
            #expect(response["operation"] as? String == "get-items")
            #expect(response["requestId"] as? String == "r1")
            let data = try #require(response["data"] as? [String: Any])
            #expect(data["version"] as? Int == 1)
            #expect(data["hasFoundItems"] as? Bool == false)
            let items = try #require(data["items"] as? [[String: Any]])
            #expect(items.count == 1)
            #expect(items[0]["id"] as? String == alpha.uniqueIdentifier)
            #expect(items[0]["name"] as? String == MenuBarItemDisplayName.displayName(for: alpha))
            #expect(items[0]["bundleId"] as? String == Bundle.main.bundleIdentifier)
            #expect(items[0]["section"] as? String == "hidden")

            let always = try await payload(of: fake.send("thaw://get-items?\(callback)&section=AlwaysHidden"))
            #expect((always["items"] as? [[String: Any]])?.map { $0["id"] as? String } == [beta.uniqueIdentifier])
        }

        @Test("get-items reports who asked and whether they present the items")
        func getItemsNotesTheRequester() async throws {
            let requests = OSAllocatedUnfairLock(initialState: [String]())
            fake.thawBar.noteItemsRequest = { app, section, presents in requests.withLock { $0.append("\(app) \(section.rawValue) \(presents)") } }
            _ = try await fake.send("thaw://get-items?\(callback)&presents=true")
            _ = try await fake.send("thaw://get-items?\(callback)&section=AlwaysHidden")
            _ = try await fake.send("thaw://get-items?\(callback)&section=visible&presents=true")
            _ = try await fake.send("thaw://open-item?id=\(alpha.uniqueIdentifier)&presents=true")
            #expect(requests.withLock { $0 } == ["com.example.launcher hidden true", "com.example.launcher alwaysHidden false"])
        }

        @Test("get-items refuses a section the Thaw Bar doesn't show and a display that isn't connected", arguments: [
            ("section=visible", "invalidRequest"), ("display=0F0F0F0F-0000-0000-0000-000000000000", "displayUnavailable"),
        ])
        func getItemsRefuses(parameter: String, error: String) async throws {
            let response = try await fake.send("thaw://get-items?\(callback)&\(parameter)").callbackResponse()
            #expect(response["status"] as? String == "error")
            #expect(response["error"] as? String == error)
        }

        @Test("get-item-image sends the picture the Thaw Bar draws as PNG with its size in points")
        func getItemImageSendsThePicture() async throws {
            hidden.pictures[alpha.uniqueIdentifier] = try .capture(ItemsFixture.glyph(width: 32, height: 44, scale: 2))
            let id = try #require(alpha.uniqueIdentifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
            let capture = try await fake.send("thaw://get-item-image?id=\(id)&\(callback)")

            #expect(capture.openedRecipients.first??.bundleIdentifier == "com.example.launcher")
            let data = try payload(of: capture)
            #expect(data["id"] as? String == alpha.uniqueIdentifier)
            #expect(data["width"] as? Double == 16)
            #expect(data["height"] as? Double == 22)
            #expect(data["scale"] as? Double == 2)
            #expect(data["isTemplate"] as? Bool == false)
            let base64 = try #require(data["png"] as? String)
            let png = try #require(Data(base64Encoded: base64))
            let image = try #require(NSBitmapImageRep(data: png))
            #expect(image.pixelsWide == 32 && image.pixelsHigh == 44)
        }

        @Test("An item's pictureId stays while its picture looks the same, changes with it, and matches the picture sent")
        func pictureIDFollowsThePicture() async throws {
            func listed() async throws -> String? {
                let data = try await payload(of: fake.send("thaw://get-items?\(callback)"))
                return try #require(data["items"] as? [[String: Any]]).first?["pictureId"] as? String
            }
            #expect(try await listed() == nil, "no picture yet")

            hidden.pictures[alpha.uniqueIdentifier] = try .capture(ItemsFixture.glyph(width: 32, height: 44, scale: 2))
            let first = try #require(await listed())
            let sent = try await payload(of: fake.send("thaw://get-item-image?id=\(alpha.uniqueIdentifier)&\(callback)"))
            #expect(sent["pictureId"] as? String == first)

            hidden.pictures[alpha.uniqueIdentifier] = try .capture(ItemsFixture.glyph(width: 32, height: 44, scale: 2))
            #expect(try await listed() == first)

            hidden.pictures[alpha.uniqueIdentifier] = try .capture(ItemsFixture.glyph(width: 30, height: 44, scale: 2))
            #expect(try await listed() != first)
        }

        @Test("A symbol standing in for a picture is sent as a template at its own size")
        func getItemImageSendsATemplateIcon() async throws {
            let symbol = try #require(NSImage(systemSymbolName: "star", accessibilityDescription: nil))
            hidden.pictures[alpha.uniqueIdentifier] = .icon(symbol)
            let data = try await payload(of: fake.send("thaw://get-item-image?id=\(alpha.uniqueIdentifier)&\(callback)"))
            #expect(data["isTemplate"] as? Bool == true)
            #expect(data["width"] as? Double == Double(symbol.size.width))
        }

        @Test("An icon of one ink is sent as a template, whichever ink the bar gave it, and a color icon isn't", arguments: [
            (CGColor(gray: 0, alpha: 1), true), (CGColor(gray: 1, alpha: 1), true), (CGColor(red: 1, green: 0, blue: 0, alpha: 1), false),
        ])
        func singleInkIsATemplate(color: CGColor, isTemplate: Bool) async throws {
            let glyph = try ItemsFixture.glyph(width: 32, height: 44, scale: 2, ink: CGRect(x: 8, y: 8, width: 16, height: 28), color: color)
            hidden.pictures[alpha.uniqueIdentifier] = .capture(glyph)
            let data = try await payload(of: fake.send("thaw://get-item-image?id=\(alpha.uniqueIdentifier)&\(callback)"))
            #expect(data["isTemplate"] as? Bool == isTemplate)
        }

        @Test("A picture goes only to a callback the requesting app handles itself, never the web or a broadcast", arguments: [
            "callback=https://example.com/collect", "callback=otherapp://thaw-response", "broadcast=true", "",
        ])
        func getItemImageRefusesOtherRecipients(parameter: String) async throws {
            hidden.pictures[alpha.uniqueIdentifier] = try .capture(ItemsFixture.glyph(width: 16, height: 16))
            let capture = try await fake.send("thaw://get-item-image?id=\(alpha.uniqueIdentifier)&\(parameter)")
            #expect(capture.openedURLs.isEmpty)
            #expect(capture.broadcasts.isEmpty)
        }

        /// Arguments name the fixture's item as ALPHA.
        private func query(_ parameter: String) -> String {
            parameter.replacingOccurrences(of: "ALPHA", with: alpha.uniqueIdentifier)
        }

        @Test("get-item-image says why there is no picture", arguments: [
            ("id=com.example.Missing", "itemUnavailable"), ("id=ALPHA", "pictureUnavailable"),
        ])
        func getItemImageExplainsMissingPictures(parameter: String, error: String) async throws {
            let response = try await fake.send("thaw://get-item-image?\(query(parameter))&\(callback)").callbackResponse()
            #expect(response["error"] as? String == error)
            #expect(response["data"] == nil)
        }

        @Test("open-item opens the item through the Thaw Bar's source, with its button and display")
        func openItemOpensThroughTheSource() async throws {
            let display = "display=B1B1B1B1-0000-0000-0000-000000000000"
            let capture = try await fake.send("thaw://open-item?id=\(beta.uniqueIdentifier)&button=right&\(display)&\(callback)")
            #expect(alwaysHidden.opened == [.init(id: beta.uniqueIdentifier, button: .right, display: 9)])
            let data = try payload(of: capture)
            #expect(data["outcome"] as? String == "opened")

            hidden.opens = false
            let failed = try await fake.send("thaw://open-item?id=\(alpha.uniqueIdentifier)").openedURLs
            #expect(hidden.opened.map(\.button) == [.left], "left is the default, and no callback still opens")
            #expect(failed.isEmpty)
        }

        @Test("open-item reports what kept it from opening", arguments: [
            ("id=com.example.Missing", "itemUnavailable"), ("id=ALPHA&button=middle", "invalidRequest"), ("button=left", "invalidRequest"),
        ])
        func openItemReportsFailures(parameter: String, error: String) async throws {
            let response = try await fake.send("thaw://open-item?\(query(parameter))&\(callback)").callbackResponse()
            #expect(response["status"] as? String == "error")
            #expect(response["error"] as? String == error)
            #expect(hidden.opened.isEmpty)
        }
    }
}

/// The payload-free itemsDidChange notification.
@MainActor
@Suite("Partner items notification", .serialized, .skippedOnCI)
struct PartnerItemsNotifierTests {
    @Observable
    @MainActor
    final class Model {
        var value = 0
        var posts = 0
    }

    @Test("A burst of changes posts once, and a change that leaves the snapshot equal posts nothing")
    func burstPostsOnce() async throws {
        let model = Model()
        let notifier = PartnerItemsNotifier()
        var reads = 0
        notifier.start(snapshot: {
            reads += 1
            return model.value / 10
        }, post: {
            model.posts += 1
        })
        defer { notifier.stop() }
        await waitUntil { reads > 0 }
        try #require(reads > 0)

        for value in [10, 20, 30] {
            model.value = value
            await Task.yield()
        }
        await waitUntil { model.posts > 0 }
        model.value = 31
        try await Task.sleep(for: .seconds(1.5))
        #expect(model.posts == 1)
    }

    @Test("A snapshot changes when an item gets a picture, a capture or another section, readiness changes or an icon is picked")
    func snapshotFollowsWhatPartnersSee() throws {
        let alpha = LayoutEditorWorld.item("Alpha")
        let hidden = FakeThawBarSource([alpha])
        let alwaysHidden = FakeThawBarSource()
        func snapshot(iconChoices: Int = 0) -> PartnerItemsNotifier.Snapshot {
            PartnerItemsNotifier.snapshot(of: [hidden, alwaysHidden], on: 1, iconChoices: iconChoices)
        }
        var last = snapshot()

        hidden.pictures[alpha.uniqueIdentifier] = .icon(NSImage(size: NSSize(width: 16, height: 16)))
        #expect(snapshot() != last)
        last = snapshot()
        hidden.pictures[alpha.uniqueIdentifier] = .icon(NSImage(size: NSSize(width: 16, height: 16)))
        #expect(snapshot() == last, "an icon made again on the next read")
        hidden.pictures[alpha.uniqueIdentifier] = try .capture(ItemsFixture.glyph(width: 16, height: 16))
        #expect(snapshot() != last)
        last = snapshot()

        alwaysHidden.listed = hidden.listed
        alwaysHidden.pictures = hidden.pictures
        hidden.listed = []
        #expect(snapshot() != last)
        last = snapshot()
        hidden.hasFoundItems = false
        #expect(snapshot() != last)
        last = snapshot()
        #expect(snapshot(iconChoices: 1) != last)
    }

    @Test("Renaming an item changes the snapshot and arms the next one, since get-items sends the name", .scratchDefaults)
    func renameChangesTheSnapshot() {
        final class Flag: @unchecked Sendable {
            var isSet = false
        }
        var alpha = LayoutEditorWorld.item("Alpha")
        let hidden = FakeThawBarSource([alpha])
        let last = PartnerItemsNotifier.snapshot(of: [hidden], on: 1)
        let changed = Flag()
        withObservationTracking {
            _ = PartnerItemsNotifier.snapshot(of: [hidden], on: 1)
        } onChange: {
            changed.isSet = true
        }

        alpha.customName = "Renamed"
        #expect(changed.isSet, "custom names live in user defaults, which Observations can't see")
        #expect(PartnerItemsNotifier.snapshot(of: [hidden], on: 1) != last)
    }
}
