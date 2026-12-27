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
/// Hiding and showing stay on the status item itself. Under the item it is one sheet of glass; as a sidebar,
/// a column of cards, as Thaw's icon pane is.
struct PunktoPanel: View {
    let model: PunktoModel
    /// The page shown in place of the lists. The panel opens on the lists every time.
    var navigation = PunktoPanelNavigation()
    var about: () -> Void = {}
    var checkForUpdates: () -> Void = {}
    var openShortcuts: () -> Void = {}
    /// Opens Punkto's part of the website's page on what each app can access.
    var openTrust: () -> Void = {}
    /// Quits Punkto, not only the panel's process.
    var quit: () -> Void = {}
    /// The height the panel can take under Punkto's item. With more than the default, the lists grow into it.
    var room: CGFloat?
    /// The pin was switched; the panel's process keeps it open or closes it.
    var pinChanged: (Bool) -> Void = { _ in }
    /// The Dock badge of the app with a bundle identifier.
    var badge: (String) -> String? = { _ in nil }
    /// A card is about to fold or open; the panel's window holds its size until the cards have settled.
    var settle: () -> Void = {}

    /// Past this many apps the lists scroll, so the panel stays on screen.
    static let rowsBeforeScrolling = 12
    @AppStorage(PunktoSettings.appListLayoutKey) var appListLayout = PanelAppListLayout.list
    @AppStorage(PunktoSettings.panelPlacementKey) var placement = PanelPlacement.underIcon
    @AppStorage(PunktoSettings.panelPinnedKey) var isPinned = false
    @AppStorage(PunktoSettings.trustNoteSeenKey) var trustNoteSeen = false
    @State var folds = PunktoSettings.panelFolds(in: .standard)
    /// Where the sidebar's More menu opens.
    @State var moreAnchor = PunktoMenuAnchor()
    @ThawScaledMetric var barIcon = PanelMetrics.appIcon

