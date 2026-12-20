//
//  SettingsBackupRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI
import UniformTypeIdentifiers

/// Export and Import on the Troubleshooting page: the file each one chooses, what Import asks first and what each says.
@MainActor
@Observable
final class SettingsBackupFlow {
    /// The panels that choose a file. Tests supply their own, so none opens.
    struct FileChoosers {
        var save: @MainActor (_ suggestedName: String) -> URL? = { suggestedName in
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.propertyList]
            panel.nameFieldStringValue = suggestedName
            panel.canCreateDirectories = true
            return panel.runModal() == .OK ? panel.url : nil
        }

        var open: @MainActor () -> URL? = {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.propertyList]
            panel.allowsMultipleSelection = false
            panel.canChooseDirectories = false
            return panel.runModal() == .OK ? panel.url : nil
        }
    }

    /// An export that was read and checked, waiting for the person to confirm the import.
    struct PendingImport: Identifiable {
        var file: URL
        var appVersion: String
        var exported: Date

        var id: URL {
            file
        }
    }

    var pendingImport: PendingImport?
    var errorMessage: String?
    private(set) var errorTitle: LocalizedStringResource = "Couldn’t export settings"
    private(set) var status: String?
    private(set) var isImporting = false

    @ObservationIgnored private let choosers: FileChoosers
    @ObservationIgnored private let place: SettingsBackup.Place

    init(choosers: FileChoosers = FileChoosers(), place: SettingsBackup.Place = .live) {
        self.choosers = choosers
        self.place = place
    }

    func export(now: Date = .now) {
        guard let file = choosers.save(SettingsBackup.suggestedFileName(now: now)) else { return }
        do {
            try SettingsBackup.capture(from: place, now: now).encoded().write(to: file, options: .atomic)
            say(String(localized: "Saved as \(file.lastPathComponent).", comment: "After Export Settings: the name of the file it wrote."))
        } catch {
            fail("Couldn’t export settings", error)
        }
    }

    /// Reads the chosen file here, so a file Thaw can't import is refused before anything is asked.
    func chooseImport() {
        guard let file = choosers.open() else { return }
        do {
            let backup = try SettingsBackup.read(from: file)
            pendingImport = PendingImport(file: file, appVersion: backup.appVersion, exported: backup.exported)
        } catch {
            fail("Couldn’t import settings", error)
        }
    }

    /// Has the running app import the file and relaunch. run is ToolsTasks.perform, which reaches the app.
    func confirmImport(
        _ pending: PendingImport,
        run: @MainActor (ToolsTask, (ToolsTaskEvent) -> Void) async throws -> Void
    ) async {
        pendingImport = nil
        isImporting = true
        defer { isImporting = false }
        do {
            try await run(.importSettings(pending.file)) { event in
                if case let .message(text) = event {
                    say(text)
                }
            }
        } catch {
            fail("Couldn’t import settings", error)
        }
    }

    private func say(_ message: String) {
        status = message
        AccessibilityAnnouncements.post(message)
    }

    private func fail(_ title: LocalizedStringResource, _ error: any Error) {
        errorTitle = title
        errorMessage = error.localizedDescription
    }
}

/// The Reset section's row for a file with every setting and profile, and the way back to one.
struct SettingsBackupRow: View {
    @Environment(AppState.self) private var appState
    /// How the row reaches the running app from its settings process. Nil in the app, where it acts itself.
    var remote = SettingsRemote.current
    @State private var flow = SettingsBackupFlow()

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.compact) {
            HStack(alignment: .top, spacing: ThawSpacing.gutter) {
                Text("Settings and profiles")
                    .annotation(
                        LocalizedStringResource(
                            "Export saves them to a file. Import replaces them with ones you exported, and \(Constants.displayName) relaunches.",
                            comment: "Under Settings and profiles in Troubleshooting. The argument is the app's name."
                        ),
                        spacing: ThawSpacing.tight,
                        font: ThawType.footnote,
                        foregroundStyle: ThawInk.supporting
                    )
                ThawActionGroup {
                    Button("Export…") { flow.export() }
                        .accessibilityLabel("Export Settings")
                    Button("Import…") { flow.chooseImport() }
                        .accessibilityLabel("Import Settings")
                }
                .buttonStyle(.thawGrouped)
            }
            if let status = flow.status {
                Text(status)
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .disabled(flow.isImporting)
        .confirmationDialog("Import settings?", item: $flow.pendingImport, titleVisibility: .visible) { pending in
            Button("Import", role: .destructive) {
                Task {
                    await flow.confirmImport(pending) { task, report in
                        try await ToolsTasks.perform(task, appState: appState, remote: remote, report: report)
                    }
                }
            }
            Button("Cancel", role: .cancel) { /* The dialog dismisses itself; cancelling needs no other work. */ }
        } message: { pending in
            Text(
                "Your settings and saved profiles are replaced with the ones in this file, exported from \(Constants.displayName) \(pending.appVersion) on \(pending.exported.formatted(date: .long, time: .omitted)). To keep the current ones, export them first. \(Constants.displayName) relaunches afterward.",
                comment: "Asked before Import Settings: the app's name, the version that exported the file, the day it was exported, then the app's name again."
            )
        }
        .errorAlert(flow.errorTitle, message: $flow.errorMessage, role: .cancel)
    }
}
