//
//  PunktoPanelSettings.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The pages under the lists. One replaces the lists at a time, so the panel stays short.
nonisolated enum PunktoPanelPage: CaseIterable, Equatable {
    case settings
    case privacy
    case automation

    var title: LocalizedStringKey {
        switch self {
        case .settings: "Settings"
        case .privacy: "Privacy"
        case .automation: "Links and Shortcuts"
        }
    }

    /// The title as a menu shows it.
    var name: String {
        switch self {
        case .settings: String(localized: "Settings", bundle: .module)
        case .privacy: String(localized: "Privacy", bundle: .module)
        case .automation: String(localized: "Links and Shortcuts", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .settings: "gearshape"
        case .privacy: "hand.raised"
        case .automation: "link"
        }
    }
}

/// Which page the panel shows. The key handler reads it too, so Escape goes back before it closes.
@Observable
final class PunktoPanelNavigation {
    var page: PunktoPanelPage?
}

extension PunktoPanel {
    @ViewBuilder
    func view(for page: PunktoPanelPage) -> some View {
        switch page {
        case .settings: settings
        case .privacy: privacy
        case .automation: automation
        }
    }

    /// What's set once and left.
    private var settings: some View {
        VStack(alignment: .leading, spacing: 0) {
            methodRow
            // With Full it stays only while it's on, so it can be turned off.
            if model.hidingMethod == .native || model.hidesOverrideIndicator, PunktoAccessibility.pane() == .protectionOverride {
                overrideIndicatorRow
            }
            rehideRow
            PanelSwitchRow(
                title: Text("Punkto Bar", bundle: .module),
                subtitle: Text("Shows your hidden apps in a bar below the menu bar.", bundle: .module),
                isOn: Binding(
                    get: { model.showsBar },
                    set: { model.setShowsBar($0) }
                )
            ) {
                PanelIcon(systemName: "menubar.rectangle", isActive: model.showsBar)
            }
            iconRow
            if model.iconStyle == .custom {
                PanelActionRow("Choose Another Image…", action: model.chooseIcon)
            }
            placementRow
            PunktoGlassRow()
            PanelSwitchRow(title: Text("Launch at Login", bundle: .module), isOn: Binding(
                get: { model.launchesAtLogin },
                set: { model.setLaunchesAtLogin($0) }
            )) {
                PanelIcon(systemName: "power", isActive: model.launchesAtLogin)
            }
            if PunktoUpdates.isAvailable {
                updatesRow
                PanelActionRow("Check for Updates…", action: checkForUpdates)
            }
        }
    }

    /// The indicator macOS 27.3 and later shows while an app uses System & App Protection Override.
    private var overrideIndicatorRow: some View {
        PanelSwitchRow(
            title: Text("Hide the Protection Override Indicator", bundle: .module),
            subtitle: Text("Turns off its Live Activity for every app, so Punkto can hide it. Other Live Activities stay. Turning this off puts your settings back.", bundle: .module),
            isOn: Binding(
                get: { model.hidesOverrideIndicator },
                set: { isOn in Task { await model.setHidesOverrideIndicator(isOn) } }
            )
        ) {
            PanelIcon(systemName: "accessibility", isActive: model.hidesOverrideIndicator)
        }
    }

    /// Where the panel opens: under Punkto's item, or as a sidebar down the edge of the screen.
    private var placementRow: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: "sidebar.right", isActive: false)
            Text("Panel", bundle: .module)
            Spacer(minLength: ThawSpacing.base)
            ThawPillPicker(
                LocalizedStringResource("Panel", bundle: .module),
                selection: $placement,
                options: [
                    ThawSegment(PanelPlacement.underIcon, title: LocalizedStringResource("Under Icon", bundle: .module)),
                    ThawSegment(PanelPlacement.sidebar, title: LocalizedStringResource("Sidebar", bundle: .module)),
                ]
            )
            .labelsHidden()
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    /// The links other apps can open, and the actions Shortcuts has.
    private var automation: some View {
        VStack(alignment: .leading, spacing: 0) {
            linksRow
            PanelActionRow("Open Shortcuts", action: openShortcuts)
        }
    }

    /// What Punkto may read, and what leaves the Mac. Each line holds for the code as it is: the
    /// update feed is the only network use, and nothing is captured from the screen.
    private var privacy: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelAccessRow(
                title: "Accessibility",
                systemImage: "accessibility",
                state: model.accessibilityAccess,
                grant: model.grantAccessibility
            )
            PanelAccessRow(
                title: "Menu Bar Layout Table",
                systemImage: "list.number",
                state: model.layoutTableAccess,
                grant: { Task { await model.narrowList() } }
            )
            if let appListAccess = model.appListAccess {
                PanelAccessRow(
                    title: "Control Center's App List",
                    systemImage: "switch.2",
                    state: appListAccess,
                    grant: model.grantAppListAccess
                )
            }
            VStack(alignment: .leading, spacing: ThawSpacing.tight) {
                Text("Punkto reads which apps have menu bar items and where they sit, and keeps it all on this Mac.", bundle: .module)
                Text(PunktoUpdates.isAvailable
                    ? "It goes online only to check for updates, when Automatic Updates is on or when you choose Check for Updates."
                    : "This build doesn't go online.", bundle: .module)
                Text("Punkto's links and Shortcuts let other apps show and hide your apps. They can't change Punkto's settings.", bundle: .module)
            }
            .font(.caption)
            .foregroundStyle(ThawInk.supporting)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, PanelMetrics.textInset)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
            PanelActionRow("See What Punkto Can Access", action: openTrust)
        }
    }

    /// The punkto:// links, for other apps and scripts. A click copies one.
    private var linksRow: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.tight) {
            HStack(spacing: ThawSpacing.base) {
                PanelIcon(systemName: "link", isActive: false)
                Text("Links", bundle: .module)
            }
            Text("Other apps and scripts can open these. Click one to copy it.", bundle: .module)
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
        .accessibilityLabel(Text("Copy \(link)", bundle: .module))
    }
}

