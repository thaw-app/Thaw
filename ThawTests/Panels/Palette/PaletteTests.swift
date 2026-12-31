//
//  PaletteTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Ifrit
import MenuBarModel
import Testing
@testable import Thaw

/// How the palette lists and orders items: inventory from the item cache, then prefix matches first.
@Suite("Palette inventory and ranking", .serialized, .scratchDefaults)
@MainActor
struct PaletteRankingTests {
    private static func candidate(_ name: String, owner: String = "", key: String = "", originalName: String = "") -> PaletteCandidate {
        PaletteCandidate(
            item: LayoutEditorWorld.item(name),
            displayName: name,
            ownerName: owner,
            identityKey: key,
            originalName: originalName
        )
    }

    @Test("Properties carry the owner and original name only when they differ and the key only when it is not a placeholder")
    func properties() {
        #expect(Self.candidate("Battery").properties.count == 1)
        #expect(Self.candidate("Battery", owner: "Battery").properties.count == 1)
        #expect(Self.candidate("Battery", owner: "Coconut", key: "com.example:Battery").properties.count == 3)
        #expect(Self.candidate("Battery", owner: "Coconut", key: "com.example:Item-2").properties.count == 2)
        #expect(Self.candidate("Power", originalName: "Battery").properties.count == 2)
        #expect(Self.candidate("Power", owner: "Battery", originalName: "Battery").properties.count == 2)
        #expect(Self.candidate("Battery", originalName: "Battery").properties.count == 1)
    }

    @Test("A renamed item is still found by its own name, which counts as a prefix match")
    func renamedItemsMatchTheirOriginalName() {
        let renamed = Self.candidate("Tunes", originalName: "Now Playing")
        let candidates = [Self.candidate("Snow Report"), renamed, Self.candidate("Unrelated")]
        let ranked = PaletteCandidate.ranked(matching: "now", in: candidates, using: PaletteCandidate.matcher())
        #expect(ranked.first?.displayName == "Tunes")
        #expect(!PaletteCandidate.ranked(matching: "now", in: [Self.candidate("Tunes")], using: PaletteCandidate.matcher()).contains { $0.displayName == "Tunes" })
    }

    @Test("The subtitle is the owner, when it says something the title does not")
    func subtitle() {
        #expect(Self.candidate("Battery").subtitle == nil)
        #expect(Self.candidate("Battery", owner: "Battery").subtitle == nil)
        #expect(Self.candidate("Battery", owner: "Coconut").subtitle == "Coconut")
    }

    @Test("A name that starts with the query ranks above a better fuzzy match inside a word")
    func prefixMatchesFirst() throws {
        let candidates = [
            Self.candidate("Sublime Clipboard"),
            Self.candidate("Clipy"),
            Self.candidate("Weather", owner: "Clima"),
            Self.candidate("Unrelated"),
        ]
        let ranked = PaletteCandidate.ranked(matching: "cli", in: candidates, using: Fuse(threshold: 0.5))
        let names = ranked.map(\.displayName)
        #expect(!names.contains("Unrelated"))
        let clipy = try #require(names.firstIndex(of: "Clipy"))
        let weather = try #require(names.firstIndex(of: "Weather"))
        let sublime = try #require(names.firstIndex(of: "Sublime Clipboard"))
        #expect(clipy < sublime)
        #expect(weather < sublime, "an owner prefix counts as a prefix match")
    }

    @Test("Inventory lists actionable cached items left to right")
    func inventory() {
        let world = LayoutEditorWorld()
        let right = LayoutEditorWorld.item("Right")
        let left = LayoutEditorWorld.item("Left")
        world.seat([right, left])
        let candidates = PaletteCandidate.inventory(from: world.appState.itemInventory)
        let names = candidates.map(\.item.tag.title)
        #expect(names == ["Right", "Left"].sorted { lhs, rhs in
            (lhs == "Right" ? right : left).bounds.minX < (rhs == "Right" ? right : left).bounds.minX
        })
        #expect(candidates.allSatisfy { $0.identityKey == $0.item.uniqueIdentifier })
    }

    @Test("Inventory from a cache lists that cache's actionable items")
    func inventoryFromACache() {
        let kept = LayoutEditorWorld.item("Kept")
        var cache = MenuBarItemCache(displayID: nil)
        cache[.hidden] = [kept]
        #expect(PaletteCandidate.inventory(from: cache).map(\.item) == [kept])
    }

    @Test("Inventory keeps a renamed item's name from before the rename to match it by")
    func inventoryKeepsOriginalNames() {
        let renamed = LayoutEditorWorld.item("Renamed")
        let kept = LayoutEditorWorld.item("Kept")
        let before = MenuBarItemDisplayName.displayName(for: renamed)
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = [renamed, kept]
        Defaults.set([renamed.uniqueIdentifier: "Heat"], forKey: .menuBarItemCustomNames)
        let candidates = Dictionary(uniqueKeysWithValues: PaletteCandidate.inventory(from: cache).map { ($0.item.tag.title, $0) })
        #expect(candidates["Renamed"]?.displayName == "Heat")
        #expect(candidates["Renamed"]?.originalName == before)
        #expect(candidates["Kept"]?.originalName == "", "an item that keeps its name has no other")
    }
}

/// The palette matches three fields per item where MenuBarSearchPanel
/// matches one, so these cover which fields reach the matcher at all.
@Suite("Palette candidate properties")
struct PaletteCandidateTests {
    /// The AX provider mints Item-<n> for children that publish no title.
    /// Every one of them fuzzy-matches the query "item", so they must not
    /// reach the matcher.
    @Test("Placeholder identity keys are not matchable")
    func placeholderKeysDropped() {
        #expect(PaletteCandidate.matchableIdentityKey("com.example.app:Item-0") == nil)
        #expect(PaletteCandidate.matchableIdentityKey("com.example.app:Item-12") == nil)
        #expect(PaletteCandidate.matchableIdentityKey("Item-3") == nil)
    }

    @Test("Real identity keys stay matchable")
    func realKeysKept() {
        #expect(PaletteCandidate.matchableIdentityKey("com.example.app:Battery") != nil)
        // "Item-" with a non-numeric tail is a real title, not a placeholder.
        #expect(PaletteCandidate.matchableIdentityKey("com.example.app:Item-Tracker") != nil)
        #expect(PaletteCandidate.matchableIdentityKey("com.example.app:Items") != nil)
    }

    @Test("An empty key is not matchable")
    func emptyKeyDropped() {
        #expect(PaletteCandidate.matchableIdentityKey("") == nil)
    }
}
