//
//  IconPaneView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The pane a right click on Thaw's icon opens: the bar's apps by section as Punkto's panel lists them, then the
/// app's commands, built from the rows Punkto's panel uses. Under the icon it is one sheet of glass; as a sidebar,
/// a column of cards.
struct IconPaneView: View {
    let source: IconPaneSource
    let state: IconPaneState
    /// Runs a command, closing the pane first when the command asks for that.
    let run: (IconPaneCommand) -> Void

    private static let shape = RoundedRectangle(cornerRadius: MenuBarPanelWindow.cornerRadius, style: .continuous)

    var body: some View {
        let rows = IconPaneRows(source: source, state: state, run: run)
        Group {
            if state.frame?.placement == .sidebar {
                IconPaneColumn(rows: rows)
            } else {
                sheet(rows)
                    .panelGlass(in: Self.shape)
            }
        }
        .buttonBorderShape(.capsule)
        .environment(\.pointerRest, state.pointerRest)
    }

    private func sheet(_ rows: IconPaneRows) -> some View {
        let content = state.content
        return VStack(alignment: .leading, spacing: 0) {
            if state.page == .profiles {
                rows.profilesPage(content)
            } else {
                rows.notices(content, divided: true)
                IconPaneAppList(source: source, state: state, run: run)
                PanelDivider()
                rows.sectionToggles(content)
                PanelDivider()
                rows.tools(content)
                PanelDivider()
                rows.appRows(content)
                PanelDivider()
                rows.quitRow
            }
        }
        .padding(.vertical, ThawSpacing.base)
        .frame(width: PanelMetrics.width)
        .coordinateSpace(.named(PanelMetrics.panelSpace))
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The pane's rows, which the sheet under the icon and the sidebar's cards both show. Each row that the keyboard can
/// rest on carries its target as its view ID, so a scrolling sidebar can follow the keyboard.
struct IconPaneRows {
    let source: IconPaneSource
    let state: IconPaneState
    let run: (IconPaneCommand) -> Void

    private var refusal: LayoutBarFeedbackCenter.Refusal? {
        IconPaneState.shownRefusal(source.refusal(), openedWith: state.openedRefusalID)
    }

    /// In the sidebar the search field has a card of its own, so the filter isn't a notice and Search isn't a tool.
    private var isSidebar: Bool {
        state.frame?.placement == .sidebar
    }

    /// Whether there's a filter, a readout, a refusal or an undo to show.
    func hasNotices(_ content: IconPaneContent) -> Bool {
        (!isSidebar && !state.query.isEmpty) || !content.readouts.isEmpty || refusal != nil || state.undo != nil
    }

    /// The filter, the readouts, a refusal and the undo, each with a divider under it when divided.
    @ViewBuilder
    func notices(_ content: IconPaneContent, divided: Bool) -> some View {
        if !isSidebar, !state.query.isEmpty {
            IconPaneQueryField(query: state.query) { state.filter("") }
            if divided { PanelDivider() }
        }
        if !content.readouts.isEmpty {
            ForEach(content.readouts, id: \.self, content: IconPaneReadoutRow.init)
            if divided { PanelDivider() }
        }
        if let refusal {
            IconPaneRefusalRow(refusal: refusal)
            if divided { PanelDivider() }
        }
        if let undo = state.undo {
            IconPaneUndoRow(undo: undo) { run(.undo) }
            if divided { PanelDivider() }
        }
    }

    /// Show and hide for Hidden and Always Hidden, as rows.
    func sectionToggles(_ content: IconPaneContent) -> some View {
        ForEach(content.sectionToggles, id: \.name) { toggle in
            PanelActionRow(
                title: Text(verbatim: toggle.title),
                accessory: toggle.shortcut.map { Text(verbatim: $0) },
                isFocused: state.focus == .section(toggle.name),
                action: { run(.toggleSection(toggle.name)) },
                leading: { PanelIcon(systemName: toggle.systemImage, isActive: false) }
            )
            .disabled(!toggle.isEnabled)
        }
    }

    /// The sidebar's search field, first in its column. It shows what's typed anywhere in the pane, and a click puts
    /// the keyboard on it.
    var searchField: some View {
        let search = IconPaneQueryField.Search(isFocused: state.focus == .search, showsCaret: state.isKey) {
            state.focus = .search
        }
        return IconPaneQueryField(query: state.query, search: search) { state.filter("") }
            .id(IconPaneTarget.search)
    }

    /// Whether there's a tool to show: in the sidebar, where Search has its field, only the swap, Zen Mode and Profiles.
    func hasTools(_ content: IconPaneContent) -> Bool {
        !isSidebar || !IconPaneKeys.switches(in: content, inSidebar: true).isEmpty || !content.profiles.isEmpty
    }

    /// Search and the swap bar's switch under the icon, the swap and Zen Mode in the sidebar, then Profiles: a page
    /// under the icon, a menu in the sidebar.
    @ViewBuilder
    func tools(_ content: IconPaneContent) -> some View {
        if isSidebar {
            if let swapped = content.swapped {
                switchRow(.swap, title: Text("Swap Shown and Hidden Items"), systemImage: "arrow.left.arrow.right", isOn: swapped, flip: .toggleSwap)
            }
            if let zenMode = content.zenMode {
                switchRow(
                    .zenMode,
                    title: Text("Zen Mode"),
                    subtitle: content.zenModeCause.map { Text($0.explanation) },
                    systemImage: "moon",
                    isOn: zenMode,
                    flip: .toggleZenMode
                )
            }
        } else {
            PanelActionRow(
                title: Text("Search Items…"),
                accessory: content.searchShortcut.map { Text(verbatim: $0) },
                isFocused: state.focus == .search,
                action: { run(.search) },
                leading: { PanelIcon(systemName: "magnifyingglass", isActive: false) }
            )
            .id(IconPaneTarget.search)
            if let swapBar = content.swapBar {
                switchRow(.swapBar, title: Text("Show Swap Bar"), systemImage: "arrow.left.arrow.right", isOn: swapBar, flip: .setSwapBar(!swapBar))
            }
        }
        if !content.profiles.isEmpty, isSidebar {
            IconPaneProfilesRow(state: state, content: content, run: run)
                .id(IconPaneTarget.profiles)
        } else if !content.profiles.isEmpty {
            PanelPageRow(
                title: Text("Profiles"),
                systemImage: "person.crop.rectangle.stack",
                isFocused: state.focus == .profiles
            ) {
                state.page = .profiles
            }
            .id(IconPaneTarget.profiles)
        }
    }

    /// A switch that shows isOn and runs flip when clicked, or when VoiceOver turns it.
    private func switchRow(
        _ target: IconPaneTarget,
        title: Text,
        subtitle: Text? = nil,
        systemImage: String,
        isOn: Bool,
        flip: IconPaneCommand
    ) -> some View {
        PanelSwitchRow(title: title, subtitle: subtitle, isOn: Binding(get: { isOn }, set: { _ in run(flip) }), isFocused: state.focus == target) {
            PanelIcon(systemName: systemImage, isActive: isOn)
        }
        .id(target)
    }

    /// What's New, Settings, updates and support, which open something outside the pane.
    @ViewBuilder
    func appRows(_ content: IconPaneContent) -> some View {
        PanelActionRow(title: Text("What’s New…"), isFocused: state.focus == .whatsNew) {
            run(.whatsNew)
        }
        .id(IconPaneTarget.whatsNew)
        PanelActionRow(title: Text("Settings…"), accessory: Text(verbatim: "⌘,"), isFocused: state.focus == .settings) {
            run(.settings)
        }
        .id(IconPaneTarget.settings)
        if content.offersUpdates {
            PanelActionRow(title: Text("Check for Updates…"), isFocused: state.focus == .checkForUpdates) {
                run(.checkForUpdates)
            }
            .id(IconPaneTarget.checkForUpdates)
        }
        PanelActionRow(title: Text("Support \(Constants.displayName)…"), isFocused: state.focus == .support) {
            run(.support)
        }
        .id(IconPaneTarget.support)
    }

    /// Quit, which Option turns into Restart. VoiceOver gets Restart as an action.
    var quitRow: some View {
        PanelActionRow(
            title: Text(verbatim: IconPaneContent.quitTitle(optionDown: state.optionDown)),
            accessory: Text(verbatim: state.optionDown ? "⌥⌘Q" : "⌘Q"),
            isFocused: state.focus == .quit
        ) {
            run(state.optionDown ? .restart : .quit)
        }
        .accessibilityAction(named: Text("Restart \(Constants.displayName)")) {
            run(.restart)
        }
        .id(IconPaneTarget.quit)
    }

    /// The profiles under the icon, under a title that goes back and carries the pin.
    @ViewBuilder
    func profilesPage(_ content: IconPaneContent) -> some View {
        PanelBackRow(title: Text("Profiles"), help: Text("Back"), label: Text("Back"), isFocused: state.focus == .back) {
            state.page = nil
        }
        .overlay(alignment: .trailing) {
            IconPaneAppList.pin(state: state, run: run)
        }
        .id(IconPaneTarget.back)
        PanelDivider()
        ForEach(content.profiles) { profile in
            PanelActionRow(
                title: Text(verbatim: profile.name),
                isFocused: state.focus == .profile(profile.id),
                action: { run(.applyProfile(profile.id)) },
                leading: {
                    Image(systemName: "checkmark")
                        .font(.callout.weight(.semibold))
                        .frame(width: PanelMetrics.chip)
                        .opacity(profile.isActive ? 1 : 0)
                        .accessibilityHidden(true)
                }
            )
            .disabled(content.isApplyingProfile)
            .accessibilityAddTraits(profile.isActive ? .isSelected : [])
            .id(IconPaneTarget.profile(profile.id))
        }
    }
}

/// A line saying what is using the microphone or camera, in the colours of macOS's own privacy dots.
private struct IconPaneReadoutRow: View {
    let readout: IconPaneContent.Readout

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: readout.systemImage, color: readout.device == .microphone ? .orange : .green)
            Text(verbatim: readout.title)
            Spacer(minLength: 0)
        }
        .panelRowPadding()
        .accessibilityElement(children: .combine)
    }
}

