//
//  WidgetsSettingsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
import ThawModuleTestSupport
@testable import WidgetsCore

@MainActor
@Suite("Widgets in Thaw's Settings")
struct WidgetsSettingsTests {
    private let suites = ScratchSuites(prefix: "WidgetsSettingsTests")

    @Test("A choice made in Settings is announced, and the module draws it")
    func choiceReachesTheModule() throws {
        let defaults = try #require(suites.make())
        let publisher = RecordingPublisher()
        let module = StatusIconWidgetController(defaults: defaults, publisher: publisher)
        var announced = 0
        let settings = WidgetsSettings(defaults: defaults) {
            announced += 1
            module.reload()
        }

        settings.controller.setLive(false)
        defaults.set(StatusIconComposition.Center.none.rawValue, forKey: WidgetKeys.center)
        let samples = StatusIconSamples(network: .ethernet, battery: 0.3, wifi: 0.2)
        settings.controller.refresh(with: StatusIconPreviewState(
            composition: StatusIconComposition(center: .none), samples: samples, isLive: false, style: StatusIconStyle()
        ))

        #expect(announced == 1)
        #expect(publisher.published.last?.composition.center == StatusIconComposition.Center.none)
        #expect(publisher.published.last?.samples == samples)
    }

    @Test("Turning the icon off in Settings takes it out of the menu bar")
    func iconTurnedOffInSettings() throws {
        let defaults = try #require(suites.make())
        let publisher = RecordingPublisher()
        let module = StatusIconWidgetController(defaults: defaults, publisher: publisher)
        module.reload()
        let settings = WidgetsSettings(defaults: defaults) { module.reload() }
        #expect(publisher.isShown)

        settings.controller.setShowsInMenuBar(false)
        #expect(!publisher.isShown)
        settings.controller.setShowsInMenuBar(true)
        #expect(publisher.isShown)
    }

    @Test("Settings reads only while its page shows a preview")
    func readsOnlyWhilePreviewed() throws {
        let settings = try WidgetsSettings(defaults: #require(suites.make())) { /* Nothing changes here. */ }
        settings.controller.start()
        #expect(!settings.controller.isSampling)
        settings.controller.isPreviewed = true
        #expect(settings.controller.isSampling)
        settings.controller.isPreviewed = false
        #expect(!settings.controller.isSampling)
    }

    @Test("The page has the module's settings only while the module is on, and only the icon's tab reads for a preview", arguments: WidgetsTab.allCases)
    func pageFollowsTheSwitch(tab: WidgetsTab) async throws {
        let settings = try WidgetsSettings(defaults: #require(suites.make())) { /* Nothing changes here. */ }
        let frame = CGRect(x: 0, y: 0, width: 720, height: 600)
        func page(isOn: Bool) -> some View {
            WidgetsSettingsPage(settings, isOn: isOn, tab: tab) { Text(verbatim: "Switch") }
        }
        let host = NSHostingView(rootView: page(isOn: false))
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        func settles(_ condition: (CGFloat) -> Bool) async throws -> Bool {
            for _ in 0 ..< 300 {
                host.layoutSubtreeIfNeeded()
                if let height = Self.scrollView(in: host)?.documentView?.frame.height, height > 0, condition(height) { return true }
                try await Task.sleep(for: .milliseconds(10))
            }
            return false
        }

        #expect(try await settles { $0 <= frame.height })
        let switchOnly = Self.scrollView(in: host)?.documentView?.frame.height ?? 0
        #expect(!settings.controller.isSampling)
        host.rootView = page(isOn: true)
        #expect(try await settles { $0 > switchOnly + 200 })
        #expect(settings.controller.isSampling == (tab == .icon))
        host.rootView = page(isOn: false)
        #expect(try await settles { _ in !settings.controller.isSampling })
    }

    @Test("A link goes nowhere when that copy of Thaw doesn't run")
    func linkNeedsTheHost() throws {
        #expect(try !HostLink.open(#require(HostLink.widgetsSettings), in: "com.example.not-running", activates: true))
    }

    private static func scrollView(in view: NSView) -> NSScrollView? {
        view as? NSScrollView ?? view.subviews.lazy.compactMap(scrollView(in:)).first
    }
}
