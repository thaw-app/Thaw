//
//  LayoutWarningsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("Layout's warning, in Settings and in the Layout window", .serialized, .scratchDefaults)
struct LayoutWarningsTests {
    private static let size = CGSize(width: 560, height: 160)

    /// Holds the state a surface keeps, so a render can write to it.
    @MainActor
    @Observable
    final class Box {
        var state = LayoutWarningState()
    }

    private struct Surface: View {
        @Bindable var box: Box
        let itemManager: MenuBarItemManager
        var capturePause: () -> Duration? = { nil }

        var body: some View {
            Color.clear.modifier(
                LayoutWarningSync(state: $box.state, itemManager: itemManager, runsOutsideApplications: false, capturePause: capturePause)
            )
        }
    }

    @Test("The state picks the warning: what macOS refuses first, then what it leaves off, then missing pictures")
    func stateGivesBanner() {
        var state = LayoutWarningState()
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == nil)
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: false) == .noScreenRecording)
        state.shortfall = BarShortfall(hiddenByMacOS: [.init(name: "Alpha", place: .ordinary)])
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == .hiddenByMacOS)
        state.shortfall.isOutOfRoom = true
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == .outOfRoom)
        #expect(state.banner(hasItemsOutOfReach: true, hasScreenRecording: true) == .outOfReach)
        state.runsOutsideApplications = true
        #expect(state.banner(hasItemsOutOfReach: true, hasScreenRecording: true) == .outsideApplications)
        state.isDeniedBySystem = true
        #expect(state.banner(hasItemsOutOfReach: true, hasScreenRecording: true) == .deniedBySystem)
    }

    @Test(
        "Each warning draws, and no warning draws nothing",
        arguments: [LayoutBanner.deniedBySystem, .outsideApplications, .outOfReach, .outOfRoom, .hiddenByMacOS, .noScreenRecording, .capturePaused]
    )
    func draws(banner: LayoutBanner) throws {
        let appState = AppState()
        let box = Box()
        box.state.shortfall = BarShortfall(isOutOfRoom: true, namesNotDrawn: ["Alpha"], hiddenByMacOS: [.init(name: "Alpha", place: .ordinary)])
        func render(_ banner: LayoutBanner?) -> OffscreenRender<some View> {
            @Bindable var box = box
            return OffscreenRender(
                LayoutWarningView(banner: banner, state: $box.state, itemManager: appState.itemManager)
                    .frame(width: Self.size.width)
                    .environment(appState),
                size: Self.size
            )
        }
        let empty = try render(nil).pixels()
        #expect(try render(banner).pixels() != empty)
    }

    @Test("A capture pause reaches the state in whole minutes, rounded up")
    func surfaceFollowsCapturePause() async {
        let appState = AppState()
        let box = Box()
        let render = OffscreenRender(
            Surface(box: box, itemManager: appState.itemManager, capturePause: { .seconds(61) }).environment(appState),
            size: Self.size
        )
        await render.settle { box.state.capturePauseMinutes != nil }
        #expect(box.state.capturePauseMinutes == 2)
        #expect(box.state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == .capturePaused)
    }

    @Test("In the settings process the pause is the app's, not one of its own")
    func surfaceFollowsTheAppsCapturePause() async throws {
        let appState = AppState()
        let mirror = LayoutStateMirror(appState: appState, showsPane: { _ in true }) { _ in }
        func send(pause minutes: Int?) throws {
            let conditions = LayoutState.Conditions(capturePauseMinutes: minutes)
            try mirror.feature.statuses[LayoutSettingsLink.conditions]?(#require(SettingsLinkPayload.encode(conditions)))
        }
        let box = Box()
        let render = OffscreenRender(
            Surface(box: box, itemManager: appState.itemManager, capturePause: { .seconds(600) }).environment(appState),
            size: Self.size
        )
        try send(pause: 2)
        await render.settle { box.state.capturePauseMinutes != nil }
        #expect(box.state.capturePauseMinutes == 2)
        try send(pause: nil)
        await render.settle { box.state.capturePauseMinutes == nil }
        #expect(box.state.capturePauseMinutes == nil)
    }

    @Test("In the settings process the out-of-reach warning's Relaunch asks the app to relaunch")
    func outOfReachRelaunchAsksTheApp() async throws {
        let appState = AppState()
        let box = Box()
        var sent = [SettingsLinkMessage]()
        let remote = SettingsRemote { sent.append($0) }
        let render = OffscreenRender(
            LayoutWarningView(banner: .outOfReach, state: Bindable(box).state, itemManager: appState.itemManager, remote: remote)
                .frame(width: Self.size.width)
                .environment(appState),
            size: CGSize(width: Self.size.width, height: 400)
        )
        // The pill reads as one button, labelled by its text and its action.
        let pill = { render.elements().first { OffscreenAccessibility.label(of: $0)?.hasSuffix("Relaunch \(Constants.displayName)") == true } }
        await render.settle { pill() != nil }
        OffscreenAccessibility.press(try #require(pill()))
        #expect(sent == [.command(name: ToolsLink.relaunch, payload: Data())])
    }

    @Test("The out-of-reach message speaks of one app or of several")
    func outOfReachMessage() {
        let one = String(localized: LayoutWarningView.outOfReachMessage(for: ["com.example.alpha"]))
        let two = String(localized: LayoutWarningView.outOfReachMessage(for: ["com.example.alpha", "com.example.beta"]))
        #expect(one.contains("com.example.alpha is running"))
        #expect(two.contains("com.example.beta are running"))
    }

    @Test("A surface's watcher fills its state: overflow on the bars' display becomes the out-of-room warning")
    func surfaceFollowsOverflow() async {
        let appState = AppState()
        let display = CGMainDisplayID()
        let item = LayoutEditorWorld.item("Alpha")
        var cache = MenuBarItemCache(displayID: display)
        cache[.visible] = [item]
        appState.itemManager.itemCache = cache
        appState.itemManager.itemsNotShownOnBarTags = [item.tag]
        let box = Box()
        let render = OffscreenRender(Surface(box: box, itemManager: appState.itemManager).environment(appState), size: Self.size)

        appState.nativeOverflowPresence.refresh(displays: [display], now: .now - .seconds(60)) { _ in true }
        await render.settle { box.state.shortfall.isOutOfRoom }
        #expect(box.state.shortfall.namesNotDrawn == [item.displayName])
        #expect(box.state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == .outOfRoom)
    }
}
