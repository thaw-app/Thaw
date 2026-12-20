//
//  TextSizeRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// Each text's frame at each size, keyed by its words and how often they came before in reading order.
@MainActor
private struct TextFrames {
    private(set) var frames: [ThawTextSize: [String: CGRect]] = [:]

    mutating func record(_ render: OffscreenRender<some View>, at size: ThawTextSize) {
        var seen = [String: Int]()
        var drawn = [String: CGRect]()
        for element in render.elements() where OffscreenAccessibility.role(of: element) == .staticText {
            guard let words = OffscreenAccessibility.string("accessibilityValue", of: element),
                  let frame = (element.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue,
                  !words.isEmpty, !frame.isEmpty
            else { continue }
            let index = seen[words, default: 0]
            seen[words] = index + 1
            drawn["\(words) #\(index)"] = frame
        }
        frames[size] = drawn
    }

    /// Texts that drew at their own size at small and default, so nothing around them squeezed them yet.
    var unsqueezed: [String] {
        guard let small = frames[.small], let base = frames[.default] else { return [] }
        let shrunk = 0.8 ... 0.98
        return base.keys.filter { key in
            guard let before = small[key], let after = base[key] else { return false }
            return shrunk.contains(before.width / after.width) && shrunk.contains(before.height / after.height)
        }
        .sorted()
    }

    func grows(_ key: String) -> Bool {
        let heights = ThawTextSize.allCases.compactMap { frames[$0]?[key]?.height }
        return heights.count == ThawTextSize.allCases.count && zip(heights, heights.dropFirst()).allSatisfy { $0 < $1 }
    }

    /// At extra large the text grew as wide as its font did, or runs over more than one line of body text, as wrapped text does.
    func fitsAtExtraLarge(_ key: String, bodyLine: CGFloat) -> Bool {
        guard let base = frames[.default]?[key], let large = frames[.extraLarge]?[key] else { return false }
        return large.width / base.width >= 1.2 || large.height >= bodyLine * 1.5
    }
}

@MainActor
@Suite("Text size rendering", .serialized, .scratchDefaults)
struct TextSizeRenderTests {
    private let suites = ScratchSuites(prefix: "TextSizeRenderTests")

    /// The Settings window at its default width, tall enough that no row scrolls out of view.
    private static let settingsWindow = CGSize(width: SettingsWindowMetrics.fullDefault.width, height: 2400)

    private func settings(_ appState: AppState, at size: ThawTextSize, store: UserDefaults) -> some View {
        SettingsView(appState: appState, navigationState: appState.navigationState, generalSettings: appState.settings.general)
            .environment(appState)
            .environment(appState.permissions)
            .thawTextSize(size)
            .defaultAppStorage(store)
            .frame(width: Self.settingsWindow.width, height: Self.settingsWindow.height)
    }

    @Test("At the default size General draws exactly as it does without a text size")
    func defaultDrawsAsBefore() async throws {
        let appState = AppState()
        let page = GeneralSettingsPane(settings: appState.settings.general)
        let plain = OffscreenRender(settingsPage: page, appState: appState, size: CGSize(width: 760, height: 1400))
        let sized = OffscreenRender(settingsPage: page.thawTextSize(.default), appState: appState, size: CGSize(width: 760, height: 1400))
        let before = try #require(await plain.pixels { $0.contains { $0 != 0 } })
        #expect(await sized.pixels { $0 == before } != nil)
    }

    @Test("General's text grows at each size, and none is cut short at extra large in the Settings window")
    func generalPage() async throws {
        let store = try #require(suites.make())
        var frames = TextFrames()
        for size in ThawTextSize.allCases {
            let appState = AppState()
            appState.settings.general.simpleMode = false
            appState.navigationState.settingsNavigationIdentifier = .general
            let render = OffscreenRender(settings(appState, at: size, store: store), size: Self.settingsWindow)
            _ = await render.texts(once: "Text size")
            frames.record(render, at: size)
        }
        let bodyLine = try #require(frames.frames[.extraLarge]?["Text size #0"]).height
        let texts = frames.unsqueezed
        #expect(texts.count >= 20, "\(texts)")
        #expect(texts.filter { !frames.grows($0) }.isEmpty, "texts that don't grow at each size")
        #expect(texts.filter { !frames.fitsAtExtraLarge($0, bodyLine: bodyLine) }.isEmpty, "texts cut short at extra large")
    }

    /// The bar fits the panel at the default size, so a panel that grows at least as much as the bar fits it at every size.
    @Test("The search panel grows at least as much as its shortcut bar does at every size")
    func searchShortcutBar() throws {
        let store = try #require(suites.make())
        let world = LayoutEditorWorld()
        world.seat([LayoutEditorWorld.item("Battery")])
        world.seat([LayoutEditorWorld.item("Clock")], in: .hidden)
        let panel = MenuBarSearchPanel()
        panel.performSetup(with: world.appState, displayInvalidations: PassthroughSubject<Void, Never>())
        panel.model.refresh(from: DisplayedItemInventory.cache(appState: world.appState), sections: world.appState.searchSections)
        panel.model.selectFirstRow()
        try #require(panel.model.selectedResult?.section != nil, "a selected row in a section shows every hint")
        func barWidth(_ size: ThawTextSize) -> CGFloat {
            let bar = MenuBarSearchFooter(panel: panel)
                .environment(world.appState)
                .environment(panel.model)
                .fixedSize()
                .thawTextSize(size)
                .defaultAppStorage(store)
            return NSHostingView(rootView: bar).fittingSize.width
        }
        let widths = ThawTextSize.allCases.map(barWidth)
        #expect(zip(widths, widths.dropFirst()).allSatisfy { $0 < $1 }, "the bar grows with the text: \(widths)")
        let base = barWidth(.default)
        for (size, width) in zip(ThawTextSize.allCases, widths) {
            #expect(width - base <= SearchPanelGeometry.fullSize(size).width - SearchPanelGeometry.fullSize.width, "\(size)")
        }
    }
}
