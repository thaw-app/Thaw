//
//  LookNeedsWindowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import Testing
@testable import Thaw

@Suite("A look that needs a window at the menu bar")
struct LookNeedsWindowTests {
    private static let key = "showsOnlyWhenWindowTouches"

    @Test("The choice survives encoding", arguments: [true, false])
    func roundTrip(isOn: Bool) throws {
        var configuration = MenuBarAppearanceConfigurationV2.defaultConfiguration
        configuration.showsOnlyWhenWindowTouches = isOn
        let data = try JSONEncoder().encode(configuration)
        #expect(try JSONDecoder().decode(MenuBarAppearanceConfigurationV2.self, from: data) == configuration)
    }

    @Test("A look saved before the option existed loads with it off and the rest unchanged")
    func olderLook() throws {
        var configuration = MenuBarAppearanceConfigurationV2.defaultConfiguration
        configuration.shapeKind = .split
        configuration.leftMargin = 12
        let data = try JSONEncoder().encode(configuration)
        var stored = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(stored.removeValue(forKey: Self.key) != nil)
        let older = try JSONSerialization.data(withJSONObject: stored)
        #expect(try JSONDecoder().decode(MenuBarAppearanceConfigurationV2.self, from: older) == configuration)
    }

    @Test("Older looks saved per Space load with the option off")
    func olderSpaceLooks() throws {
        let decoded = try JSONDecoder().decode([String: MenuBarAppearanceConfigurationV2].self, from: Data(#"{"space": {"isDynamic": true}}"#.utf8))
        #expect(decoded["space"]?.isDynamic == true)
        #expect(decoded["space"]?.showsOnlyWhenWindowTouches == false)
    }

    @MainActor
    @Test("Without a fade, or with Reduce Motion, a window's opacity changes at once")
    func immediateOpacity() {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        var completions = 0
        window.setLookShown(false, fading: false) { completions += 1 }
        #expect(window.alphaValue == 0)
        window.setLookShown(true, fading: true, reduceMotion: true) { completions += 1 }
        #expect(window.alphaValue == 1)
        #expect(completions == 2)
    }

    @MainActor
    @Test("A fade reaches its opacity, and a change without one ends it")
    func fadedOpacity() async {
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        await withCheckedContinuation { done in
            window.setLookShown(false, fading: true, reduceMotion: false) { done.resume() }
            #expect(window.alphaValue > 0)
        }
        #expect(window.alphaValue == 0)
        await withCheckedContinuation { done in
            window.setLookShown(true, fading: true, reduceMotion: false) { done.resume() }
            window.setLookShown(false, fading: false)
        }
        #expect(window.alphaValue == 0)
    }

    @MainActor
    @Test("Without the option a display shows its whole look and no window is read")
    func managerVisibility() {
        let manager = MenuBarAppearanceManager()
        #expect(manager.lookVisibility(on: 1) == .full)
        manager.followWindowContactIfNeeded()
        #expect(manager.windowContact.touches.isEmpty)
    }
}
