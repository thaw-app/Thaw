//
//  IconPaneLiveTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The pane's content read from an AppState that was never set up, and the commands it runs there.
@MainActor
@Suite("Icon pane content", .serialized, .scratchDefaults)
struct IconPaneLiveTests {
    private static let caller = MicrophoneUser(processIdentifier: 1, bundleIdentifier: nil, name: "Alpha")

    @Test("Each section toggle names its state, and Always Hidden has one only while it is on", arguments: [false, true])
    func sectionToggles(alwaysHiddenEnabled: Bool) throws {
        let appState = AppState()
        appState.settings.layout.enableAlwaysHiddenSection = alwaysHiddenEnabled
        let content = IconPaneLive.content(appState: appState)
        let hidden = try #require(appState.menuBarManager.section(withName: .hidden))
        let alwaysHidden = try #require(appState.menuBarManager.section(withName: .alwaysHidden))
        let enabled = [hidden, alwaysHidden].filter(\.isEnabled).map(\.name)
        #expect(content.sectionToggles.map(\.name) == enabled)
        #expect(content.sections == [.visible] + enabled)
        if let toggle = content.sectionToggles.first(where: { $0.name == .hidden }) {
            #expect(toggle.isHidden == hidden.isHidden)
            #expect(toggle.isEnabled == hidden.isToggleEnabled)
            #expect(toggle.title == (hidden.isHidden ? String(localized: "Show Hidden Items") : String(localized: "Hide Hidden Items")))
        }
    }

    @Test("Each section toggle title says what choosing it will do", arguments: [
        (true, MenuBarSectionName.hidden, "Show Hidden Items"),
        (false, .hidden, "Hide Hidden Items"),
        (true, .alwaysHidden, "Show Always Hidden Items"),
        (false, .alwaysHidden, "Hide Always Hidden Items"),
        (true, .visible, "Show Visible Items"),
        (false, .visible, "Hide Visible Items"),
    ])
    func sectionToggleTitles(isHidden: Bool, name: MenuBarSectionName, expected: String) {
        let toggle = IconPaneContent.SectionToggle(name: name, isHidden: isHidden, isEnabled: true, shortcut: nil)
        #expect(toggle.title == String(localized: String.LocalizationValue(expected)))
        #expect(toggle.systemImage == (isHidden ? "eye" : "eye.slash"))
    }

    @Test("What is recording is listed, one line per microphone app and one for the camera", arguments: [true, false])
    func recordingReadouts(cameraInUse: Bool) {
        let appState = AppState()
        appState.recordingWatchManager.activity = RecordingActivity(microphoneUsers: [Self.caller], isCameraInUse: cameraInUse)
        let readouts = IconPaneLive.content(appState: appState).readouts
        let microphone = IconPaneContent.Readout(title: String(localized: "Microphone: \("Alpha")"), device: .microphone)
        let camera = IconPaneContent.Readout(title: String(localized: "Camera in Use"), device: .camera)
        #expect(readouts == (cameraInUse ? [microphone, camera] : [microphone]))
        #expect(readouts.map(\.systemImage) == (cameraInUse ? ["mic.fill", "video.fill"] : ["mic.fill"]))
        #expect(IconPaneLive.content(appState: AppState()).readouts.isEmpty, "nothing is listed while nothing records")
    }

    @Test("The search row shows its keyboard shortcut as the Hotkeys page does")
    func searchShortcut() throws {
        let appState = AppState()
        let hotkey = try #require(appState.settings.hotkeys.hotkey(withAction: .searchMenuBarItems))
        let previous = hotkey.keyCombination
        let combination = KeyCombination(key: .space, modifiers: [.control, .option])
        hotkey.keyCombination = combination
        defer { hotkey.keyCombination = previous }
        #expect(IconPaneLive.content(appState: appState).searchShortcut == combination.displayValue(spaceName: String(localized: "Space")))
    }

    @Test("The swap bar switch mirrors the setting and sets it")
    func swapBar() {
        let appState = AppState()
        appState.settings.visibility.enableSwapBar = false
        #expect(IconPaneLive.content(appState: appState).swapBar == false)
        IconPaneLive.perform(.setSwapBar(true), appState: appState)
        #expect(appState.settings.visibility.enableSwapBar)
        #expect(IconPaneLive.content(appState: appState).swapBar == true)
    }

