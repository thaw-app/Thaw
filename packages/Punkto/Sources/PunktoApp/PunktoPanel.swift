//
//  PunktoPanel.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The panel a right click on the status item opens: the apps to hide, and Punkto's settings.
/// Hiding and showing stay on the status item itself.
struct PunktoPanel: View {
    let model: PunktoModel
    var about: () -> Void = {}
    var checkForUpdates: () -> Void = {}
    /// Quits Punkto, not only the panel's process.
    var quit: () -> Void = {}

    /// Past this many apps the lists scroll, so the panel stays on screen.
    private static let rowsBeforeScrolling = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
            PanelDivider()
            methodRow
            PanelSwitchRow(title: Text("Launch at Login"), isOn: Binding(
                get: { model.launchesAtLogin },
                set: { model.setLaunchesAtLogin($0) }
            )) {
                PanelIcon(systemName: "power", isActive: model.launchesAtLogin)
            }
            if PunktoUpdates.isAvailable {
                updatesRow
            }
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
            PanelDivider()
            if PunktoUpdates.isAvailable {
                PanelActionRow("Check for Updates…", action: checkForUpdates)
            }
            PanelActionRow("About Punkto", action: about)
            PanelActionRow("Quit Punkto", action: quit)
        }
        .padding(.vertical, ThawSpacing.base)
        .frame(width: PanelMetrics.width)
        .fixedSize(horizontal: false, vertical: true)
        // Glass controls are capsules, as in macOS's own glass windows; Thaw's windows set the same.
        .buttonBorderShape(.capsule)
    }

    /// How Punkto's own item looks, or that it has none.
    private var iconRow: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: "circle.dotted", isActive: false)
            Text("Menu Bar Icon")
            Spacer(minLength: ThawSpacing.base)
            Picker(
                "Menu Bar Icon",
                selection: Binding(
                    get: { model.iconStyle },
                    set: { model.setIconStyle($0) }
                )
            ) {
                Text("Dot").tag(PunktoIconStyle.dot)
                Text("Puck").tag(PunktoIconStyle.puck)
                Text("Ellipsis").tag(PunktoIconStyle.ellipsis)
                Text("Eye").tag(PunktoIconStyle.eye)
                Text("Image").tag(PunktoIconStyle.custom)
                Divider()
                Text("None").tag(PunktoIconStyle.none)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    /// How long shown apps stay on the bar before Punkto hides them again.
    private var rehideRow: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: "timer", isActive: model.rehideSeconds > 0)
            Text("Hide Again After")
            Spacer(minLength: ThawSpacing.base)
            ThawPillPicker(
                "Hide Again After",
                selection: Binding(
                    get: { model.rehideSeconds },
                    set: { model.setRehideSeconds($0) }
                ),
                options: PunktoSettings.rehideChoices.map { seconds in
                    ThawSegment(seconds, title: seconds == 0 ? "Off" : "\(seconds) s")
                }
            )
            .labelsHidden()
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    @ViewBuilder
    private var content: some View {
        if model.hidingFailed {
            notice(
                "Punkto couldn't change the app switches in System Settings › Menu Bar. Another app may be using them, or they were changed there.",
                systemImage: "exclamationmark.triangle.fill",
                isWarning: true
            )
            PanelDivider()
        }
        switch model.status {
        case .hidingUnavailable:
            notice("Hiding is not available on this version of macOS.", systemImage: "exclamationmark.triangle.fill", isWarning: true)
        case .thawIsRunning:
            notice(
                "Thaw is running and hides items itself. Punkto shows everything until you quit Thaw.",
                systemImage: "info.circle.fill",
                isWarning: false
            )
            PanelDivider()
            appList
        case .needsAppListAccess:
            PanelActionRow(
                title: "Grant Access to Control Center's App List…",
                subtitle: "Native hiding switches apps off in this one file, as System Settings does.",
                action: model.grantAppListAccess
            ) {
                PanelIcon(systemName: "lock.fill", color: .orange)
            }
            PanelDivider()
            appList
        case .ready:
            if !model.hasAccessibility {
                PanelActionRow(
                    title: model.accessibilityWasAsked ? "Open Accessibility Settings…" : "Grant Accessibility…",
                    subtitle: model.accessibilityWasAsked
                        ? "Turn on Punkto in Privacy & Security › Accessibility. Until then Punkto lists every open app."
                        : "Punkto reads the menu bar to list the apps on it. Until then it lists every open app.",
                    action: model.grantAccessibility
                ) {
                    PanelIcon(systemName: "lock.fill", color: .orange)
                }
                PanelDivider()
            }
            appList
        }
    }

    /// Full or Native, as in Thaw, with what each one costs.
    private var methodRow: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.tight) {
            HStack(spacing: ThawSpacing.base) {
                // A choice, not a setting that's on or off, so the chip stays neutral.
                PanelIcon(systemName: "eye.slash.fill", isActive: false)
                Text("Hiding")
                Spacer(minLength: ThawSpacing.base)
                ThawPillPicker(
                    "Hiding",
                    selection: Binding(
                        get: { model.hidingMethod },
                        set: { model.setHidingMethod($0) }
                    ),
                    options: [
                        ThawSegment(PunktoHidingMethod.full, title: "Full"),
                        ThawSegment(PunktoHidingMethod.native, title: "Native"),
                    ]
                )
                .labelsHidden()
            }
            Text(model.hidingMethod == .native
                ? "Uses System Settings' switches. Live Activities stay, but a few apps, such as Zoom, can't be hidden."
                : "Hides any app. Live Activities and the camera indicator leave the bar while apps are hidden.")
                .font(.caption)
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, PanelMetrics.textInset)
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    private var lists: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.compact) {
            PanelDropList(title: "Visible") {
                if model.visibleApps.isEmpty {
                    emptyList(model.apps.isEmpty ? "No apps found" : "Drag apps here to show their menu bar items.")
                }
                ForEach(model.visibleApps) { app in
                    row(for: app, hides: true)
                }
            } drop: {
                model.dropAtEnd($0, hiding: false)
            }
            PanelDropList(title: "Hidden") {
                if model.hiddenApps.isEmpty {
                    emptyList("Drag apps here to hide their menu bar items.")
                }
                ForEach(model.hiddenApps) { app in
                    row(for: app, hides: false)
                }
            } drop: {
                model.dropAtEnd($0, hiding: true)
            }
        }
        // A click on an empty spot clears the selection, as in Thaw's Layout.
        .contentShape(Rectangle())
        .onTapGesture {
            model.clearSelection()
        }
    }

    private func row(for app: HideableApp, hides: Bool) -> some View {
        let moving = model.appsMoving(with: app)
        let title = switch (hides, moving.count > 1) {
        case (true, true): String(localized: "Hide \(moving.count) Apps")
        case (true, false): String(localized: "Hide")
        case (false, true): String(localized: "Show \(moving.count) Apps")
        case (false, false): String(localized: "Show")
        }
        return PanelAppRow(
            app: app,
            isSelected: model.selection.contains(app.bundleID),
            isFocused: model.focusedApp == app.bundleID,
            moving: moving,
            moveTitle: title,
            select: { model.select(app, kind: $0) },
            move: { model.setHidden(hides, for: moving) },
            // A Visible row's action hides, so a drop on it keeps the apps in that list, and the reverse.
            reorder: { model.drop($0, onto: app, hiding: !hides) },
            nudge: { model.nudge(app, by: $0) }
        )
        .id(app.bundleID)
    }

    private func emptyList(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(ThawInk.supporting)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
    }

    /// A line about Punkto's state. Orange is for warnings only; information stays neutral.
    private func notice(_ text: LocalizedStringKey, systemImage: String, isWarning: Bool) -> some View {
        HStack(alignment: .top, spacing: ThawSpacing.base) {
            PanelIcon(systemName: systemImage, color: .orange, isActive: isWarning)
            Text(text)
                .font(.callout)
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }
}

