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
    var name: String
    var version: String
    var build: String
    var macOS: String
    var hidingMethod: PunktoHidingMethod
    var hidingFailed: Bool
    var hiddenCount: Int
    var showsBar: Bool
    var usesOrderEngine: Bool
    var accessibilityGranted: Bool

    static func read(
        info: [String: Any],
        defaults: UserDefaults,
        accessibilityGranted: Bool,
        macOS: String = ProcessInfo.processInfo.operatingSystemVersionString
    ) -> PunktoAboutDetails {
        PunktoAboutDetails(
            name: info["CFBundleDisplayName"] as? String ?? "Punkto",
            version: info["CFBundleShortVersionString"] as? String ?? "?",
            build: info["CFBundleVersion"] as? String ?? "?",
            macOS: macOS,
            hidingMethod: PunktoSettings.hidingMethod(in: defaults),
            hidingFailed: PunktoSettings.hidingFailed(in: defaults),
            hiddenCount: PunktoSettings.hidden(in: defaults).count,
            showsBar: PunktoSettings.showsBar(in: defaults),
            usesOrderEngine: PunktoSettings.usesOrderEngine(in: defaults),
            accessibilityGranted: accessibilityGranted
        )
    }

    var text: String {
        let method = hidingMethod == .full ? "Full" : "Native"
        return """
        \(name) \(version) (\(build))
        macOS: \(macOS)
        Hiding method: \(method)\(hidingFailed ? ", last hide failed" : "")
        Hidden apps: \(hiddenCount)
        Punkto Bar: \(showsBar ? "on" : "off")
        Order engine: \(usesOrderEngine ? "on" : "off")
        Accessibility: \(accessibilityGranted ? "granted" : "not granted")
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

    static func save(
        to url: URL,
        details: String,
        subsystem: String,
        executable: URL = URL(fileURLWithPath: "/usr/bin/log")
    ) async throws {
        try Data((details + "\n\n").utf8).write(to: url)
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        try output.seekToEnd()
        let errors = Pipe()
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments(subsystem: subsystem)
        process.standardOutput = output
        process.standardError = errors
        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        guard status == 0 else {
            let said = String(bytes: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let message = said.trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failed(reason: message.isEmpty ? "log exited with status \(status)." : message)
        }
    }
}
