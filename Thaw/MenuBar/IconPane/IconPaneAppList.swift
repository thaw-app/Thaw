//
//  IconPaneAppList.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The bar's apps by section under the icon, as Punkto's panel lists them: rows or icons that open their items with a
/// click or Return, select with ⌘ and ⇧ clicks, and move by drag, context menu, Space or VoiceOver, all through the
/// move path the Layout pane uses.
struct IconPaneAppList: View {
    let source: IconPaneSource
    let state: IconPaneState
    let run: (IconPaneCommand) -> Void

    /// Past this many rows, or lines of icons, the list scrolls, so the pane stays on screen.
    static let rowsBeforeScrolling = 12

    var body: some View {
        let content = state.shown
        let focusedApp: String? = if case let .app(id)? = state.focus { id } else { nil }
        PanelListArea(scrollsByCount: rowCount(content) > Self.rowsBeforeScrolling, room: state.room, focusedApp: focusedApp) {
            VStack(alignment: .leading, spacing: ThawSpacing.compact) {
                if content.apps.isEmpty, !state.query.isEmpty {
                    Self.note("No apps match")
                } else {
                    ForEach(content.sections, id: \.self) { section in
                        PanelDropList(title: Text(section.localized)) {
                            IconPaneSectionApps(source: source, state: state, run: run, section: section)
                        } drop: {
                            IconPaneSectionApps.drop(IconPaneArrange.drop($0, before: nil, in: section, content: content), run: run)
                        }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 0) {
                    Self.layoutToggle(state: state)
                    Self.pin(state: state, run: run)
                }
            }
            // A click on an empty spot clears the selection, as in Thaw's Layout.
            .contentShape(Rectangle())
            .onTapGesture {
                state.clearSelection()
            }
        }
    }

    /// The pane's pin, beside the list switch or on a page's title, or in the sidebar's bar.
    static func pin(state: IconPaneState, run: @escaping (IconPaneCommand) -> Void, place: PanelToolPlace = .inline) -> some View {
        PanelPinToggle(isPinned: Binding(get: { state.isPinned }, set: { run(.pin($0)) }), words: .thaw, place: place, isFocused: state.focus == .pin)
    }

    /// The switch between a list and icons, beside the pin.
    static func layoutToggle(state: IconPaneState, place: PanelToolPlace = .inline) -> some View {
        PanelLayoutToggle(
            layout: Binding(get: { state.appListLayout }, set: state.chooseAppListLayout),
            words: .thaw,
            place: place,
            isFocused: state.focus == .layoutSwitch
        )
    }

    private func rowCount(_ content: IconPaneContent) -> Int {
        switch state.appListLayout {
        case .list: content.apps.count
        case .icons: content.sections.map { PanelIconGrid.underIcon.rows(content.apps(in: $0).count) }.reduce(0, +)
        }
    }

    /// A row's own move, as Punkto names it: Hide from Visible, Show from the others.
    static func mainTitle(to target: MenuBarSectionName, count: Int) -> String {
        switch (target == .hidden, count > 1) {
        case (true, true): String(localized: "Hide \(count) Apps")
        case (true, false): String(localized: "Hide")
        case (false, true): String(localized: "Show \(count) Apps")
        case (false, false): String(localized: "Show")
        }
    }

    /// A row's other moves, from its context menu and as VoiceOver actions.
    static func title(to target: MenuBarSectionName) -> String {
        switch target {
        case .visible: String(localized: "Move to Visible")
        case .hidden: String(localized: "Move to Hidden")
        case .alwaysHidden: String(localized: "Move to Always Hidden")
        }
    }

    /// A line in place of apps: none match the filter, or a list is empty.
    static func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(ThawInk.supporting)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
    }
}

/// One section's apps, as rows or icons, with a line saying where to drag apps while it has none. The list under
/// the icon and the sidebar's section cards both show them; a sidebar card leaves an empty section out.
struct IconPaneSectionApps: View {
    let source: IconPaneSource
    let state: IconPaneState
    let run: (IconPaneCommand) -> Void
    let section: MenuBarSectionName
    @Environment(\.thawTextSize) private var textSize

    var body: some View {
        let content = state.shown
        let focusedApp: String? = if case let .app(id)? = state.focus { id } else { nil }
        let apps = content.apps(in: section)
        if apps.isEmpty {
            Self.emptyList(section, noApps: content.apps.isEmpty)
        }
        self.apps(apps, focusedApp: focusedApp, content: content)
    }

    /// Runs a drop's command, with a tap on the trackpad as it lands. A drop turned away and one with nothing to do
    /// both come without a command, so neither taps, as in the Layout window's list.
    static func drop(_ command: IconPaneCommand?, run: (IconPaneCommand) -> Void) -> Bool {
        let landed = perform(command, run: run)
        if landed {
            ThawHaptics.play(.land)
        }
        return landed
    }

