//
//  SettingsLinkLayoutTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Foundation
import MenuBarModel
import Observation
import Testing
@testable import Thaw

private typealias Link = LayoutSettingsLink

/// What the relay reads, with how often it read each part.
@MainActor
@Observable
private final class FakeLayout {
    var sections = LayoutState.Sections()
    var conditions = LayoutState.Conditions()
    @ObservationIgnored var capturePauseMinutes: Int?
    /// Changes without being observed, as the section engine does.
    @ObservationIgnored var items = LayoutState.Items()
    @ObservationIgnored let changes = PassthroughSubject<Void, Never>()
    @ObservationIgnored var reads: [String: Int] = [:]

    private func read<Part>(_ name: String, _ part: Part) -> Part {
        reads[name, default: 0] += 1
        return part
    }

    var app: LayoutStateRelay.App {
        LayoutStateRelay.App(
            sections: { self.read("sections", self.sections) },
            items: { self.read("items", self.items) },
            conditions: { self.read("conditions", self.conditions) },
            capturePauseMinutes: { self.capturePauseMinutes },
            changes: { self.changes.eraseToAnyPublisher() }
        )
    }
}

@MainActor
@Suite("Settings process link, Layout page", .serialized, .scratchDefaults)
struct SettingsLinkLayoutTests {
    private static let topics = [
        Link.sections, Link.items, Link.conditions, Link.groups, Link.spacers, Link.customItems, Link.history, Link.notice,
    ]

    private let world = LayoutEditorWorld()
    private let page = AppState()

    private var appState: AppState {
        world.appState
    }

