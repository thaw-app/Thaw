//
//  PunktoPanelSettings.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The sections behind the panel's footer tabs. One is open at a time, so the panel stays short.
nonisolated enum PunktoPanelSection: String, CaseIterable, Equatable {
    case settings
    case privacy
    case automation
    case about

    /// The section open after a click on `tab`: that one, or none when it was already open.
    static func opening(_ tab: PunktoPanelSection, from open: PunktoPanelSection?) -> PunktoPanelSection? {
        tab == open ? nil : tab
    }
}

extension PunktoPanel {
    /// The tabs, then Quit at the end.
    var footer: some View {
        HStack(spacing: ThawSpacing.base) {
            tab(.settings, title: "Settings", systemImage: "gearshape")
            tab(.privacy, title: "Privacy", systemImage: "hand.raised")
            tab(.automation, title: "Links and Shortcuts", systemImage: "link")
            tab(.about, title: "About Punkto", systemImage: "info")
            Spacer(minLength: ThawSpacing.base)
            Button("Quit Punkto", action: quit)
                .buttonStyle(.plain)
                .foregroundStyle(ThawInk.supporting)
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    private func tab(_ section: PunktoPanelSection, title: LocalizedStringKey, systemImage: String) -> some View {
        let open = PunktoPanelSection(rawValue: openSection)
        return PanelFooterTab(title: title, systemImage: systemImage, isSelected: open == section) {
            openSection = PunktoPanelSection.opening(section, from: open)?.rawValue ?? ""
        }
    }

    @ViewBuilder
    func view(for section: PunktoPanelSection) -> some View {
        switch section {
        case .settings: settings
        case .privacy: privacy
        case .automation: automation
        case .about: aboutSection
        }
    }

    /// What's set once and left.
    private var settings: some View {
        VStack(alignment: .leading, spacing: 0) {
            methodRow
            rehideRow
            PanelSwitchRow(title: Text("Show hidden apps in a bar below the menu bar"), isOn: Binding(
                get: { model.showsBar },
                set: { model.setShowsBar($0) }
            )) {
                PanelIcon(systemName: "menubar.rectangle", isActive: model.showsBar)
            }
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
            }
        }
    }

    /// The links other apps can open, and the actions Shortcuts has.
    private var automation: some View {
        VStack(alignment: .leading, spacing: 0) {
            linksRow
            PanelActionRow("Open Shortcuts", action: openShortcuts)
        }
    }

    /// The version, updates, and the About window with what a bug report needs.
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: ThawSpacing.base) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                    .accessibilityHidden(true)
                Text(verbatim: "Punkto")
                Spacer(minLength: ThawSpacing.base)
                Text(verbatim: Self.version)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(ThawInk.supporting)
            }
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
            if PunktoUpdates.isAvailable {
                PanelActionRow("Check for Updates…", action: checkForUpdates)
            }
            PanelActionRow("Details, Logs and Help…", action: about)
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    /// What Punkto may read, and what leaves the Mac. Each line holds for the code as it is: the
    /// update feed is the only network use, and nothing is captured from the screen.
    private var privacy: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelAccessRow(
                title: "Accessibility",
                systemImage: "accessibility",
                state: model.hasAccessibility ? .granted : model.accessibilityIsLimited ? .limited : .missing,
                grant: model.grantAccessibility
            )
            PanelAccessRow(
                title: "Menu Bar Layout Table",
                systemImage: "list.number",
                state: model.listIsNarrowed ? .granted : .missing,
                grant: { Task { await model.narrowList() } }
            )
            if model.hidingMethod == .native {
                PanelAccessRow(
                    title: "Control Center's App List",
                    systemImage: "switch.2",
                    state: model.status == .needsAppListAccess ? .missing : .granted,
                    grant: model.grantAppListAccess
                )
            }
            VStack(alignment: .leading, spacing: ThawSpacing.tight) {
                Text("Punkto reads which apps have menu bar items and where they sit, and keeps it all on this Mac.")
                Text(PunktoUpdates.isAvailable
                    ? "It goes online only to check for updates: when Automatic Updates is on, or you choose Check for Updates."
                    : "This build doesn't go online.")
                Text("Other apps can show and hide your apps with its links and Shortcuts, but can't change its settings.")
            }
            .font(.caption)
            .foregroundStyle(ThawInk.supporting)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, PanelMetrics.textInset)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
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

/// Something Punkto needs from macOS: granted, limited, or a button to grant it.
struct PanelAccessRow: View {
    enum State {
        case granted
        case limited
        case missing
    }

    let title: LocalizedStringKey
    let systemImage: String
    let state: State
    let grant: () -> Void

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: systemImage, isActive: false)
            Text(title)
            Spacer(minLength: ThawSpacing.base)
            switch state {
            case .granted:
                Label("Granted", systemImage: "checkmark.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
                    .foregroundStyle(ThawInk.supporting)
            case .limited:
                Button("Allow All Apps…", action: grant)
                    .controlSize(.small)
                    .help("Punkto was added with Choose Apps. It needs Control Your Entire Mac and All Apps.")
            case .missing:
                Button("Grant…", action: grant)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
        .accessibilityElement(children: .combine)
    }
}