extension PunktoPanel {
    private var appList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.visibleApps.count + model.hiddenApps.count > Self.rowsBeforeScrolling {
                ScrollViewReader { scroller in
                    ScrollView {
                        lists
                    }
                    // The arrow keys can move past the visible part; the list follows them.
                    .onChange(of: model.focusedApp) { _, focused in
                        guard let focused else { return }
                        scroller.scrollTo(focused)
                    }
                }
                .frame(height: PanelMetrics.listHeight)
            } else {
                lists
            }
            if model.reorderNeedsAccess {
                PanelActionRow(
                    title: "Grant Access to the Menu Bar Layout Table…",
                    subtitle: "Punkto needs this file to put apps in the order you drag them.",
                    action: narrowList
                ) {
                    PanelIcon(systemName: "lock.fill", color: .orange)
                }
                .padding(.top, ThawSpacing.hairline)
            } else if !model.listIsNarrowed {
                PanelActionRow(
                    title: "Show Only Apps with Menu Bar Items…",
                    subtitle: "Lists only apps with menu bar items, and keeps their order.",
                    action: narrowList
                ) {
                    PanelIcon(systemName: "line.3.horizontal.decrease", isActive: false)
                }
                .padding(.top, ThawSpacing.hairline)
            }
        }
    }

    private func narrowList() {
        Task { await model.narrowList() }
    }

    /// Whether Sparkle checks on its own. Debug builds don't update, so they leave it out.
    var updatesRow: some View {
        PanelSwitchRow(title: Text("Automatic Updates"), isOn: Binding(
            get: { model.checksForUpdates },
            set: { model.setChecksForUpdates($0) }
        )) {
            PanelIcon(systemName: "arrow.down.circle", isActive: model.checksForUpdates)
        }
    }
}