    var body: some View {
        Group {
            if placement == .sidebar {
                column
            } else {
                sheet
                    .panelGlass(in: RoundedRectangle(cornerRadius: MenuBarPanelWindow.cornerRadius, style: .continuous))
            }
        }
        .modifier(PunktoGlassChoice())
        // Glass controls are capsules, as in macOS's own glass windows; Thaw's windows set the same.
        .buttonBorderShape(.capsule)
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let page = navigation.page {
                PanelBackRow(title: page.title) { navigation.page = nil }
                    .overlay(alignment: .trailing) { pinToggle }
                PanelDivider()
                view(for: page)
            } else {
                notices(divided: true)
                if showsApps {
                    appList
                }
                PanelDivider()
                ForEach(PunktoPanelPage.allCases, id: \.self) { page in
                    PanelPageRow(title: page.title, systemImage: page.systemImage) { navigation.page = page }
                }
                PanelDivider()
                PanelActionRow("About Punkto", action: about)
                PanelActionRow("Quit Punkto", action: quit)
            }
        }
        .padding(.vertical, ThawSpacing.base)
        .frame(width: PanelMetrics.width)
        .coordinateSpace(.named(PanelMetrics.panelSpace))
        .fixedSize(horizontal: false, vertical: true)
    }

    /// How Punkto's own item looks, or that it has none. Without an item, the note says how to get back here.
    var iconRow: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
            iconPicker
            if model.iconStyle == .none {
                Text("Open Punkto again from Finder or Spotlight to see this panel.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(ThawInk.supporting)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, PanelMetrics.textInset)
            }
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    private var iconPicker: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: "circle.dotted", isActive: false)
            Text("Menu Bar Icon", bundle: .module)
            Spacer(minLength: ThawSpacing.base)
            Picker(
                LocalizedStringResource("Menu Bar Icon", bundle: .module),
                selection: Binding(
                    get: { model.iconStyle },
                    set: { model.setIconStyle($0) }
                )
            ) {
                Text("Dot", bundle: .module).tag(PunktoIconStyle.dot)
                Text("Puck", bundle: .module).tag(PunktoIconStyle.puck)
                Text("Ellipsis", bundle: .module).tag(PunktoIconStyle.ellipsis)
                Text("Eye", bundle: .module).tag(PunktoIconStyle.eye)
                Text("Chevron", bundle: .module).tag(PunktoIconStyle.chevron)
                Text("Image", bundle: .module).tag(PunktoIconStyle.custom)
                Divider()
                Text("None", bundle: .module).tag(PunktoIconStyle.none)
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        }
    }

    /// How long shown apps stay on the bar before Punkto hides them again.
    var rehideRow: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: "timer", isActive: model.rehideSeconds > 0)
            Text("Hide Again After", bundle: .module)
            Spacer(minLength: ThawSpacing.base)
            ThawPillPicker(
                LocalizedStringResource("Hide Again After", bundle: .module),
                selection: Binding(
                    get: { model.rehideSeconds },
                    set: { model.setRehideSeconds($0) }
                ),
                options: PunktoSettings.rehideChoices.map { seconds in
                    ThawSegment(
                        seconds,
                        title: seconds == 0
                            ? LocalizedStringResource("Off", bundle: .module)
                            : LocalizedStringResource("\(seconds) s", bundle: .module)
                    )
                }
            )
            .labelsHidden()
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    var hasNotices: Bool {
        model.needsAttention || !trustNoteSeen
    }

    /// The lists show unless hiding isn't available at all.
    var showsApps: Bool {
        model.status != .hidingUnavailable
    }

    /// What Punkto has to say above the lists, each line with a divider under it when divided and lists follow.
    @ViewBuilder
    func notices(divided: Bool) -> some View {
        if model.hidingFailed {
            notice(
                "Punkto couldn't change the app switches in System Settings › Menu Bar. Another app may be using them, or someone changed them there.",
                systemImage: "exclamationmark.triangle.fill",
                isWarning: true
            )
            if divided { PanelDivider() }
        }
        placeNotice(divided: divided)
        switch model.status {
        case .hidingUnavailable:
            notice("Hiding is not available on this version of macOS.", systemImage: "exclamationmark.triangle.fill", isWarning: true)
        case .thawIsRunning:
            notice(
                "Thaw is running and hides items itself. Punkto shows everything until you quit Thaw.",
                systemImage: "info.circle.fill",
                isWarning: false
            )
            if divided { PanelDivider() }
        case .needsAppListAccess:
            PanelActionRow(
                title: "Grant Access to Control Center's App List…",
                subtitle: "Native hiding switches apps off in this one file, as System Settings does.",
                action: model.grantAppListAccess
            ) {
                PanelIcon(systemName: "lock.fill", color: .orange)
            }
            if divided { PanelDivider() }
        case .ready:
            if !model.hasAccessibility {
                accessibilityRow
                if divided { PanelDivider() }
            }
        }
        trustNote(divided: divided)
    }

    @ViewBuilder
    private func placeNotice(divided: Bool) -> some View {
        if model.runsOutsideApplications {
            notice(
                "Punkto runs from outside the Applications folder, so macOS can leave its icon off the menu bar while other items are hidden. Quit Punkto, move it into the main Applications folder (not the one in your home folder) and open it again.",
                systemImage: "exclamationmark.triangle.fill",
                isWarning: true
            )
            if divided { PanelDivider() }
        }
    }

    @ViewBuilder
    private func trustNote(divided: Bool) -> some View {
        if !model.needsAttention, !trustNoteSeen {
            PunktoTrustNote(isSeen: $trustNoteSeen, open: openTrust)
            if divided { PanelDivider() }
        }
    }

    /// Full or Native, as in Thaw, with what each one costs.
    var methodRow: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.tight) {
            HStack(spacing: ThawSpacing.base) {
                // A choice, not a setting that's on or off, so the chip stays neutral.
                PanelIcon(systemName: "eye.slash.fill", isActive: false)
                Text("Hiding", bundle: .module)
                Spacer(minLength: ThawSpacing.base)
                if PunktoHidingMethod.isFullAvailable {
                    ThawPillPicker(
                        LocalizedStringResource("Hiding", bundle: .module),
                        selection: Binding(
                            get: { model.hidingMethod },
                            set: { model.setHidingMethod($0) }
                        ),
                        options: [
                            ThawSegment(PunktoHidingMethod.full, title: LocalizedStringResource("Full", bundle: .module)),
                            ThawSegment(PunktoHidingMethod.native, title: LocalizedStringResource("Native", bundle: .module)),
                        ]
                    )
                    .labelsHidden()
                } else {
                    // From macOS 27.4 Native is the only method, so there is nothing to choose.
                    Text("Native", bundle: .module)
                        .foregroundStyle(ThawInk.supporting)
                }
            }
            Group {
                Text(model.hidingMethod == .native
                    ? "Uses System Settings' switches. Live Activities stay, but a few apps, such as Zoom, can't be hidden."
                    : "Hides any app. Live Activities and the camera indicator leave the bar while apps are hidden.", bundle: .module)
                if !PunktoHidingMethod.isFullAvailable {
                    Text("Starting with macOS 27.4, the Full hiding method isn't available and will be removed.", bundle: .module)
                }
            }
            .font(.caption)
            .foregroundStyle(ThawInk.supporting)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, PanelMetrics.textInset)
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }

    /// A line about Punkto's state. Orange is for warnings only; information stays neutral.
    private func notice(_ text: LocalizedStringKey, systemImage: String, isWarning: Bool) -> some View {
        HStack(alignment: .top, spacing: ThawSpacing.base) {
            PanelIcon(systemName: systemImage, color: .orange, isActive: isWarning)
            Text(text, bundle: .module)
                .font(.callout)
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, ThawSpacing.inset)
        .padding(.vertical, ThawSpacing.tight)
    }
}

