//
//  IconPaneKeys.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// The keys the pane answers. Enter, for Return and Enter, opens an app's item and activate, for Space, flips it.
nonisolated enum IconPaneKey: Equatable {
    case up, down, left, right, enter, activate, escape, settings, quit, undo

    private static let plain: [UInt16: Self] = [
        53: .escape,
        126: .up,
        125: .down,
        123: .left,
        124: .right,
        36: .enter,
        76: .enter,
        49: .activate,
    ]

    /// ⌘, opens Settings, ⌘Q quits and ⌘Z undoes the last move.
    private static let command: [UInt16: Self] = [
        43: .settings,
        12: .quit,
        6: .undo,
    ]

    /// The rest work only without ⌘.
    init?(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        guard let key = (modifiers.contains(.command) ? Self.command : Self.plain)[keyCode] else { return nil }
        self = key
    }
}

/// What a key does in the pane.
nonisolated enum IconPaneKeyResult: Equatable {
    /// The keyboard's row. On an app, the app is selected too, as in Punkto's panel.
    case focus(IconPaneTarget?)
    case perform(IconPaneCommand)
    case page(IconPanePage?, focus: IconPaneTarget?)
    case clearSelection
    case close
    /// Return in the sidebar's search, with no match to open.
    case refuse
    /// Not the pane's key: it goes on to whichever control has focus.
    case pass
}