    /// Runs command. False without one, so a drag slides back.
    @discardableResult
    static func perform(_ command: IconPaneCommand?, run: (IconPaneCommand) -> Void) -> Bool {
        guard let command else { return false }
        run(command)
        return true
    }

    @ViewBuilder
    private func apps(_ apps: [IconPaneApp], focusedApp: String?, content: IconPaneContent) -> some View {
        switch state.shownLayout {
        case .list:
            ForEach(apps) { app in
                PanelAppRow(name: app.name, actions: actions(for: app, focusedApp: focusedApp, content: content), words: .thaw) {
                    picture(app)
                } accessory: {
                    if app.isLocked {
                        Self.lock.foregroundStyle(ThawInk.supporting)
                    }
                }
                .id(app.id)
            }
        case .icons:
            if !apps.isEmpty {
                let grid = state.iconGrid(textSize: textSize)
                PanelIconGridView(grid: grid, spans: apps.map { grid.span(forPicture: $0.pictureSize) }) {
                    ForEach(apps) { app in
                        let span = grid.span(forPicture: app.pictureSize)
                        PanelAppIcon(name: app.name, actions: actions(for: app, focusedApp: focusedApp, content: content), words: .thaw, grid: grid, span: span) {
                            // A sidebar draws pictures at their own size; under the icon they keep the rows' size.
                            picture(app, box: state.frame?.placement == .sidebar ? grid.pictureBox(span: span) : nil)
                        } badge: {
                            if app.isLocked {
                                Self.lock.font(.system(size: 8)).foregroundStyle(ThawInk.supporting)
                            }
                        }
                        .id(app.id)
                    }
                }
                .padding(.horizontal, ThawSpacing.inset)
                .padding(.vertical, ThawSpacing.hairline)
            }
        }
    }

    /// The app's picture in a row's chip column, or fitted to box.
    private func picture(_ app: IconPaneApp, box: CGSize? = nil) -> some View {
        source.picture(app.item, box)
            .frame(height: box == nil ? PanelMetrics.chip : nil)
            .accessibilityHidden(true)
    }

    /// The lock on a row that can't take its own move. The row's help and hint give the reason.
    private static var lock: some View {
        Image(systemName: "lock.fill").accessibilityHidden(true)
    }

    private func actions(for app: IconPaneApp, focusedApp: String?, content: IconPaneContent) -> PanelAppActions {
        let moving = IconPaneArrange.moving(with: app, selection: state.selection, in: content)
        return PanelAppActions(
            isSelected: state.selection.contains(app.id),
            isFocused: focusedApp == app.id,
            moving: moving.map(\.id),
            moveTitle: IconPaneAppList.mainTitle(to: app.mainTarget, count: moving.count { $0.canGo(to: app.mainTarget) }),
            lockReason: app.lockReason,
            badge: source.badge(app.item),
            otherMoves: IconPaneArrange.otherTargets(of: app, in: content).map { target in
                PanelAppMove(title: IconPaneAppList.title(to: target)) { perform(IconPaneArrange.send(moving, to: target)) }
            },
            select: { perform(state.press(app, kind: $0)) },
            move: { perform(IconPaneArrange.send(moving, to: app.mainTarget)) },
            reorder: { Self.drop(IconPaneArrange.drop($0, before: app, in: app.section, content: content), run: run) },
            nudge: { perform(IconPaneArrange.nudge(app, by: $0, in: content)) },
            dragStarted: { run(.dragStarted(moving.map(\.id))) },
            open: { perform(state.press(app, kind: .replace)) }
        )
    }

    @discardableResult
    private func perform(_ command: IconPaneCommand?) -> Bool {
        Self.perform(command, run: run)
    }

    private static func emptyList(_ section: MenuBarSectionName, noApps: Bool) -> some View {
        let text: LocalizedStringKey = switch section {
        case .visible: noApps ? "No apps found" : "Drag apps here to show their menu bar items."
        case .hidden: "Drag apps here to hide their menu bar items."
        case .alwaysHidden: "Drag apps here to always hide their menu bar items."
        }
        return IconPaneAppList.note(text)
    }
}

extension PanelAppWords {
    static var thaw: Self {
        Self(
            appCount: { Text("\($0) Apps") },
            moveUp: Text("Move Up"),
            moveDown: Text("Move Down"),
            moveLeft: Text("Move Left"),
            moveRight: Text("Move Right"),
            showAsIcons: Text("Show as Icons"),
            showAsList: Text("Show as List"),
            keepOpen: Text("Keep Open"),
            unpinAndClose: Text("Unpin and Close"),
            open: Text("Open")
        )
    }
}