/// Something Punkto needs from macOS: granted, limited, or a button to grant it.
struct PanelAccessRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let state: PunktoModel.Access
    let grant: () -> Void

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: systemImage, isActive: false)
            Text(title, bundle: .module)
            Spacer(minLength: ThawSpacing.base)
            switch state {
            case .granted:
                Label(LocalizedStringResource("Granted", bundle: .module), systemImage: "checkmark.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.caption)
                    .foregroundStyle(ThawInk.supporting)
            case .limited:
                Button(LocalizedStringResource("Allow All Apps…", bundle: .module), action: grant)
                    .controlSize(.small)
                    .help(Text("Punkto was added with Choose Apps. It needs Control Your Entire Mac and All Apps.", bundle: .module))
            case .missing:
                Button(LocalizedStringResource("Grant…", bundle: .module), action: grant)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
        .accessibilityElement(children: .combine)
    }
}

extension PanelPageRow {
    init(title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) {
        self.init(title: Text(title, bundle: .module), systemImage: systemImage, action: action)
    }
}

extension PanelBackRow {
    init(title: LocalizedStringKey, action: @escaping () -> Void) {
        self.init(
            title: Text(title, bundle: .module),
            help: Text("Back", bundle: .module),
            label: Text("Back to Apps", bundle: .module),
            action: action
        )
    }
}

#if DEBUG
    extension PunktoPanelNavigation {
        /// Navigation already on a page, for previews.
        static func preview(_ page: PunktoPanelPage) -> PunktoPanelNavigation {
            let navigation = PunktoPanelNavigation()
            navigation.page = page
            return navigation
        }
    }

    #Preview("Settings") {
        PunktoPanel(model: .preview(), navigation: .preview(.settings))
    }

    #Preview("Privacy") {
        PunktoPanel(model: .preview(), navigation: .preview(.privacy))
    }

    #Preview("Links and Shortcuts") {
        PunktoPanel(model: .preview(), navigation: .preview(.automation))
    }
#endif
