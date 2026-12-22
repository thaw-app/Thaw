//
//  SystemSpacingStore+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Subprocess
import System

private extension MenuBarItemSpacingManager {
    /// Runs a command with the given arguments.
    static func runCommand(_ command: String, with arguments: [String]) async throws {
        let terminationStatus: TerminationStatus
        do {
            terminationStatus = try await Subprocess.run(
                .path(FilePath(Constants.menuBarItemSpacingExecutableURL.path)),
                arguments: Arguments([command] + arguments),
                output: .discarded,
                error: .discarded
            ).terminationStatus
        } catch {
            throw MenuBarItemSpacingError(
                kind: .processRun(error),
                command: command,
                arguments: arguments
            )
        }

        guard terminationStatus.isSuccess else {
            let exitStatus = terminationStatus.code
            throw MenuBarItemSpacingError(
                kind: .nonZeroExitStatus(exitStatus),
                command: command,
                arguments: arguments
            )
        }
    }
}

nonisolated extension SystemSpacingStore {
    /// The byHost global domain, written with the defaults command so running apps' preferences see it.
    static let live = SystemSpacingStore(
        read: { key in
            CFPreferencesCopyValue(
                key as CFString,
                kCFPreferencesAnyApplication,
                kCFPreferencesCurrentUser,
                kCFPreferencesCurrentHost
            ) as? Int
        },
        write: { key, value in
            try await MenuBarItemSpacingManager.runCommand(
                "defaults",
                with: ["-currentHost", "write", "-globalDomain", key, "-int", String(value)]
            )
        }
    )
}
