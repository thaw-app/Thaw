//
//  ThawTextSizeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

@MainActor
@Suite("App text size")
struct ThawTextSizeTests {
    private let suites = ScratchSuites(prefix: "ThawTextSizeTests")

    @Test("A stored size reads back, and an unknown one reads as the default")
    func storedSize() throws {
        let defaults = try #require(suites.make())
        #expect(ThawTextSize.stored(in: defaults) == .default)
        defaults.set(ThawTextSize.large.rawValue, forKey: ThawTextSize.defaultsKey)
        #expect(ThawTextSize.stored(in: defaults) == .large)
        defaults.set("huge", forKey: ThawTextSize.defaultsKey)
        #expect(ThawTextSize.stored(in: defaults) == .default)
    }

    /// Settings runs in its own process, which writes the size to the defaults the app reads.
    @Test("A size another process writes reaches a window that is already open")
    func sizeFromAnotherProcess() async throws {
        let (defaults, name) = try suites.makeNamed()
        let text = Text(verbatim: "Hidden items").fixedSize()
        let render = OffscreenRender(text.thawTextSize().defaultAppStorage(defaults), size: CGSize(width: 300, height: 100))
        let width = { render.host.fittingSize.width }
        let defaultWidth = width()

        let writer = Process()
        writer.executableURL = URL(filePath: "/usr/bin/defaults")
        writer.arguments = ["write", name, ThawTextSize.defaultsKey, ThawTextSize.extraLarge.rawValue]
        try writer.run()
        writer.waitUntilExit()
        try #require(writer.terminationStatus == 0)

        let extraLarge = NSHostingView(rootView: text.thawTextSize(.extraLarge)).fittingSize.width
        #expect(extraLarge > defaultWidth)
        #expect(await render.settle(within: .seconds(30)) { width() == extraLarge })
    }

    // MARK: Every hosted window

    /// Files that host SwiftUI without the text size, and why.
    private static let exempt: [String: String] = [
        "Thaw/Panels/NotchPanel/NotchPanel.swift": "a descender is part of the menu bar, which keeps its size",
        "Thaw/Panels/Layout/LayoutBar/LayoutBarItemView.swift": "LayoutBarItemInspector reads the size itself",
        "Thaw/Panels/LeadingBar/LeadingBarManager.swift": "the bar is part of the menu bar, which keeps its size",
        "Thaw/MenuBar/RevealMotion+Live.swift": "the veil over revealed items draws no words",
        "Thaw/Panels/Appearance/MenuBarBeamOverlay.swift": "the beam along the bar draws no words",
    ]

    private static func hostingSources() throws -> [String: String] {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent() // UI
            .deletingLastPathComponent() // ThawTests
            .deletingLastPathComponent() // <root>
        let enumerator = FileManager.default.enumerator(at: root.appending(path: "Thaw"), includingPropertiesForKeys: nil)
        var sources = [String: String]()
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.contains(/(NSHosting(View|Controller)|FirstMouseHostingView)\b|\bWindow\(/) {
                sources[url.path().replacingOccurrences(of: root.path(), with: "")] = text
            }
        }
        return sources
    }

    @Test("Every window and panel Thaw hosts draws at the app's text size")
    func everyHostedRootFollows() throws {
        let sources = try Self.hostingSources()
        #expect(sources.count > 8, "the scan finds the app's windows and panels")
        let missing = sources.filter { !$0.value.contains(".thawTextSize(") && Self.exempt[$0.key] == nil }.keys.sorted()
        #expect(missing.isEmpty, "Hosts SwiftUI without .thawTextSize(): \(missing)")
        let stale = Self.exempt.keys.filter { sources[$0] == nil }
        #expect(stale.isEmpty, "Exempt but no longer hosting SwiftUI: \(stale)")
    }
}
