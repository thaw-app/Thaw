//
//  StaleEntriesToolRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

struct StaleEntriesToolRow: View {
    @Environment(AppState.self) private var appState
    /// How the page reaches the running app from its settings process. Nil in the app, where it acts itself.
    var remote: SettingsRemote?

    /// Nil when the sheet is closed.
    @State private var found: StaleMenuBarEntries.Found?
    @State private var isBusy = false
    @State private var removalError: String?
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.compact) {
            HStack(alignment: .top, spacing: ThawSpacing.gutter) {
                Text("Removed apps in the menu bar list")
                    .annotation(
                        "macOS keeps every app that ever showed a menu bar item in Control Center's app list, even after you delete the app. Find the ones no longer on this Mac and remove those you check. Apple's items and \(Constants.displayName) are never listed. A backup is saved first, then the menu bar restarts.",
                        spacing: ThawSpacing.tight,
                        font: ThawType.footnote,
                        foregroundStyle: ThawInk.supporting
                    )
                Button("Find Removed Apps…") {
                    Task { await find() }
                }
                .buttonStyle(.settingsGlass)
                .disabled(isBusy || found != nil)
            }
            if let statusMessage {
                Text(statusMessage)
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(isPresented: Binding(
            get: { found != nil },
            set: { if !$0, !isBusy { found = nil } }
        )) {
            StaleEntriesSheet(entries: found?.entries ?? [], unsure: found?.unsure ?? [], isRemoving: isBusy, errorMessage: removalError) {
                found = nil
            } onRemove: { checked in
                Task { await remove(checked) }
            }
        }
        .errorAlert("Couldn’t look for removed apps", message: $errorMessage, role: .cancel)
    }

    private func find() async {
        isBusy = true
        removalError = nil
        defer { isBusy = false }
        say(String(localized: "Looking for removed apps…"))
        var entries = StaleMenuBarEntries.Found(entries: [])
        do {
            try await ToolsTasks.perform(.findStaleEntries, appState: appState, remote: remote, report: { event in
                if case let .staleEntries(stale, unsure) = event {
                    entries = StaleMenuBarEntries.Found(entries: stale, unsure: unsure)
                }
            })
        } catch {
            statusMessage = nil
            errorMessage = error.localizedDescription
            return
        }
        guard !entries.entries.isEmpty else {
            say(String(localized: "Every app in the menu bar list is still on this Mac."))
            return
        }
        statusMessage = nil
        found = entries
    }

    private func remove(_ checked: Set<StaleMenuBarEntries.Entry>) async {
        guard !isBusy, !checked.isEmpty else { return }
        isBusy = true
        removalError = nil
        defer { isBusy = false }
        do {
            try await ToolsTasks.perform(.removeStaleEntries(checked), appState: appState, remote: remote, report: { event in
                if case let .message(message) = event {
                    say(message)
                }
            })
        } catch {
            // The sheet stays open with its checks, so the person may try again or cancel.
            removalError = error.localizedDescription
            return
        }
        found = nil
    }

    private func say(_ message: String) {
        statusMessage = message
        AccessibilityAnnouncements.post(message)
    }
}
