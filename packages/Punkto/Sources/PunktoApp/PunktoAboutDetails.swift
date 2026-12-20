//
//  PunktoAboutDetails.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation

/// What a bug report about Punkto asks for. The About process has no model, so it reads the settings.
nonisolated struct PunktoAboutDetails: Equatable {
    /// The window and its reports share the same build information.
    nonisolated struct Version: Equatable {
        let name: String
        let version: String
        let build: String
        let thawVersion: String
        let commit: String

        init(info: [String: Any]) {
            name = info["CFBundleDisplayName"] as? String ?? "Punkto"
            version = info["CFBundleShortVersionString"] as? String ?? "?"
            build = info["CFBundleVersion"] as? String ?? "?"
            thawVersion = info["ThawVersion"] as? String ?? "?"
            commit = info["GitCommitSHA"] as? String ?? "?"
        }
    }

    nonisolated enum Accessibility: String {
        case granted
        case limited
        case missing = "not granted"
    }

    nonisolated struct Access: Equatable {
        let accessibility: Accessibility
        let menuBarLayout: Bool
        let controlCenterAppList: Bool

        /// Resolving a bookmark and reading its file can block.
        @concurrent
        static func read(
            accessibility: Accessibility,
            menuBarLayout: @Sendable () -> Bool,
            controlCenterAppList: @Sendable () -> Bool
        ) async -> Self {
            Self(accessibility: accessibility, menuBarLayout: menuBarLayout(), controlCenterAppList: controlCenterAppList())
        }
    }

    let versionInfo: Version
    var macOS: String
    var hidingMethod: PunktoHidingMethod
    var hidingFailed: Bool
    var hiddenCount: Int
    var showsBar: Bool
    var usesOrderEngine: Bool
    var thawIsRunning: Bool
    var access: Access

    static func read(
        versionInfo: Version,
        defaults: UserDefaults,
        thawIsRunning: Bool,
        access: Access,
        macOS: String = ProcessInfo.processInfo.operatingSystemVersionString
    ) -> PunktoAboutDetails {
        PunktoAboutDetails(
            versionInfo: versionInfo,
            macOS: macOS,
            hidingMethod: PunktoSettings.hidingMethod(in: defaults),
            hidingFailed: PunktoSettings.hidingFailed(in: defaults),
            hiddenCount: PunktoSettings.hidden(in: defaults).count,
            showsBar: PunktoSettings.showsBar(in: defaults),
            usesOrderEngine: PunktoSettings.usesOrderEngine(in: defaults),
            thawIsRunning: thawIsRunning,
            access: access
        )
    }

    var text: String {
        let method = hidingMethod == .full ? "Full" : "Native"
        return """
        \(versionInfo.name) \(versionInfo.version) (\(versionInfo.build))
        Thaw: \(versionInfo.thawVersion)
        Commit: \(versionInfo.commit)
        macOS: \(macOS)
        Hiding method: \(method)\(hidingFailed ? ", last hide failed" : "")
        Hidden apps: \(hiddenCount)
        Punkto Bar: \(showsBar ? "on" : "off")
        Order engine: \(usesOrderEngine ? "on" : "off")
        Thaw running: \(thawIsRunning ? "yes" : "no")
        Accessibility: \(access.accessibility.rawValue)
        Menu Bar Layout: \(access.menuBarLayout ? "granted" : "not granted")
        Control Center app list: \(access.controlCenterAppList ? "granted" : "not granted")
        """
    }
}

/// Saves the last hour of Punkto's system log, after the details, as one file to attach to a report.
nonisolated enum PunktoLogs {
    struct Failed: LocalizedError {
        var reason: String
        var errorDescription: String? { reason }
    }

    static func arguments(subsystem: String) -> [String] {
        ["show", "--last", "1h", "--info", "--style", "compact", "--predicate", "subsystem == \"\(subsystem)\""]
    }

    static func fileName(at date: Date) -> String {
        "Punkto Logs \(date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())).txt"
    }

    static func save(to url: URL, details: String, subsystem: String) async throws {
        try await save(to: url, details: details, running: URL(fileURLWithPath: "/usr/bin/log"), arguments: arguments(subsystem: subsystem))
    }

    /// Writes the details and what the command prints to a file beside `url`, and moves it into place
    /// only once the command succeeds, so a failure leaves a file the user chose to replace as it was.
    @concurrent
    static func save(to url: URL, details: String, running executable: URL, arguments: [String]) async throws {
        let files = FileManager.default
        let scratch = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? files.removeItem(at: scratch) }
        let draft = scratch.appendingPathComponent(url.lastPathComponent)
        // A file, not a pipe: a pipe that fills up before anyone reads it stops the command.
        let errorsURL = scratch.appendingPathComponent("errors.txt")
        try Data((details + "\n\n").utf8).write(to: draft)
        try Data().write(to: errorsURL)
        let status = try await run(executable, arguments: arguments, output: draft, errors: errorsURL)
        guard status == 0 else {
            let said = (try? String(contentsOf: errorsURL, encoding: .utf8)) ?? ""
            let message = said.trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failed(reason: message.isEmpty ? "\(executable.lastPathComponent) exited with status \(status)." : message)
        }
        if files.fileExists(atPath: url.path) {
            _ = try files.replaceItemAt(url, withItemAt: draft)
        } else {
            try files.moveItem(at: draft, to: url)
        }
    }

    /// Runs the command with its output added to the end of `output` and its errors in `errors`.
    private static func run(_ executable: URL, arguments: [String], output: URL, errors: URL) async throws -> Int32 {
        let outputHandle = try FileHandle(forWritingTo: output)
        defer { try? outputHandle.close() }
        try outputHandle.seekToEnd()
        let errorsHandle = try FileHandle(forWritingTo: errors)
        defer { try? errorsHandle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = outputHandle
        process.standardError = errorsHandle
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}
