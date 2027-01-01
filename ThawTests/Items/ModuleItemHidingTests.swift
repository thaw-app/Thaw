//
//  ModuleItemHidingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import MenuBarModel
import PlatformRuntimeKit
import Testing
@testable import Thaw

/// Which items of the Widgets module Thaw has the module hide. Nothing here is written or posted.
@MainActor
@Suite("Hiding the module's items one by one")
struct ModuleItemHidingTests {
    @MainActor
    private final class State {
        var isActive = true
        var interval: TimeInterval = 0
        var isMenuOpen = false
        var published = 0
    }

    private let cpu = "\(ModuleItemHiding.bundleIdentifier):Thaw.Card.cpu"
    private let memory = "\(ModuleItemHiding.bundleIdentifier):Thaw.Card.memory"
    private let sections = RecordingSectionController()
    private let state = State()
    private let hiding: ModuleItemHiding

    init() {
        let state = state
        hiding = ModuleItemHiding(sections: sections, environment: .init(
            isActive: { state.isActive },
            tempShowInterval: { state.interval },
            isMenuOpen: { _ in state.isMenuOpen },
            publish: { state.published += 1 }
        ))
        sections.sectionAssignment = [cpu: .hidden, memory: .alwaysHidden, "com.example.app:Item": .hidden]
        sections.sectionsByIdentifier = [cpu: .hidden, memory: .alwaysHidden]
    }

    @Test("Each item follows its own section, and other apps' items are left to macOS")
    func followsSections() {
        #expect(hiding.hiddenItems == [cpu, memory])
        sections.shownSections = [.hidden]
        #expect(hiding.hiddenItems == [memory])
        sections.shownSections = []
        sections.sectionsByIdentifier[cpu] = .visible
        #expect(hiding.hiddenItems == [memory])
    }

    @Test("An item that found no room on the bar is hidden too")
    func includesOverflow() {
        let icon = "\(ModuleItemHiding.bundleIdentifier):Thaw.Widget.Preview"
        sections.overflowHiddenIdentifiers = [icon]
        #expect(hiding.hiddenItems == [cpu, memory, icon])
    }

    @Test("Nothing is hidden this way unless Native hiding runs")
    func onlyWithNativeHiding() {
        state.isActive = false
        #expect(hiding.hiddenItems.isEmpty)
    }

    @Test("An item shown for a while stays out of the list until its last reveal ends")
    func countsReveals() {
        hiding.noteRevealed(cpu)
        hiding.noteRevealed(cpu)
        #expect(hiding.hiddenItems == [memory] && hiding.revealedItems == [cpu])
        #expect(state.published == 1)
        hiding.noteConcealed(cpu)
        #expect(hiding.hiddenItems == [memory])
        hiding.noteConcealed(cpu)
        hiding.noteConcealed(cpu)
        #expect(hiding.hiddenItems == [cpu, memory])
        #expect(state.published == 2)
    }

    @Test("Other apps' items stay with the engine")
    func leavesOtherAppsAlone() {
        hiding.noteRevealed("com.example.app:Item")
        #expect(state.published == 0 && hiding.revealedItems.isEmpty)
        #expect(!hiding.scheduleConceal("com.example.app:Item"))
    }

    @Test("A scheduled conceal hands back every reveal it carries, once the item's menu has closed")
    func scheduledConceal() async throws {
        hiding.noteRevealed(cpu)
        hiding.noteRevealed(cpu)
        state.interval = 0.05
        state.isMenuOpen = true
        #expect(hiding.scheduleConceal(cpu))
        #expect(hiding.scheduleConceal(cpu))
        try await Task.sleep(for: .milliseconds(200))
        #expect(sections.immediateConceals.isEmpty && hiding.revealedItems == [cpu])
        state.isMenuOpen = false
        for _ in 0 ..< 200 where !hiding.revealedItems.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(sections.immediateConceals == [cpu, cpu])
        #expect(hiding.hiddenItems == [cpu, memory])
    }

    @Test("A card shown with another item, or held shown, is hidden again when it is handed back")
    func sharedReveals() {
        hiding.start(changes: Empty<Void, Never>())
        let ledger = SharedSwitchReveals()
        sections.revealItemTemporarily(cpu, alongside: [memory], ledger: ledger)
        #expect(hiding.hiddenItems.isEmpty)
        sections.concealTemporarilyRevealedItemUnlessHeld(cpu, holds: nil, ledger: ledger)
        #expect(hiding.hiddenItems == [cpu, memory])

        let holds = HeldItemReveals(reveal: { _ in }, conceal: { _ in }, noteHold: { _, _ in })
        holds.hold(cpu, for: "module")
        sections.revealItemTemporarily(cpu, alongside: [], ledger: ledger)
        sections.concealTemporarilyRevealedItemUnlessHeld(cpu, holds: holds, ledger: ledger)
        #expect(hiding.hiddenItems == [memory])
        sections.concealReleasedItem(cpu, ledger: ledger)
        #expect(hiding.hiddenItems == [cpu, memory])
    }

    @Test("A change of the layout is read once it has taken effect")
    func followsChanges() async {
        let changes = PassthroughSubject<Void, Never>()
        hiding.start(changes: changes)
        #expect(ModuleItemHiding.current === hiding)
        changes.send()
        #expect(state.published == 0)
        for _ in 0 ..< 200 where state.published == 0 {
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(state.published == 1)
    }

    @Test("The one for the live engine takes over the reveal paths and hides nothing before there are items")
    func liveEngine() {
        let appState = AppState()
        let context = RuntimeSectionContextAdapter(appState: appState, revealAttribution: RevealAttribution())
        let controller = RuntimeSectionController(context: context)
        let live = ModuleItemHiding.live(controller: controller, context: context, isActive: { true })
        #expect(ModuleItemHiding.current === live)
        #expect(live.hiddenItems.isEmpty)
    }

    @Test("A card without a picture has a symbol of its own, and an unknown one has none")
    func cardSymbols() {
        func item(_ title: String) -> MenuBarItem {
            ItemsFixture.item(title, tag: MenuBarItemTag(namespace: .string(ModuleItemHiding.bundleIdentifier), title: title), x: 0, y: 3, windowID: 1)
        }
        for card in ["cpu", "memory", "network", "battery", "storage", "dock", "audio", "devices", "ports"] {
            #expect(ThawExtraGlyph.image(for: item("Thaw.Card.\(card)"))?.isTemplate == true, "\(card)")
        }
        #expect(ThawExtraGlyph.image(for: item("Thaw.Card.future")) == nil)
    }
}
