//
//  PunktoAboutDetailsTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoApp
import Testing

struct PunktoAboutDetailsTests {
    private func defaults() throws -> UserDefaults {
        let suite = "PunktoAboutDetailsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test
    func `the details read Punkto's settings into one line per fact`() throws {
        let settings = try defaults()
        settings.set(["com.example.a", "com.example.b"], forKey: PunktoSettings.hiddenKey)
        settings.set(PunktoHidingMethod.native.rawValue, forKey: PunktoSettings.hidingMethodKey)
        settings.set(true, forKey: PunktoSettings.hidingFailedKey)
        settings.set(true, forKey: PunktoSettings.showsBarKey)
        let info: [String: Any] = ["CFBundleDisplayName": "Punkto", "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1"]

        let details = PunktoAboutDetails.read(info: info, defaults: settings, accessibilityGranted: false, macOS: "Version 27.3")

        #expect(details.text == """
        Punkto 0.1.0 (1)
        macOS: Version 27.3
        Hiding method: Native, last hide failed
        Hidden apps: 2
        Punkto Bar: on
        Order engine: off
        Accessibility: not granted
        """)
    }

    @Test
    func `a fresh install reads as Full with nothing hidden`() throws {
        let details = PunktoAboutDetails.read(info: [:], defaults: try defaults(), accessibilityGranted: true, macOS: "x")

        #expect(details.hidingMethod == .full)
        #expect(details.hiddenCount == 0)
        #expect(details.text.hasPrefix("Punkto ? (?)"))
    }

    @Test
    func `the log is read for Punkto's own subsystem only`() {
        #expect(PunktoLogs.arguments(subsystem: "org.thaw.punkto").suffix(2) == ["--predicate", "subsystem == \"org.thaw.punkto\""])
    }

    @Test
    func `a saved file starts with the details and continues with the log`() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("punkto-logs-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }

        try await PunktoLogs.save(to: url, details: "Punkto 0.1.0 (1)", subsystem: "org.thaw.punkto", executable: URL(fileURLWithPath: "/bin/echo"))

        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.hasPrefix("Punkto 0.1.0 (1)\n\nshow --last 1h"))
    }

    @Test
    func `a log that fails throws what it said`() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("punkto-logs-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }

        await #expect(throws: PunktoLogs.Failed.self) {
            try await PunktoLogs.save(to: url, details: "x", subsystem: "s", executable: URL(fileURLWithPath: "/usr/bin/false"))
        }
    }
}
