//
//  PunktoPanelSettings.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// What's set once and left: under Settings, so the panel opens on the apps.
extension PunktoPanel {
    var settings: some View {
        VStack(alignment: .leading, spacing: 0) {
            methodRow
            PanelSwitchRow(title: Text("Show hidden apps in a bar below the menu bar"), isOn: Binding(
                get: { model.showsBar },
                set: { model.setShowsBar($0) }
            )) {
                PanelIcon(systemName: "menubar.rectangle", isActive: model.showsBar)
            }
            rehideRow
            iconRow
            if model.iconStyle == .custom {
                PanelActionRow("Choose Another Image…", action: model.chooseIcon)
            }
            PanelSwitchRow(title: Text("Launch at Login"), isOn: Binding(
                get: { model.launchesAtLogin },
                set: { model.setLaunchesAtLogin($0) }
            )) {
                PanelIcon(systemName: "power", isActive: model.launchesAtLogin)
            }
            if PunktoUpdates.isAvailable {
                updatesRow
                PanelActionRow("Check for Updates…", action: checkForUpdates)
            }
            PanelDivider()
            linksRow
            PanelActionRow("Open Shortcuts", action: openShortcuts)
            PanelActionRow("About Punkto", action: about)
        }
    }

    /// The punkto:// links, for other apps and scripts. A click copies one.
    private var linksRow: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.tight) {
            HStack(spacing: ThawSpacing.base) {
                PanelIcon(systemName: "link", isActive: false)
                Text("Links")
            }
            Text("Other apps and scripts can open these. Click one to copy it.")
                .font(.caption)
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, PanelMetrics.textInset)
            HStack(spacing: ThawSpacing.tight) {
                ForEach(PunktoRequest.allCases, id: \.self) { request in
                    PanelLinkChip(request: request)
                }
            }
            .padding(.leading, PanelMetrics.textInset)
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }
}

/// One punkto:// link. A click copies it, and the chip shows a check for a moment.
struct PanelLinkChip: View {
    let request: PunktoRequest
    @State private var copied = false

    private var link: String {
        "punkto://\(request.rawValue)"
    }

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(link, forType: .string)
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                copied = false
            }
        } label: {
            HStack(spacing: 2) {
                if copied {
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                }
                Text(verbatim: request.rawValue)
            }
            .font(.caption.monospaced())
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.quaternary, in: Capsule())
        }
        .buttonStyle(.plain)
        .help(link)
        .accessibilityLabel(Text("Copy \(link)"))
    }
}