    private func listen(_ showsLayout: Bool, to feature: SettingsAppFeature) throws {
        try feature.commands[Link.listen]?(#require(SettingsLinkPayload.encode(showsLayout)))
    }

    /// Hands the page's side everything the app would send it now.
    private func send(_ feature: SettingsAppFeature, to mirror: LayoutStateMirror) {
        for topic in Self.topics {
            if let payload = feature.statuses[topic]?() {
                mirror.feature.statuses[topic]?(payload)
            }
        }
    }

    @Test("The layout is read while a Layout page is open, one part when that part changes, and not at all otherwise")
    func readsWhileShown() async throws {
        let fake = FakeLayout()
        let relay = LayoutStateRelay(app: fake.app, pace: .milliseconds(1))
        let feature = SettingsAppFeature.layout(appState, relay: relay)
        #expect(Self.topics.allSatisfy { feature.statuses[$0]?() == nil })
        #expect(fake.reads.isEmpty)

        try listen(true, to: feature)
        #expect(await settingsLinkWait { Self.topics.allSatisfy { feature.statuses[$0]?() != nil } })
        let first = fake.reads
        fake.conditions.areControlItemsMissing = true
        #expect(await settingsLinkWait { relay.conditions?.areControlItemsMissing == true })
        #expect(fake.reads["sections"] == first["sections"] && fake.reads["items"] == first["items"])

        fake.items.rows = ["visible": ["a"]]
        fake.changes.send()
        #expect(await settingsLinkWait { relay.items?.rows == ["visible": ["a"]] })

        try listen(false, to: feature)
        #expect(Self.topics.allSatisfy { feature.statuses[$0]?() == nil })
        let last = fake.reads
        fake.sections.isOperational = true
        fake.changes.send()
        try await Task.sleep(for: .milliseconds(30))
        #expect(fake.reads == last)

        try listen(true, to: feature)
        #expect(await settingsLinkWait { relay.sections?.isOperational == true }, "a page opened again reads the layout as it is by then")
        feature.processEnded()
        #expect(!relay.isListening && relay.sections == nil)
    }

    @Test("A pause of screen captures, which nothing announces, has the conditions read again")
    func capturePause() async throws {
        let fake = FakeLayout()
        let relay = LayoutStateRelay(app: fake.app, pace: .milliseconds(1), pausePace: .milliseconds(1))
        try listen(true, to: SettingsAppFeature.layout(appState, relay: relay))
        #expect(await settingsLinkWait { relay.conditions != nil })
        let first = fake.reads["conditions", default: 0]
        fake.capturePauseMinutes = 2
        #expect(await settingsLinkWait { fake.reads["conditions", default: 0] > first })
        relay.stop()
    }

    @Test("The page's section controller answers as the app's does, and lists the same items")
    func mirroredSections() async throws {
        let items = ["A", "B", "C"].map { LayoutEditorWorld.item($0) }
        let ids = items.map(\.uniqueIdentifier)
        let controller = RecordingSectionController(order: [.visible: ids])
        for id in ids {
            controller.itemSections[id] = .visible
            controller.authoredSections[id] = .visible
        }
        controller.itemSections[ids[1]] = .hidden
        controller.revealedSection = .hidden
        controller.nativeOverflowActive = true
        world.seat(items)
        appState.menuBarManager.sectionController = controller

        let relay = LayoutStateRelay(app: .live(appState), pace: .milliseconds(1))
        let feature = SettingsAppFeature.layout(appState, relay: relay)
        let mirror = LayoutStateMirror(appState: page) { _ in }
        try listen(true, to: feature)
        #expect(await settingsLinkWait { relay.sections != nil && relay.items != nil })
        send(feature, to: mirror)

        let mirrored = mirror.controller
        #expect(items.map { mirrored.section(for: $0) } == [.visible, .hidden, .visible])
        #expect(ids.map { mirrored.authoredSection(for: $0) } == [.visible, .visible, .visible])
        #expect(mirrored.revealedSection == .hidden)
        #expect(mirrored.sectionItemOrder == controller.sectionItemOrder)
        #expect(MenuBarSectionName.allCases.allSatisfy { mirrored.isSectionHidden($0) == controller.isSectionHidden($0) })
        if let display = mirrored.items.overflows.first?.displayID {
            #expect(mirrored.isNativeOverflowActive(on: display))
        }
        for section in MenuBarSectionName.allCases {
            let listed = LayoutDisplayedItems.items(in: section, from: DisplayedItemInventory.cache(appState: appState), appState: appState)
            #expect(mirrored.items.listed(in: section, from: appState.itemManager.itemCache) == listed)
            #expect(mirrored.ordered(listed.reversed(), in: section) == listed)
        }

        mirrored.setSection(.alwaysHidden, identifier: ids[0])
        mirrored.setSectionOrder([], for: .visible)
        #expect(mirrored.section(for: ids[0]) == .visible && mirrored.sectionItemOrder == controller.sectionItemOrder, "only the app moves items")
    }

    @Test("An item Layout lists otherwise than the item list has it is sent whole; one not here yet waits")
    func listedItems() {
        let (seated, folded) = (LayoutEditorWorld.item("Seated"), LayoutEditorWorld.item("Folded"))
        var cache = MenuBarItemCache(displayID: 1)
        cache[.visible] = [seated]
        let state = LayoutState.Items(rows: ["visible": [folded.uniqueIdentifier, "late", seated.uniqueIdentifier]], others: [folded])
        #expect(state.listed(in: .visible, from: cache) == [folded, seated])
        #expect(state.listed(in: .hidden, from: cache).isEmpty)
    }

    @Test("The page is told what undo would do, and of a refusal until the app lets it go")
    func historyAndNotice() async throws {
        let relay = LayoutStateRelay(app: FakeLayout().app)
        let feature = SettingsAppFeature.layout(appState, relay: relay)
        let mirror = LayoutStateMirror(appState: page) { _ in }
        try listen(true, to: feature)

        let undoManager = appState.layoutUndo
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        undoManager.registerUndo(withTarget: undoManager) { _ in }
        undoManager.setActionName("Move Item")
        undoManager.endUndoGrouping()
        appState.layoutHistory.refresh()
        let refusal = LayoutBarFeedbackCenter.itemNotMovable(itemName: "Clock")
        appState.layoutFeedback.post(refusal)
        send(feature, to: mirror)
        #expect(page.layoutHistory.canUndo && !page.layoutHistory.canRedo)
        #expect(page.layoutHistory.undoTitle == undoManager.undoMenuItemTitle)
        #expect(page.layoutFeedback.refusal == refusal)
        #expect(page.layoutFeedback.refusal?.message == refusal.message)

        appState.layoutFeedback.clear()
        send(feature, to: mirror)
        #expect(page.layoutFeedback.refusal == nil)
    }

    @Test("The app hears of a Layout page only while this process shows one")
    func reporting() async {
        let navigation = page.navigationState
        defer { navigation.isSettingsPresented = false }
        navigation.settingsNavigationIdentifier = .menuBarLayout
        navigation.isSettingsPresented = true
        #expect(!LayoutStateMirror(appState: page, showsPane: { _ in false }) { _ in }.showsLayout, "Layout is handed to the app")

        var reported: [Bool] = []
        let mirror = LayoutStateMirror(appState: page, showsPane: { _ in true }) { reported.append($0) }
        mirror.feature.statuses[SettingsItemsLink.hello]?(Data())
        #expect(await settingsLinkWait { reported == [true] })
        navigation.settingsNavigationIdentifier = .general
        #expect(await settingsLinkWait { reported == [true, false] })
    }

    @Test("The page reads what the app sent as if it were its own, and waits for all of it")
    func pageState() throws {
        appState.settings.layout.enableAlwaysHiddenSection = true
        page.settings.layout.enableAlwaysHiddenSection = true
        let (seated, other) = (LayoutEditorWorld.item("Seated"), LayoutEditorWorld.item("Other"))
        let mirror = LayoutStateMirror(appState: page, showsPane: { _ in true }) { _ in }
        func send(_ topic: String, _ part: some Encodable) throws {
            try mirror.feature.statuses[topic]?(#require(SettingsLinkPayload.encode(part)))
        }
        #expect(page.mirroredLayout === mirror.controller)
        #expect(page.menuBarManager.section(withName: .alwaysHidden)?.isEnabled == true)

        try send(Link.sections, LayoutState.Sections())
        var items = LayoutState.Items(rows: ["hidden": [other.uniqueIdentifier, seated.uniqueIdentifier]], others: [seated, other])
        items.places[other.uniqueIdentifier] = LayoutState.Place(section: .hidden, authored: .hidden, allowed: [], canBeForgotten: true)
        items.overflows = [LayoutState.Overflow(displayID: 7, isActive: true, controlBounds: [])]
        try send(Link.items, items)
        #expect(!mirror.controller.isReady)

        var conditions = LayoutState.Conditions()
        conditions.areControlItemsMissing = true
        conditions.unseenHosts = ["com.example.unseen"]
        conditions.notShownOnBar = [seated.tag]
        conditions.nativeHiding.untrackedApps = ["com.example.untracked"]
        conditions.nativeHiding.leftAloneApps = ["com.example.alone"]
        try send(Link.conditions, conditions)
        #expect(mirror.controller.isReady)
        #expect(!mirror.controller.refreshHidingAvailability(), "nothing has changed until the app answers")

        #expect(LayoutDisplayedItems.items(in: .hidden, appState: page, runningApplications: []) == [other, seated])
        #expect(LayoutStandInForget.isOffered(for: other, appState: page) && !LayoutStandInForget.isOffered(for: seated, appState: page))
        #expect(page.nativeOverflowPresence.displayIDs == [7])
        #expect(page.itemManager.areControlItemsMissing)
        #expect(page.itemManager.unseenHostBundleIDs == ["com.example.unseen"])
        #expect(page.itemManager.itemsNotShownOnBarTags == [seated.tag])
        #expect(page.menuBarManager.nativeUntrackedBundleIDs == ["com.example.untracked"])
        #expect(page.menuBarManager.nativeLeftAloneBundleIDs == ["com.example.alone"])
    }

    @Test("While the page is open there, the app behind it leaves announcing a refusal to it")
    func announcedOnce() throws {
        let relay = LayoutStateRelay(app: FakeLayout().app)
        let feature = SettingsAppFeature.layout(appState, relay: relay)
        #expect(appState.layoutFeedback.announces())
        try listen(true, to: feature)
        #expect(appState.layoutFeedback.announces() == NSApp.isActive)
        #expect(page.layoutFeedback.announces())
        feature.processEnded()
        #expect(appState.layoutFeedback.announces())
    }

    @Test("The Layout page's share of the link is on both sides")
    func registered() {
        #expect(SettingsLinkFeatures.app(appState).contains { $0.commands[Link.listen] != nil })
        #expect(SettingsLinkFeatures.child(page).contains { $0.statuses[Link.items] != nil })
    }
}
