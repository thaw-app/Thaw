//
//  SettingsTestSupport.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw

/// What the settings process sent, as the app would receive it.
@MainActor
final class SettingsLinkOutbox {
    private(set) var messages = [SettingsLinkMessage]()
    private(set) lazy var remote = SettingsRemote { [weak self] in self?.messages.append($0) }

    /// The payloads of the commands sent under this name, decoded, in the order they were sent.
    func commands<Payload: Decodable>(_ name: String, as _: Payload.Type = Payload.self) -> [Payload] {
        messages.compactMap { message in
            guard case .command(name, let payload) = message else { return nil }
            return SettingsLinkPayload.decode(Payload.self, from: payload)
        }
    }
}

/// A value as the settings link carries it.
func linkPayload(_ value: some Encodable) throws -> Data {
    try #require(SettingsLinkPayload.encode(value))
}

/// Runs body with a scratch suite and profiles folder for a settings preview, removed after it.
@MainActor
func withPreviewScratch(_ body: (_ suite: String, _ profiles: URL) async throws -> Void) async rethrows {
    let suite = ScratchDefaults.name("settings-previews")
    let profiles = FileManager.default.temporaryDirectory
        .appending(path: "ThawTestProfiles/\(UUID().uuidString)", directoryHint: .isDirectory)
    defer {
        ScratchDefaults.remove(suite)
        try? FileManager.default.removeItem(at: profiles)
    }
    try await body(suite, profiles)
}

/// Runs body, which must not suspend, and puts the settings link back after it.
@MainActor
func withPreviewLink<T>(_ body: () -> T) -> T {
    let previous = SettingsRemote.current
    defer { SettingsRemote.current = previous }
    return body()
}

extension DisplaySettingsManager {
    /// A manager that starts from these saved configurations, none by default, so the system's
    /// own spacing value never seeds anything.
    static func saved(configurations: [String: DisplayThawBarConfiguration] = [:]) throws -> DisplaySettingsManager {
        try Defaults.set(JSONEncoder().encode(configurations), forKey: .displayThawBarConfigurations)
        return DisplaySettingsManager()
    }
}

extension SettingsProcessHost {
    /// A host that runs these features and nothing else in the app, with the two pipes for its settings process.
    static func piped(
        features: [SettingsAppFeature],
        toChild: Pipe,
        fromChild: Pipe,
        onLaunch: @escaping @MainActor (_ onEnd: @escaping @Sendable (Int32) -> Void) -> Void = { _ in }
    ) -> SettingsProcessHost {
        SettingsProcessHost(
            app: AppSide(
                reloadSettings: {},
                openInApp: { _ in },
                pageChanged: { _ in },
                checkForUpdates: {},
                quit: {},
                updatesState: { .updatesState(canCheck: false, lastCheck: nil) },
                features: features
            ),
            isEnabled: { true },
            launch: { _, onEnd in
                onLaunch(onEnd)
                return Child(
                    processIdentifier: -1,
                    isRunning: { true },
                    fromChild: fromChild.fileHandleForReading,
                    toChild: toChild.fileHandleForWriting
                )
            }
        )
    }
}

extension SettingsProcessSession.ProcessSide {
    /// A settings process that runs these features and nothing else.
    static func idle(features: [SettingsChildFeature]) -> Self {
        Self(reloadSettings: {}, showSettings: {}, updatesStateChanged: { _, _ in }, terminate: {}, features: features)
    }
}

extension MenuBarItem {
    /// An on-screen item of a made-up app, placed at x, whose window ID follows from x.
    static func fixture(_ title: String, x: CGFloat) -> MenuBarItem {
        ItemsFixture.item(title, x: x, windowID: UInt32(x) + 1)
    }
}

extension MenuBarItemGlyphCapture {
    /// A capture of the given pixel size, filled black inside inset, or left transparent.
    static func sample(
        width: Int,
        height: Int = 16,
        inset: Int = 0,
        filled: Bool = true,
        scale: CGFloat = 1
    ) throws -> MenuBarItemGlyphCapture {
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if filled {
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fill(CGRect(x: inset, y: inset, width: width - 2 * inset, height: height - 2 * inset))
        }
        return try MenuBarItemGlyphCapture(cgImage: #require(context.makeImage()), scale: scale)
    }
}