extension PunktoPanel {
    /// Whether Sparkle checks on its own. Debug builds don't update, so they leave it out.
    var updatesRow: some View {
        PanelSwitchRow(title: Text("Automatic Updates", bundle: .module), isOn: Binding(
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
            hidden: Set<String> = ["com.example.clipboard", "com.example.vpn"],
            narrowed: Bool = false,
            appCount: Int = 5
        ) -> PunktoModel {
            let names = ["Backup", "Calendar", "Clipboard", "Notes", "Timer", "VPN", "Weather"]
                + (0 ..< max(0, appCount - 7)).map { "Helper \($0 + 1)" }
            let apps = names.prefix(appCount).map {
                HideableApp(bundleID: "com.example.\($0.lowercased().replacingOccurrences(of: " ", with: ""))", name: $0)
            }
            var saved = hidden
            var loginItem = false
            var rehide = 10
            var method = PunktoHidingMethod.full
            var showsBar = false
            var icon = PunktoIconStyle.dot
            let model = PunktoModel(environment: .init(
                hidingIsAvailable: { status != .hidingUnavailable },
                thawIsRunning: { status == .thawIsRunning },
                hide: { _ in true },
                rememberOrder: {},
                restoreOrder: { _ in },
                apps: { apps },
                listIsNarrowed: { narrowed },
                narrowList: {},
                loadHidden: { saved },
                saveHidden: { saved = $0 },
                hidingMethod: { method },
                setHidingMethod: { method = $0 },
                showsBar: { showsBar },
                setShowsBar: { showsBar = $0 },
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

extension PunktoPanel {
    /// Where to grant access, named as the running macOS names it. From 27.3 Punkto is added by hand.
    var accessibilityRow: some View {
        let asked = model.accessibilityWasAsked
        let title: LocalizedStringKey
        let subtitle: LocalizedStringKey
        switch PunktoAccessibility.pane() {
        case .protectionOverride where model.accessibilityIsLimited:
            title = "Let Punkto Control Your Entire Mac…"
            subtitle = "Punkto was added with Choose Apps. Click ⓘ next to it and turn on Control Your Entire Mac and All Apps."
        case .protectionOverride:
            title = "Grant Access in System Settings…"
            subtitle = "In System & App Protection Override, click +, choose Punkto, then Override System Protections."
        case .deviceControl:
            title = asked ? "Open Privacy & Security…" : "Grant Access…"
            subtitle = asked
                ? "Turn on Punkto in Privacy & Security › Device Control and Data Access. Until then Punkto lists every open app."
                : "Punkto reads the menu bar to list the apps on it. Until then it lists every open app."
        case .accessibility:
            title = asked ? "Open Accessibility Settings…" : "Grant Accessibility…"
            subtitle = asked
                ? "Turn on Punkto in Privacy & Security › Accessibility. Until then Punkto lists every open app."
                : "Punkto reads the menu bar to list the apps on it. Until then it lists every open app."
        }
        return PanelActionRow(title: title, subtitle: subtitle, action: model.grantAccessibility) {
            PanelIcon(systemName: "lock.fill", color: .orange)
        }
    }
}