#if DEBUG
    extension PunktoModel {
        /// A model with made-up apps and nothing behind it, for previews.
        static func preview(
            status: Status = .ready,
            hidden: Set<String> = ["com.example.dropbox", "com.example.vpn"],
            narrowed: Bool = false,
            appCount: Int = 5
        ) -> PunktoModel {
            let names = ["1Password", "Bartender Buddy", "Dropbox", "Fantastical", "Slack", "VPN", "Zoom"]
                + (0 ..< max(0, appCount - 7)).map { "Helper \($0 + 1)" }
            let apps = names.prefix(appCount).map {
                HideableApp(bundleID: "com.example.\($0.lowercased().replacingOccurrences(of: " ", with: ""))", name: $0)
            }
            var saved = hidden
            var loginItem = false
            var rehide = 15
            var icon = PunktoIconStyle.dot
            let model = PunktoModel(environment: .init(
                hidingIsAvailable: { status != .hidingUnavailable },
                thawIsRunning: { status == .thawIsRunning },
                hide: { _ in true },
                rememberOrder: {},
                restoreOrder: {},
                apps: { apps },
                listIsNarrowed: { narrowed },
                narrowList: {},
                loadHidden: { saved },
                saveHidden: { saved = $0 },
                hidingMethod: { .full },
                setHidingMethod: { _ in },
                iconStyle: { icon },
                setIconStyle: { icon = $0 },
                hasAccessibility: { true },
                requestAccessibility: {},
                accessibilityWasAsked: { false },
                hasCustomIcon: { true },
                chooseIcon: { true },
                requestAppListAccess: {},
                launchesAtLogin: { loginItem },
                setLaunchesAtLogin: { loginItem = $0 },
                loadRehideSeconds: { rehide },
                saveRehideSeconds: { rehide = $0 },
                after: { _, _ in }
            ))
            model.refresh()
            Task { await model.refreshPanel() }
            return model
        }
    }

    #Preview("Choosing apps") {
        PunktoPanel(model: .preview())
    }

    #Preview("Narrowed, long list") {
        PunktoPanel(model: .preview(narrowed: true, appCount: 20))
    }

    #Preview("Nothing chosen yet") {
        PunktoPanel(model: .preview(hidden: []))
    }

    #Preview("Thaw is running") {
        PunktoPanel(model: .preview(status: .thawIsRunning))
    }

    #Preview("Not available") {
        PunktoPanel(model: .preview(status: .hidingUnavailable))
    }
#endif