/// Where the keyboard goes, worked out from what the pane shows.
nonisolated enum IconPaneKeys {
    /// The rows the arrow keys move through, top to bottom. Readouts and turned-off toggles are skipped. folded is
    /// the sidebar's folded cards, or nil under the icon, where the pane has no cards. In the sidebar the search field
    /// comes first, then the apps that need attention, each card's header comes before its rows, a folded card's rows are skipped, and the bar's buttons
    /// come last, left to right, the selection's while apps are selected.
    static func targets(content: IconPaneContent, page: IconPanePage?, folded: Set<IconPaneCard>? = nil, selection: LayoutSelection = LayoutSelection()) -> [IconPaneTarget] {
        if page == .profiles {
            return [.back] + content.profiles.map { .profile($0.id) }
        }
        let toggles = content.sectionToggles.filter(\.isEnabled).map { IconPaneTarget.section($0.name) }
        var targets: [IconPaneTarget] = if let folded {
            [.search] + content.appsNeedingAttention.map { .attention($0.id) } + content.sections.flatMap { section in
                let card = IconPaneCard(section)
                let apps = folded.contains(card) ? [] : content.apps(in: section).map { IconPaneTarget.app($0.id) }
                return [.card(card)] + toggles.filter { $0 == .section(section) } + apps
            }
        } else {
            content.apps.map { .app($0.id) } + toggles + [.search]
        }
        targets += switches(in: content, inSidebar: folded != nil)
        if !content.profiles.isEmpty {
            targets.append(.profiles)
        }
        if folded != nil {
            return targets + barTargets(content: content, selection: selection)
        }
        targets += [.whatsNew, .settings]
        if content.offersUpdates {
            targets.append(.checkForUpdates)
        }
        return targets + [.support, .quit]
    }

    /// The switches among the tools, top to bottom. The sidebar can swap and turn on Zen Mode itself, so it has those
    /// where the pane under the icon has the switch that shows the swap bar.
    static func switches(in content: IconPaneContent, inSidebar: Bool) -> [IconPaneTarget] {
        let switches: [(IconPaneTarget, Bool?)] = inSidebar
            ? [(.swap, content.swapped), (.zenMode, content.zenMode)]
            : [(.swapBar, content.swapBar)]
        return switches.compactMap { $0.1 == nil ? nil : $0.0 }
    }

    /// The next row, wrapping round as a menu does. From nowhere, Down starts at the top and Up at the bottom.
    static func step(from focus: IconPaneTarget?, by offset: Int, in targets: [IconPaneTarget]) -> IconPaneTarget? {
        guard !targets.isEmpty else { return nil }
        guard let focus, let index = targets.firstIndex(of: focus) else {
            return offset > 0 ? targets.first : targets.last
        }
        return targets[(index + offset % targets.count + targets.count) % targets.count]
    }

    /// Pane state consulted while resolving a key press.
    struct Context {
        var focus: IconPaneTarget?
        var content: IconPaneContent
        var page: IconPanePage?
        var optionDown = false
        var selection = LayoutSelection()
        var layout: PanelAppListLayout = .list
        var grid: PanelIconGrid = .underIcon
        var folded: Set<IconPaneCard>?
        var query = ""
        var pinned = false
    }

    /// What key does. Query is what's typed to filter the apps, which content already shows filtered.
    static func result(for key: IconPaneKey, in context: Context) -> IconPaneKeyResult {
        let shown = context.layout.shown(inSidebar: context.folded != nil, query: context.query)
        let flags = PaneFlags(optionDown: context.optionDown, layout: context.layout, pinned: context.pinned, inSidebar: context.folded != nil)
        return switch key {
        case .escape:
            escape(focus: context.focus, page: context.page, selection: context.selection)
        case .down, .up:
            .focus(vertical(down: key == .down, in: context, layout: shown))
        case .left, .right:
            if shown == .icons {
                along(right: key == .right, focus: context.focus, apps: gridApps(of: context.focus, in: context.content, folded: context.folded))
            } else {
                sideways(right: key == .right, focus: context.focus, content: context.content, selection: context.selection)
            }
        case .enter:
            enter(focus: context.focus, content: context.content, selection: context.selection, folded: context.folded, query: context.query, flags: flags)
        case .activate:
            activate(focus: context.focus, content: context.content, selection: context.selection, flags: flags)
        case .settings:
            .perform(.settings)
        case .quit:
            .perform(context.optionDown ? .restart : .quit)
        case .undo:
            .perform(.undo)
        }
    }

    /// Escape clears a selection first, as in Punkto's panel, then leaves a page, then closes.
    private static func escape(focus: IconPaneTarget?, page: IconPanePage?, selection: LayoutSelection) -> IconPaneKeyResult {
        if page != nil {
            return .page(nil, focus: focus == nil ? nil : .profiles)
        }
        if case .app = focus {
            return .clearSelection
        }
        return selection.isEmpty ? .close : .clearSelection
    }

    /// Up and Down. Among icons on grid they keep the column, a row up or down, and leave the grid past its top or
    /// bottom.
    private static func vertical(
        down: Bool,
        in context: Context,
        layout: PanelAppListLayout
    ) -> IconPaneTarget? {
        let targets = targets(content: context.content, page: context.page, folded: context.folded, selection: context.selection)
        let apps = gridApps(of: context.focus, in: context.content, folded: context.folded)
        guard layout == .icons, context.page == nil, case let .app(id)? = context.focus,
              let index = apps.firstIndex(where: { $0.id == id })
        else { return step(from: context.focus, by: down ? 1 : -1, in: targets) }
        let lists = context.folded == nil ? context.content.sections.map { context.content.apps(in: $0) } : [apps]
        let offset = context.grid.verticalStep(from: index, down: down, spans: lists.map { $0.map { context.grid.span(forPicture: $0.pictureSize) } })
        if offset != 0 {
            return .app(apps[index + offset].id)
        }
        let edge = down ? apps.last : apps.first
        return step(from: edge.map { .app($0.id) }, by: down ? 1 : -1, in: targets)
    }

    /// The icons the arrow keys move among from focus: every list's under the icon, where Up and Down cross
    /// from one list to the next, and only its own card's in the sidebar, where a header lies between.
    private static func gridApps(of focus: IconPaneTarget?, in content: IconPaneContent, folded: Set<IconPaneCard>?) -> [IconPaneApp] {
        guard folded != nil, case let .app(id)? = focus, let app = content.apps.first(where: { $0.id == id }) else {
            return content.apps
        }
        return content.apps(in: app.section)
    }

    /// Left and Right among icons: the app before or after, stopping at the ends, as in Punkto's panel.
    private static func along(right: Bool, focus: IconPaneTarget?, apps: [IconPaneApp]) -> IconPaneKeyResult {
        guard case let .app(id)? = focus, let index = apps.firstIndex(where: { $0.id == id }) else { return .pass }
        let next = min(max(index + (right ? 1 : -1), 0), apps.count - 1)
        return .focus(.app(apps[next].id))
    }

    /// Left and Right in the list move the focused app, with the selection it's in, to the section before or
    /// after its own, and stop at the ends.
    private static func sideways(right: Bool, focus: IconPaneTarget?, content: IconPaneContent, selection: LayoutSelection) -> IconPaneKeyResult {
        guard case let .app(id)? = focus, let app = content.apps.first(where: { $0.id == id }),
              let index = app.choices.firstIndex(of: app.section)
        else { return .pass }
        let next = index + (right ? 1 : -1)
        guard app.choices.indices.contains(next),
              let command = IconPaneArrange.send(IconPaneArrange.moving(with: app, selection: selection, in: content), to: app.choices[next])
        else { return .focus(focus) }
        return .perform(command)
    }

    /// Return on an app opens its item, as Search's Return does, in both placements. Elsewhere it presses the row,
    /// unless the sidebar's search has the say.
    private static func enter(focus: IconPaneTarget?, content: IconPaneContent, selection: LayoutSelection, folded: Set<IconPaneCard>?, query: String, flags: PaneFlags) -> IconPaneKeyResult {
        if case let .app(id)? = focus {
            return content.apps.first { $0.id == id }.map { .perform(.openItem($0.item)) } ?? .focus(focus)
        }
        if let folded, let searched = sidebarReturn(content: content, folded: folded, query: query) {
            return searched
        }
        guard focus != nil else { return .pass }
        return activate(focus: focus, content: content, selection: selection, flags: flags)
    }

    /// Return off an app in the sidebar, where the typing goes to its search field: once something is typed it opens
    /// the only match's item, and with no match it is refused. Nil where Return presses the row.
    private static func sidebarReturn(content: IconPaneContent, folded: Set<IconPaneCard>, query: String) -> IconPaneKeyResult? {
        guard !query.isEmpty else { return nil }
        let matches = content.apps.filter { !folded.contains(IconPaneCard($0.section)) }
        guard let first = matches.first else { return .refuse }
        // Among several, the first is chosen, and the next Return opens it.
        return matches.count == 1 ? .perform(.openItem(first.item)) : .focus(.app(first.id))
    }

    /// What the rows whose command depends on the pane read: Option for Quit, the layout, the pin and the placement.
    private struct PaneFlags {
        let optionDown: Bool
        let layout: PanelAppListLayout
        let pinned: Bool
        let inSidebar: Bool
    }

    /// Space flips the selection, or the focused app, between shown and hidden. The selection bar's buttons move the
    /// selection or clear it. Elsewhere it presses the row.
    private static func activate(focus: IconPaneTarget?, content: IconPaneContent, selection: LayoutSelection, flags: PaneFlags) -> IconPaneKeyResult {
        let apps: [IconPaneApp]
        switch focus {
        case let .app(id)?:
            guard let app = content.apps.first(where: { $0.id == id }) else { return .focus(focus) }
            apps = IconPaneArrange.moving(with: app, selection: selection, in: content)
        case nil where !selection.isEmpty:
            apps = IconPaneArrange.selected(selection, in: content)
        case let .destination(section)?:
            return IconPaneArrange.send(IconPaneArrange.selected(selection, in: content), to: section).map(IconPaneKeyResult.perform) ?? .focus(focus)
        case .deselectAll?:
            return .clearSelection
        case let focus?:
            return activate(focus, content: content, flags: flags)
        case nil:
            return .pass
        }
        return IconPaneArrange.flip(apps).map(IconPaneKeyResult.perform) ?? .focus(focus)
    }

    /// A press on any row but an app. The sidebar's search field takes typing, so a press there does nothing.
    private static func activate(_ focus: IconPaneTarget, content: IconPaneContent, flags: PaneFlags) -> IconPaneKeyResult {
        if focus == .search, flags.inSidebar { return .focus(focus) }
        if let command = focus.fixedCommand ?? content.attentionCommand(of: focus) ?? command(of: focus, flags: flags) {
            return .perform(command)
        }
        switch focus {
        case let .section(name):
            return .perform(.toggleSection(name))
        case let .card(card):
            return .perform(.fold(card))
        case .swapBar:
            return .perform(.setSwapBar(!(content.swapBar ?? false)))
        case let .profile(id):
            guard let profile = content.profiles.first(where: { $0.id == id }), canApply(profile, in: content) else { return .focus(focus) }
            return .perform(.applyProfile(id))
        case .profiles:
            return flags.inSidebar ? .perform(.profilesMenu) : .page(.profiles, focus: .back)
        case .back:
            return .page(nil, focus: .profiles)
        default:
            // Apps, which the caller handles.
            return .focus(focus)
        }
    }

    /// The command of a row that reads the pane: the list switch, the pin and Quit.
    private static func command(of focus: IconPaneTarget, flags: PaneFlags) -> IconPaneCommand? {
        switch focus {
        case .layoutSwitch: .chooseLayout(flags.layout == .list ? .icons : .list)
        case .pin: .pin(!flags.pinned)
        case .quit: flags.optionDown ? .restart : .quit
        default: nil
        }
    }

    /// A profile already active, or any while one is being applied, stays as it is.
    static func canApply(_ profile: IconPaneContent.Profile, in content: IconPaneContent) -> Bool {
        !profile.isActive && !content.isApplyingProfile
    }

    /// What VoiceOver says when the arrow keys land on a row, since they move the pane's focus and not VoiceOver's.
    /// A card's header says whether the card is folded; the list switch and the pin say what they do now.
    static func spokenName(
        of target: IconPaneTarget,
        content: IconPaneContent,
        optionDown: Bool,
        folded: Set<IconPaneCard> = [],
        layout: PanelAppListLayout = .list,
        pinned: Bool = false
    ) -> String? {
        if target == .zenMode, let cause = content.zenModeCause {
            return String(
                localized: "Zen Mode, \(String(localized: cause.explanation))",
                comment: "VoiceOver name of the Zen Mode switch in the Thaw icon's pane while it is on: the switch and why it is on."
            )
        }
        if let name = target.fixedName ?? content.attentionName(of: target) {
            return name
        }
        switch target {
        case let .card(card):
            return card.spokenName(isFolded: folded.contains(card))
        case .layoutSwitch:
            return layout == .list ? String(localized: "Show as Icons") : String(localized: "Show as List")
        case .pin:
            return pinned ? String(localized: "Unpin and Close") : String(localized: "Keep Open")
        case .more:
            return IconPaneMoreMenu.name(updateAvailable: content.updateAvailable)
        case let .app(id):
            return content.apps.first { $0.id == id }.map { app in
                String(
                    localized: "\(app.name), \(app.section.localizedName)",
                    comment: "VoiceOver name of an app in the Thaw icon's pane: the app and the section it is in."
                )
            }
        case let .section(name):
            return content.sectionToggles.first { $0.name == name }?.title
        case let .profile(id):
            return content.profiles.first { $0.id == id }?.name
        default:
            // Quit, the one row left.
            return IconPaneContent.quitTitle(optionDown: optionDown)
        }
    }
}
