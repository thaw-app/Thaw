//
//  PunktoAboutDetailsTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
@testable import PunktoApp
import Testing

struct PunktoAboutDetailsTests {
    @Test
    func `the details read Punkto's settings into one line per fact`() throws {
        let suite = "org.thaw.punkto.tests.\(UUID().uuidString)"
        let settings = try #require(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        settings.set(["com.example.a", "com.example.b"], forKey: PunktoSettings.hiddenKey)
        settings.set(PunktoHidingMethod.native.rawValue, forKey: PunktoSettings.hidingMethodKey)
        settings.set(true, forKey: PunktoSettings.hidingFailedKey)
        settings.set(true, forKey: PunktoSettings.showsBarKey)
        let info: [String: Any] = [
            "CFBundleDisplayName": "Punkto", "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
            "ThawVersion": "3.0.0", "GitCommitSHA": "b7a2ecf",
        ]

        let details = PunktoAboutDetails.read(
            versionInfo: .init(info: info),
            defaults: settings,
            thawIsRunning: true,
            access: .init(accessibility: .limited, menuBarLayout: true, controlCenterAppList: false),
            macOS: "Version 27.3"
        )

        #expect(details.text == """
        Punkto 0.1.0 (1)
        Thaw: 3.0.0
        Commit: b7a2ecf
        macOS: Version 27.3
        Hiding method: Native, last hide failed
        Hidden apps: 2
        Punkto Bar: on
        Order engine: off
        Thaw running: yes
        Accessibility: limited
        Menu Bar Layout: granted
        Control Center app list: not granted
        """)
    }

    @Test
    func `a fresh install reads as the default method with nothing hidden`() throws {
        let suite = "org.thaw.punkto.tests.\(UUID().uuidString)"
        let settings = try #require(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        let details = PunktoAboutDetails.read(
            versionInfo: .init(info: [:]),
            defaults: settings,
            thawIsRunning: false,
            access: .init(accessibility: .granted, menuBarLayout: false, controlCenterAppList: true),
            macOS: "x"
        )

        #expect(details.hidingMethod == (PunktoHidingMethod.isFullAvailable ? .full : .native))
        #expect(details.hiddenCount == 0)
        #expect(details.text.hasPrefix("Punkto ? (?)"))
        #expect(details.text.hasSuffix("""
        Thaw running: no
        Accessibility: granted
        Menu Bar Layout: not granted
        Control Center app list: granted
        """))
    }

    @Test
    func `missing Accessibility is distinct from a limited grant`() throws {
        let suite = "org.thaw.punkto.tests.\(UUID().uuidString)"
        let settings = try #require(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        let details = PunktoAboutDetails.read(
            versionInfo: .init(info: [:]),
            defaults: settings,
            thawIsRunning: false,
            access: .init(accessibility: .missing, menuBarLayout: false, controlCenterAppList: false)
        )
        #expect(details.text.contains("Accessibility: not granted\n"))
    }

    @Test
    @MainActor
    func `both file probes run off the main thread for each report`() async {
        for granted in [false, true] {
            let access = await PunktoAboutDetails.Access.read(
                accessibility: .limited,
                menuBarLayout: {
                    #expect(!Thread.isMainThread)
                    return granted
                },
                controlCenterAppList: {
                    #expect(!Thread.isMainThread)
                    return !granted
                }
            )
            #expect(access == .init(accessibility: .limited, menuBarLayout: granted, controlCenterAppList: !granted))
        }
    }

    @Test
    @MainActor
    func `copy keeps the clipboard intact while reading and respects a later copy`() async {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("original", forType: .string)

        let superseded = await PunktoAbout.copy(to: pasteboard, ifUnchangedSince: pasteboard.changeCount) {
            #expect(pasteboard.string(forType: .string) == "original")
            pasteboard.clearContents()
            pasteboard.setString("newer", forType: .string)
            return "stale report"
        }
        #expect(!superseded)
        #expect(pasteboard.string(forType: .string) == "newer")

        let copied = await PunktoAbout.copy(to: pasteboard, ifUnchangedSince: pasteboard.changeCount) { "report" }
        #expect(copied)
        #expect(pasteboard.string(forType: .string) == "report")
    }

    @Test
    func `the log is read for Punkto's own subsystem only`() {
        #expect(PunktoLogs.arguments(subsystem: "org.thaw.punkto").suffix(2) == ["--predicate", "subsystem == \"org.thaw.punkto\""])
    }

    /// A file the user chose that already holds an earlier save.
    private func earlierSave() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("punkto-logs-\(UUID().uuidString).txt")
        try Data("earlier".utf8).write(to: url)
        return url
    }

    /// Saves with a shell script standing in for `log`.
    private func save(to url: URL, logging script: String) async throws {
        try await PunktoLogs.save(to: url, details: "Punkto 0.1.0 (1)", running: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", script])
    }

    @Test
    func `a saved file replaces the chosen one with the details, then the log`() async throws {
        let url = try earlierSave()
        defer { try? FileManager.default.removeItem(at: url) }

        try await save(to: url, logging: "echo log line")

        #expect(try String(contentsOf: url, encoding: .utf8) == "Punkto 0.1.0 (1)\n\nlog line\n")
    }

    @Test
    func `a log that fails throws what it said and leaves the chosen file as it was`() async throws {
        let url = try earlierSave()
        defer { try? FileManager.default.removeItem(at: url) }

        let error = await #expect(throws: PunktoLogs.Failed.self) {
            try await save(to: url, logging: "echo no access >&2; exit 1")
        }

        #expect(error?.reason == "no access")
        #expect(try String(contentsOf: url, encoding: .utf8) == "earlier")
    }

    @Test(.timeLimit(.minutes(1)))
    func `a log that says more than a pipe holds still ends, and leaves no file behind`() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("punkto-logs-\(UUID().uuidString).txt")

        await #expect(throws: PunktoLogs.Failed.self) {
            try await save(to: url, logging: "yes no | head -c 200000 >&2; exit 1")
        }

        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