/// Why a move just made from the pane didn't happen, in Layout's words.
private struct IconPaneRefusalRow: View {
    let refusal: LayoutBarFeedbackCenter.Refusal

    var body: some View {
        HStack(alignment: .top, spacing: ThawSpacing.base) {
            PanelIcon(systemName: "exclamationmark.triangle.fill", color: .orange)
            VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                Text(verbatim: refusal.title)
                    .font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: refusal.message)
                    .font(.caption)
                    .foregroundStyle(ThawInk.supporting)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .panelRowPadding()
        .accessibilityElement(children: .combine)
    }
}

/// The last move in Layout's words, with a way to take it back and its shortcut, written as the pane's rows write
/// theirs. Every move shows it, Space's and the arrow keys' too, which would otherwise leave no sign.
private struct IconPaneUndoRow: View {
    let undo: IconPaneUndo
    let action: () -> Void

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            PanelIcon(systemName: "arrow.uturn.backward", isActive: false)
            Text(verbatim: undo.summary)
                .font(.callout)
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Undo", action: action)
                .controlSize(.small)
            Text(verbatim: "⌘Z")
                .font(.callout)
                .foregroundStyle(ThawInk.supporting)
        }
        .panelRowPadding()
        .accessibilityElement(children: .contain)
    }
}

extension PanelActionRow where Leading == PanelChipSpace {
    /// A row without a chip, its text in line with the rest.
    init(title: Text, accessory: Text? = nil, isFocused: Bool = false, action: @escaping () -> Void) {
        self.init(title: title, accessory: accessory, isFocused: isFocused, action: action) { PanelChipSpace() }
    }
}
