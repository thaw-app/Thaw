//
//  AutomationLogTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw
import ThawModuleKit

@MainActor
@Suite("What Thaw did on its own", .serialized, .scratchDefaults)
struct AutomationLogTests {
    private typealias Event = AutomationEvent

    @Test("Only a profile a Focus, Space or display applied is noted, with the name its rule shows")
    func appliedProfiles() {
        let id = UUID()
        var profile = ProfileMetadata(id: id, name: "Office", createdAt: .now, modifiedAt: .now)
        profile.associatedDisplayUUID = "STUDIO"
        profile.associatedDisplayName = "Studio Display"
        profile.associatedSpaceKey = "space-2"
        profile.associatedSpaceName = "Desktop 2"
        func applied(_ source: ProfileActivation.Source, restored: Bool = false) -> Event.Kind? {
            Event.applied(ProfileActivation(profileID: id, source: source, restoredAtLaunch: restored), profiles: [profile])
        }
        #expect(applied(.display(uuid: "STUDIO")) == .appliedProfile(name: "Office", cause: .display(name: "Studio Display")))
        #expect(applied(.space(key: "space-2")) == .appliedProfile(name: "Office", cause: .space(name: "Desktop 2")))
        #expect(applied(.space(key: "space-9")) == .appliedProfile(name: "Office", cause: .space(name: nil)), "a name only for its own Space")
        #expect(applied(.focus) == .appliedProfile(name: "Office", cause: .focus))
        #expect(applied(.you) == nil)
        #expect(applied(.display(uuid: "STUDIO"), restored: true) == nil, "keeping a profile at launch applies nothing")
        #expect(Event.applied(ProfileActivation(profileID: UUID(), source: .focus), profiles: [profile]) == nil)
    }

    @Test("A Zen Mode request is noted only when it turned Zen Mode on or off, with what ended it")
    func zenModeChanges() {
        #expect(Event.zenMode(wasOn: false, isOn: true, causeBefore: nil, causeAfter: .camera) == .zenModeOn(.camera))
        #expect(Event.zenMode(wasOn: true, isOn: false, causeBefore: .screenShared, causeAfter: nil) == .zenModeOff(.screenShared))
        #expect(Event.zenMode(wasOn: true, isOn: true, causeBefore: .camera, causeAfter: .screenShared) == nil, "already on")
        #expect(Event.zenMode(wasOn: false, isOn: false, causeBefore: nil, causeAfter: nil) == nil)
        #expect(Event.zenMode(wasOn: false, isOn: true, causeBefore: nil, causeAfter: .turnedOnByYou) == nil, "yours isn't automatic")
    }

    @Test("A trigger's items shown one after another are one event, and the list keeps the last ten")
    func merging() {
        let log = AutomationLog()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        log.record(.showedItems(count: 1, app: "Chat"), at: start)
        log.record(.showedItems(count: 1, app: "Chat"), at: start.addingTimeInterval(1))
        #expect(log.events.map(\.kind) == [.showedItems(count: 2, app: "Chat")])

        log.record(.showedItems(count: 1, app: "Mail"), at: start.addingTimeInterval(1.5))
        log.record(.showedItems(count: 1, app: "Mail"), at: start.addingTimeInterval(10))
        #expect(log.events.map(\.kind) == [
            .showedItems(count: 1, app: "Mail"), .showedItems(count: 1, app: "Mail"), .showedItems(count: 2, app: "Chat"),
        ], "a later hold is a new event")

        for minute in 1 ... 12 {
            log.record(.zenModeOn(.camera), at: start.addingTimeInterval(Double(minute) * 60))
        }
        #expect(log.events.count == AutomationLog.limit)
        #expect(log.events.first?.date == start.addingTimeInterval(12 * 60), "newest first")
    }

    @Test("A hold names its app by the switched-on trigger that lists the item")
    func holdingApp() {
        let rules = [
            SavedTriggers.Rule(appName: "Off", targets: [.init(id: "test.chat:Item", name: "Chat")], isEnabled: false),
            SavedTriggers.Rule(appName: "Chat", targets: [.init(id: "test.chat:Item", name: "Chat")], isEnabled: true),
        ]
        #expect(Event.app(holding: "test.chat:Item", in: rules) == "Chat")
        #expect(Event.app(holding: "test.other:Item", in: rules) == nil)
    }

    @Test("Holds from anything but the Triggers module aren't triggers")
    func otherSenders() {
        let log = AutomationLog()
        log.noteHold(of: "test.chat:Item", by: "test.launcher")
        #expect(log.events.isEmpty)
    }

    @Test("A new hold reaches the log with its sender, and asking again for a held item doesn't")
    func holdsAreHeard() {
        var heard: [String] = []
        let holds = HeldItemReveals(reveal: { _ in }, conceal: { _ in }, noteHold: { heard.append("\($0) \($1)") })
        holds.hold("test.chat:Item", for: "triggers")
        holds.hold("test.chat:Item", for: "triggers")
        holds.hold("test.chat:Item", for: "launcher")
        #expect(heard == ["test.chat:Item triggers", "test.chat:Item launcher"])
    }

    @Test("Activating a profile on its own lands in the log, and one you chose doesn't")
    func activation() {
        let log = AutomationLog()
        let manager = ProfileManager()
        let id = UUID()
        manager.profiles = [ProfileMetadata(id: id, name: "Office", createdAt: .now, modifiedAt: .now)]
        manager.activate(id, by: .you, log: log)
        #expect(log.events.isEmpty)
        manager.activate(id, by: .focus, log: log)
        #expect(log.events.map(\.kind) == [.appliedProfile(name: "Office", cause: .focus)])
    }

    @Test("Automatic Zen Mode notes turning on and the end that turned it off")
    func zenModeRequests() {
        let appState = AppState()
        let manager = appState.menuBarManager
        let log = AutomationLog()
        manager.setAutomaticZenMode(.camera, reason: .recording, log: log)
        manager.setAutomaticZenMode(.cameraAndMicrophone, reason: .recording, log: log)
        manager.setAutomaticZenMode(nil, reason: .recording, log: log)
        #expect(log.events.map(\.kind) == [.zenModeOff(.cameraAndMicrophone), .zenModeOn(.camera)])
    }

    @Test("The settings process shows the app's log")
    func acrossTheLink() throws {
        let appLog = AutomationLog()
        let pageLog = AutomationLog()
        appLog.record(.zenModeOn(.screenShared))
        let payload = try #require(AutomationLink.app(appLog).statuses[AutomationLink.recent]?())
        AutomationLink.child(pageLog).statuses[AutomationLink.recent]?(payload)
        #expect(pageLog.events == appLog.events)

        let appState = AppState()
        #expect(SettingsLinkFeatures.app(appState).contains { $0.statuses[AutomationLink.recent] != nil })
        #expect(SettingsLinkFeatures.child(appState).contains { $0.statuses[AutomationLink.recent] != nil })
    }
}