    @Test("The swap and Zen Mode switches follow a change made elsewhere while the pane is open, and Zen Mode's turns it on and off")
    func swapAndZenMode() async {
        Defaults.set(true, forKey: .swapActive)
        let appState = AppState()
        let manager = appState.menuBarManager
        var shown: IconPaneContent?
        let feed = IconPaneFeed(read: { IconPaneLive.content(appState: appState) }, show: { shown = $0 })
        feed.start()
        defer { feed.stop() }
        #expect(shown?.swapped == true && shown?.zenMode == false)

        manager.swap.clearSwapState()
        manager.setAutomaticZenMode(.screenShared, reason: .screenSharing)
        await IconPaneFixture.settle { shown?.swapped == false && shown?.zenMode == true }
        #expect(shown?.swapped == false && shown?.zenMode == true)
        #expect(shown?.zenModeCause == .screenShared)

        IconPaneLive.perform(.toggleZenMode, appState: appState)
        #expect(!manager.isZenModeActive)
        await IconPaneFixture.settle { shown?.zenMode == false }
        #expect(shown?.zenMode == false && shown?.zenModeCause == nil)
        IconPaneLive.perform(.toggleZenMode, appState: appState)
        #expect(manager.isZenModeActive)
        await IconPaneFixture.settle { shown?.zenModeCause != nil }
        #expect(shown?.zenModeCause == .turnedOnByYou)
    }

    @Test("Profiles are listed in order with the active one marked, and the list is empty without profiles")
    func profiles() throws {
        try ProfileTestDirectory.withManager(seeding: ["Home", "Work"]) { manager, _ in
            let appState = AppState()
            let work = try #require(manager.profiles.first { $0.name == "Work" })
            manager.activeProfileID = work.id
            let profiles = IconPaneLive.content(appState: appState, profileManager: manager).profiles
            #expect(profiles.map(\.name) == manager.profiles.map(\.name))
            #expect(profiles.map(\.id) == manager.profiles.map(\.id))
            #expect(profiles.filter(\.isActive).map(\.name) == ["Work"])
        }
        try ProfileTestDirectory.withManager(seeding: []) { manager, _ in
            #expect(IconPaneLive.content(appState: AppState(), profileManager: manager).profiles.isEmpty)
        }
    }

    @Test("Simple Mode leaves out the swap bar, the swap, Zen Mode, Profiles and the recording readouts, as it does in Settings", arguments: [false, true])
    func simpleMode(isOn: Bool) throws {
        try ProfileTestDirectory.withManager(seeding: ["Home"]) { manager, _ in
            let appState = AppState()
            appState.settings.general.simpleMode = isOn
            appState.recordingWatchManager.activity = RecordingActivity(microphoneUsers: [Self.caller])
            let content = IconPaneLive.content(appState: appState, profileManager: manager)
            #expect((content.swapBar == nil) == isOn)
            #expect((content.swapped == nil) == isOn)
            #expect((content.zenMode == nil) == isOn)
            #expect(content.profiles.isEmpty == isOn)
            #expect(content.readouts.isEmpty == isOn)
            #expect(!content.sectionToggles.isEmpty, "the section toggles stay")
        }
    }

    @Test("The pane lists the apps Layout lists, with Thaw's icon locked in place and without its dividers")
    func apps() throws {
        let world = LayoutEditorWorld()
        let alpha = LayoutEditorWorld.item("Alpha")
        let pair = LayoutEditorWorld.pair()
        let icon = LayoutEditorWorld.item(.visibleControlItem)
        world.seat([alpha, LayoutEditorWorld.item(.hiddenControlItem)] + pair + [icon])
        let content = IconPaneLive.content(appState: world.appState)
        let own = try #require(content.apps.last)
        #expect(own.itemIDs == [icon.uniqueIdentifier])
        #expect(own.lockReason?.contains(Constants.displayName) == true)
        let apps = Array(content.apps.dropLast())
        #expect(apps.map(\.id) == ["com.example.Alpha", "com.example.Pair"])
        #expect(content.snapshot == LayoutBatchMoveExecutor.snapshot(appState: world.appState), "drops land against the bar the rows were read from")
        #expect(apps.first?.itemIDs == [alpha.uniqueIdentifier])
        #expect(apps.last?.itemIDs == pair.map(\.uniqueIdentifier))
        #expect(apps.allSatisfy { $0.section == .visible })
    }

    @Test("Once the app state is gone the pane has nothing to show and does nothing")
    func withoutAppState() throws {
        weak var released: AppState?
        let pane: IconPane = {
            let appState = AppState()
            released = appState
            return IconPane.live(appState: appState)
        }()
        try #require(released == nil)
        #expect(pane.source.content() == IconPaneContent())
        #expect(pane.source.refusal() == nil)
        pane.source.perform(.search)
        #expect(!pane.press(.right))
    }

    @Test("A move from the pane says what happened the way Layout does, and gives back the moves that landed", arguments: [
        (LayoutBatchMoveOutcome.refused(.notMovable("a", .hidden)), true),
        (.refused(.moveRefused), true),
        (.unchanged(LayoutBatchMovePlan(itemIDs: ["a"], source: .hidden, target: .hidden, previousTargetOrder: ["a"], targetOrder: ["a"])), false),
        (.moved(LayoutBatchMovePlan(itemIDs: ["a"], source: .visible, target: .hidden, previousTargetOrder: [], targetOrder: ["a"])), false),
    ])
    func moveFeedback(outcome: LayoutBatchMoveOutcome, refuses: Bool) async {
        let feedback = LayoutBarFeedbackCenter()
        let move = LayoutBatchMove(itemIDs: ["a"], section: .hidden, placement: .end)
        var asked = [LayoutBatchMove]()
        let landed = await IconPaneMove.run([move], names: ["a": "Alpha"], feedback: feedback) {
            asked.append($0)
            return outcome
        }.value
        #expect(asked == [move])
        #expect((feedback.refusal != nil) == refuses)
        if case .moved = outcome {
            #expect(landed == [move])
        } else {
            #expect(landed.isEmpty)
        }
        if case .refused(.notMovable) = outcome {
            #expect(feedback.refusal?.title == LayoutBarFeedbackCenter.itemCannotMove(itemName: "Alpha", section: .hidden).title)
        }
        feedback.clear()
    }

