//
//  OffscreenRender.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw

/// A SwiftUI view hosted in a window that is never shown, so tests can lay it
/// out, draw it into a bitmap and wait for its state changes to apply.
@MainActor
final class OffscreenRender<Content: View> {
    let host: NSHostingView<Content>
    private let window: NSWindow

    init(_ view: Content, size: CGSize) {
        host = NSHostingView(rootView: view)
        window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
    }

    /// The view's pixels as they are drawn now.
    func pixels() throws -> Data {
        let bitmap = try drawn()
        let bytes = try #require(bitmap.bitmapData)
        return Data(bytes: bytes, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
    }

    /// The view as drawn now, as a PNG a test can attach for a reviewer to look at.
    func png() throws -> Data {
        try #require(drawn().representation(using: .png, properties: [:]))
    }

    private func drawn() throws -> NSBitmapImageRep {
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    /// Lets SwiftUI apply pending updates until condition holds, or until
    /// timeout passes. Returns whether it held.
    ///
    /// SwiftUI says nothing when it has applied an update, so this checks
    /// between run-loop turns. The default bound is far past any update, so a
    /// busy machine slows a passing test rather than failing it. CI runs several
    /// test processes at once and a passing page test has taken up to a minute
    /// there, so the bound is two minutes.
    @discardableResult
    func settle(within timeout: Duration = .seconds(120), until condition: () -> Bool) async -> Bool {
        await OffscreenAccessibility.switchOn()
        return await poll(within: timeout, until: condition)
    }

    fileprivate func poll(within timeout: Duration, until condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            host.layoutSubtreeIfNeeded()
            if condition() {
                return true
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    /// Draws the view between run-loop turns until its pixels satisfy condition.
    /// Returns those pixels, so the caller needn't draw again, or nil at timeout.
    func pixels(within timeout: Duration = .seconds(120), until condition: (Data) -> Bool) async -> Data? {
        var matched: Data?
        await settle(within: timeout) {
            guard let drawn = try? self.pixels(), condition(drawn) else { return false }
            matched = drawn
            return true
        }
        return matched
    }
}

extension OffscreenAccessibility {
    private static var switchingOn: Task<Void, Never>?

    /// SwiftUI builds no accessibility tree until the process first asks for one, and answers
    /// some run-loop turns later; waiting once on a probe view leaves every later tree ready.
    static func switchOn() async {
        let task = switchingOn ?? Task {
            let probe = OffscreenRender(Text(verbatim: "Ready"), size: CGSize(width: 100, height: 40))
            await probe.poll(within: .seconds(120)) { probe.elements().count > 1 }
        }
        switchingOn = task
        await task.value
    }
}

extension OffscreenRender where Content == AnyView {
    /// A settings page as the settings window shows it, without its title, against appState. macOS reads as having
    /// no shortcuts of its own, so a page draws the same on every Mac and never reads the person's.
    convenience init(settingsPage page: some View, appState: AppState, size: CGSize) {
        self.init(
            AnyView(
                page.environment(appState)
                    .environment(\.settingsPaneTitle, nil)
                    .environment(\.systemShortcuts) { SystemShortcuts() }
                    .frame(width: size.width, height: size.height)
            ),
            size: size
        )
    }
}
