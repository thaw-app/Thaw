//
//  OtherAppsSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI
import UniformTypeIdentifiers

/// The apps allowed to change settings with thaw:// links. It sits on
/// Privacy because each entry is a grant, like a permission.
struct OtherAppsSection: View {
    @Bindable var settings: PrivacySettings
    @State private var isChoosingApp = false
    @State private var selectedApps = Set<PrivacySettings.WhitelistedApp.ID>()
    @State private var isShowingAddError = false
    @State private var addErrorMessage = ""

    var body: some View {
        ThawSection("Apps that change settings") {
            Toggle(isOn: $settings.isSettingsURIEnabled) {
                ThawRowLabel(
                    "Let apps change settings",
                    detail: "Apps you approve can change \(Constants.displayName) with thaw:// links. Each new app asks you once."
                )
            }

            if settings.isSettingsURIEnabled {
                // A table with add and remove under it, as Login Items lists the apps it allows.
                VStack(alignment: .leading, spacing: ThawSpacing.tight) {
                    Table(settings.whitelistedApps, selection: $selectedApps) {
                        TableColumn("App") { app in
                            appName(app)
                        }
                        TableColumn("Bundle ID") { app in
                            Text(verbatim: app.bundleId)
                                .foregroundStyle(ThawInk.supporting)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    .tableStyle(.bordered(alternatesRowBackgrounds: true))
                    .frame(height: Self.tableHeight(rows: settings.whitelistedApps.count))
                    .contextMenu(forSelectionType: PrivacySettings.WhitelistedApp.ID.self) { ids in
                        if !ids.isEmpty {
                            Button("Remove", role: .destructive) { remove(ids) }
                        }
                    }

                    ControlGroup {
                        Button("Choose App…", systemImage: "plus") { isChoosingApp = true }
                        Button("Remove", systemImage: "minus") { remove(selectedApps) }
                            .disabled(selectedApps.isEmpty)
                    }
                    .labelStyle(.iconOnly)
                    .fixedSize()
                }

                #if DEBUG
                    Button("Add \(Constants.displayName) (Test)") {
                        settings.addCurrentApp()
                    }
                    .buttonStyle(.settingsGlass)
                #endif

                if isShowingAddError {
                    Text(addErrorMessage)
                        .font(ThawType.caption)
                        .foregroundStyle(Color.warning)
                }
            }
        }
        .thawAnimation(ThawMotion.settle, value: settings.isSettingsURIEnabled)
        .thawAnimation(ThawMotion.settle, value: settings.whitelistedApps.map(\.id))
        .settingsSearchAnchor("privacy.otherApps")
        .fileImporter(isPresented: $isChoosingApp, allowedContentTypes: [.application]) { result in
            addChosenApp(result)
        }
    }

    private func appName(_ app: PrivacySettings.WhitelistedApp) -> some View {
        HStack(spacing: ThawSpacing.compact) {
            Group {
                if let icon = app.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "app")
                        .foregroundStyle(ThawInk.supporting)
                }
            }
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
            Text(app.displayName)
                .lineLimit(1)
        }
    }

    private func remove(_ ids: Set<PrivacySettings.WhitelistedApp.ID>) {
        for app in settings.whitelistedApps where ids.contains(app.id) {
            settings.removeFromWhitelist(bundleId: app.bundleId)
        }
        selectedApps.subtract(ids)
    }

    /// A header and System Settings' 24 pt rows, three rows tall at least so the table reads as a list.
    static func tableHeight(rows: Int) -> CGFloat {
        28 + 24 * CGFloat(min(max(rows, 3), 8)) + 2
    }

    private func addChosenApp(_ result: Result<URL, Error>) {
        guard let url = try? result.get() else {
            showError("The app could not be selected. Try again.")
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let bundleID = Bundle(url: url)?.bundleIdentifier
        switch PrivacySettings.choice(forBundleID: bundleID, allowed: settings.whitelistedApps.map(\.bundleId)) {
        case let .add(bundleID):
            guard settings.addToWhitelist(appAt: url, bundleID: bundleID) else {
                showError("“\(FileManager.default.displayName(atPath: url.path))” has no valid code signature, so Thaw can't tell it apart from another app.")
                return
            }
            isShowingAddError = false
        case .alreadyAllowed:
            showError("“\(FileManager.default.displayName(atPath: url.path))” is already allowed.")
        case .noBundleID:
            showError("Choose an application with a bundle identifier.")
        }
    }

    private func showError(_ message: String) {
        addErrorMessage = message
        isShowingAddError = true
    }
}
