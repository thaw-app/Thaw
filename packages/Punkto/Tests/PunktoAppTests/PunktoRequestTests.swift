//
//  PunktoRequestTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoApp
import Testing

@MainActor
@Suite(.serialized)
struct PunktoRequestTests {
    @Test
    func `punkto links name a request, in any case, and nothing else does`() throws {
        #expect(try PunktoRequest(url: #require(URL(string: "punkto://bar"))) == .bar)
        #expect(try PunktoRequest(url: #require(URL(string: "PUNKTO://Panel"))) == .panel)
        #expect(try PunktoRequest(url: #require(URL(string: "punkto://show?from=raycast"))) == .show)
        #expect(try PunktoRequest(url: #require(URL(string: "punkto://hide-app?bundle=com.example.b"))) == nil)
        #expect(try PunktoRequest(url: #require(URL(string: "thaw://toggle"))) == nil)
    }

    @Test
    func `a request sent before launch waits for the handler, then goes straight through`() {
        PunktoRequests.reset()
        defer { PunktoRequests.reset() }
        var handled: [PunktoRequest] = []

        PunktoRequests.send(.show)
        PunktoRequests.send(.bar)
        #expect(handled.isEmpty)

        PunktoRequests.handle { handled.append($0) }
        #expect(handled == [.show, .bar])

        PunktoRequests.send(.hide)
        #expect(handled == [.show, .bar, .hide])
    }

    @Test
    func `the model leaves the bar and the panel to the menu bar item`() {
        let fake = PunktoFake()
        fake.saved = ["com.example.a"]
        let model = fake.makeModel()
        let before = fake.hides.count

        #expect(!model.handle(.bar))
        #expect(!model.handle(.panel))
        #expect(fake.hides.count == before)
    }
}

struct PunktoPanelSectionTests {
    @Test
    func `a footer tab opens its section, closes it when open, and switches from another`() {
        #expect(PunktoPanelSection.opening(.settings, from: nil) == .settings)
        #expect(PunktoPanelSection.opening(.settings, from: .settings) == nil)
        #expect(PunktoPanelSection.opening(.privacy, from: .settings) == .privacy)
        #expect(PunktoPanelSection(rawValue: "") == nil)
    }
}