    @Test("Moves run one after another, and the first refusal is the one shown")
    func moveBatch() async {
        let feedback = LayoutBarFeedbackCenter()
        let moves = [
            LayoutBatchMove(itemIDs: ["a"], section: .visible, placement: .start),
            LayoutBatchMove(itemIDs: ["b"], section: .hidden, placement: .end),
        ]
        var asked = [LayoutBatchMove]()
        await IconPaneMove.run(moves, names: ["a": "Alpha", "b": "Beta"], feedback: feedback) {
            asked.append($0)
            return .refused(.notMovable($0.itemIDs[0], $0.section))
        }.value
        #expect(asked == moves)
        #expect(feedback.refusal?.title == LayoutBarFeedbackCenter.itemCannotMove(itemName: "Alpha", section: .visible).title)
        feedback.clear()
    }

    @Test("An undo goes back as Layout's does: to the section's end once the old neighbour is gone, saying what stayed")
    func undoPath() async {
        let feedback = LayoutBarFeedbackCenter()
        let back = LayoutBatchMove(itemIDs: ["a"], section: .visible, placement: .after("gone"))
        let toEnd = LayoutBatchMove(itemIDs: ["a"], section: .visible, placement: .end)
        var asked = [LayoutBatchMove]()
        await IconPaneMove.undo([back], feedback: feedback) {
            asked.append($0)
            return $0 == back ? .refused(.unknownAnchor("gone")) : .refused(.moveRefused)
        }.value
        #expect(asked == [back, toEnd])
        #expect(feedback.refusal?.title == LayoutBatchMoveUndo.refusal(for: [.refused(.moveRefused)])?.title)
        feedback.clear()
    }

    @Test("The pane reads each item's names with its content, so its filter finds an item by the name the person gave it or its own")
    func itemNames() throws {
        let world = LayoutEditorWorld()
        let item = LayoutEditorWorld.item("Alpha")
        world.seat([item])
        let before = MenuBarItemDisplayName.displayName(for: item)
        Defaults.set([item.uniqueIdentifier: "Home Network"], forKey: .menuBarItemCustomNames)
        var content = IconPaneLive.content(appState: world.appState)
        let names = try #require(content.itemNames[item.uniqueIdentifier])
        #expect(names.displayName == "Home Network")
        #expect(names.originalName == before)
        #expect(IconPaneFilter.apps(matching: "network", in: content).map(\.item) == [item])
        // The test process owns the item, so its own name is its owner's as well; one apart from both still finds it.
        content.itemNames[item.uniqueIdentifier] = IconPaneContent.ItemNames(displayName: names.displayName, ownerName: names.ownerName, originalName: "Airport")
        #expect(IconPaneFilter.apps(matching: "airport", in: content).map(\.item) == [item])
    }

    @Test("The keys move through the pane, open its page and run its rows")
    func keys() {
        var content = IconPaneContent()
        content.profiles = [IconPaneContent.Profile(id: UUID(), name: "Home", isActive: false)]
        var performed = [IconPaneCommand]()
        let pane = IconPaneFixture.pane(content) { performed.append($0) }
        #expect(pane.press(.down))
        #expect(pane.state.focus == .search)
        #expect(pane.press(.activate))
        #expect(performed == [.search])
        #expect(pane.press(.down))
        #expect(pane.state.focus == .profiles)
        #expect(pane.press(.activate))
        #expect(pane.state.page == .profiles)
        #expect(pane.state.focus == .back)
        #expect(pane.press(.escape))
        #expect(pane.state.page == nil)
        #expect(pane.state.focus == .profiles)
        #expect(pane.press(.escape), "Escape closes a pane that isn't open without trouble")
        #expect(!pane.isOpen)
    }

    @Test("The pane takes its own keys from the key monitor, lets the rest through, and follows Option")
    func keyEvents() throws {
        let pane = IconPaneFixture.pane(IconPaneContent())
        #expect(try pane.handle(IconPaneFixture.key(125)) == nil)
        #expect(pane.state.focus == .search)
        let letter = try IconPaneFixture.key(0)
        #expect(pane.handle(letter) === letter)
        let option = try IconPaneFixture.key(58, type: .flagsChanged, modifiers: [.option])
        #expect(pane.handle(option) === option)
        #expect(pane.state.optionDown)
    }
}
