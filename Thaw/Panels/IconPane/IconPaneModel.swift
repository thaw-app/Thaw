//
//  IconPaneModel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// One row of the pane's bar list: an app with all of its items, or one of macOS's own items.
/// macOS 27 hides an app's items together, so the row moves them together.
nonisolated struct IconPaneApp: Identifiable, Equatable {
    let id: String
    let name: String
    let section: MenuBarSectionName
    /// The item whose picture the row shows.
    let item: MenuBarItem
    /// The app's items and any grouped with them, as one move takes them.
    let itemIDs: [String]
    /// The sections the row can be in, its own included, top to bottom as the pane lists them.
    let choices: [MenuBarSectionName]
    /// Whether the row can change place inside its own section.
    let canReorder: Bool
    /// Why the row can't go to its main target, when it can't.
    let lockReason: String?
    /// The picture's own size, which sets how many cells it takes in a sidebar's icon grid. Nil for one cell.
    var pictureSize: CGSize?

    var isLocked: Bool {
        lockReason != nil
    }

    /// Where the row's own action and Space send it, as Layout's checkbox does: Visible to Hidden,
    /// the others back to Visible.
    var mainTarget: MenuBarSectionName {
        section == .visible ? .hidden : .visible
    }

    func canGo(to target: MenuBarSectionName) -> Bool {
        target != section && choices.contains(target)
    }

    /// One row per third-party app, by bundle ID, and one per Apple item, since macOS places those one by one.
    static func key(for item: MenuBarItem) -> String {
        guard !item.tag.isSystemItem, let bundleID = item.tag.namespace.bundleIdentifier else {
            return item.uniqueIdentifier
        }
        return bundleID
    }

    /// The bar's apps, section by section and left to right, with Thaw's icon but not its dividers. The choices are
    /// the sections the move path would take the row to, checked against the same snapshot it checks.
    static func apps(
        in sections: [MenuBarSectionName: [MenuBarItem]],
        snapshot: LayoutBatchMoveSnapshot,
        name: ([MenuBarItem]) -> String,
        lockReason: (MenuBarItem, MenuBarSectionName) -> String?
    ) -> [IconPaneApp] {
        var keys = [String]()
        var rows = [String: (section: MenuBarSectionName, items: [MenuBarItem])]()
        for section in MenuBarSectionName.allCases {
            for item in sections[section] ?? [] where !item.isControlItem || item.tag.matchesVisibleControlItem {
                let key = key(for: item)
                if rows[key] == nil {
                    keys.append(key)
                    rows[key] = (section, [])
                }
                rows[key]?.items.append(item)
            }
        }
        return keys.compactMap { key in
            guard let row = rows[key], let first = row.items.first else { return nil }
            let itemIDs = movedIDs(for: row.items, in: snapshot)
            let accepts = { (target: MenuBarSectionName) in
                let move = LayoutBatchMove(itemIDs: itemIDs, section: target, placement: LayoutItemVisibility.placement(for: target))
                return (try? move.plan(in: snapshot).get()) != nil
            }
            let choices = MenuBarSectionName.allCases.filter { target in
                snapshot.sections[target] != nil && (target == row.section || accepts(target))
            }
            return IconPaneApp(
                id: key,
                name: name(row.items),
                section: row.section,
                item: first,
                itemIDs: itemIDs,
                choices: choices,
                canReorder: accepts(row.section),
                lockReason: choices.contains(row.section == .visible ? .hidden : .visible) ? nil : lockReason(first, row.section)
            )
        }
    }

    /// The items with every member of their groups, left to right, since the move path takes a group only whole.
    private static func movedIDs(for items: [MenuBarItem], in snapshot: LayoutBatchMoveSnapshot) -> [String] {
        let own = items.map(\.uniqueIdentifier)
        var moved = Set(own)
        for id in own {
            if let group = snapshot.entry(id)?.groupID {
                moved.formUnion(snapshot.members(ofGroup: group))
            }
        }
        let ordered = MenuBarSectionName.allCases.flatMap { snapshot.sections[$0] ?? [] }.map(\.id).filter(moved.contains)
        return ordered + own.filter { !ordered.contains($0) }
    }
}

/// What the pane shows: the bar's apps by section, the readouts, section toggles, tools, profiles and app commands.
nonisolated struct IconPaneContent: Equatable {
    /// An item's names as Search matches them: its own, or the one the person gave it, and its app's.
    struct ItemNames: Hashable {
        let displayName: String
        let ownerName: String
        /// The item's own name when the person gave it another, so it still finds the item.
        var originalName = ""
    }

    enum Device: Hashable {
        case microphone, camera
    }

    struct Readout: Hashable {
        let title: String
        let device: Device

        var systemImage: String {
            device == .microphone ? "mic.fill" : "video.fill"
        }
    }

    struct SectionToggle: Hashable {
        let name: MenuBarSectionName
        let isHidden: Bool
        /// False while another setting decides the section's visibility.
        let isEnabled: Bool
        let shortcut: String?

        var title: String {
            IconPaneContent.sectionToggleTitle(isHidden: isHidden, name: name)
        }

        var systemImage: String {
            isHidden ? "eye" : "eye.slash"
        }
    }

    struct Profile: Hashable, Identifiable {
        let id: UUID
        let name: String
        let isActive: Bool
    }

    /// The sections the pane lists, top to bottom: Visible, Hidden, and Always Hidden while it is on.
    var sections: [MenuBarSectionName] = [.visible, .hidden]
    var apps = [IconPaneApp]()
    /// Each listed item's names by item ID, read with the rest so a filter never reads the app.
    var itemNames = [String: ItemNames]()
    /// The bar as the move path read it for the rows, so a drop or a step lands beside the row it was meant for.
    var snapshot = LayoutBatchMoveSnapshot(sections: [:])
    /// The Dock badges of the hidden apps, by app ID. Empty while a filter narrows the list.
    var badges = [String: String]()
    /// What is listening or watching right now.
    var readouts = [Readout]()
    var sectionToggles = [SectionToggle]()
    var searchShortcut: String?
    /// The swap bar switch's state, or nil where the pane leaves the switch out.
    var swapBar: Bool?
    /// Whether the shown and hidden items are swapped, and whether Zen Mode is on, for the sidebar's switches that do
    /// there what the swap bar would. Nil where the pane leaves a switch out.
    var swapped: Bool?
    var zenMode: Bool?
    /// Why Zen Mode is on, said under its switch. Nil while it is off.
    var zenModeCause: ZenModeCause?
    var profiles = [Profile]()
    /// While a profile is being applied, the other profiles can't be chosen.
    var isApplyingProfile = false
    var offersUpdates = false
    /// Whether an update was found that hasn't been installed or skipped, which the sidebar's More button marks.
    var updateAvailable = false

    /// The apps in section, left to right.
    func apps(in section: MenuBarSectionName) -> [IconPaneApp] {
        apps.filter { $0.section == section }
    }

    /// The hidden apps with a badge, which the sidebar lists first.
    var appsNeedingAttention: [IconPaneApp] {
        apps.filter { $0.section != .visible && badges[$0.id] != nil }
    }

    /// Opens the item of a Needs Attention row. Nil for any other row.
    func attentionCommand(of target: IconPaneTarget) -> IconPaneCommand? {
        attentionApp(of: target).map { .openItem($0.item) }
    }

    /// What VoiceOver calls a Needs Attention row: the app and its badge. Nil for any other row.
    func attentionName(of target: IconPaneTarget) -> String? {
        attentionApp(of: target).map { "\($0.name), \(badges[$0.id] ?? "")" }
    }

    private func attentionApp(of target: IconPaneTarget) -> IconPaneApp? {
        guard case let .attention(id) = target else { return nil }
        return appsNeedingAttention.first { $0.id == id }
    }

    /// The content with each app's pictureSize.
    func measured(by pictureSize: (MenuBarItem) -> CGSize?) -> IconPaneContent {
        var content = self
        for index in content.apps.indices {
            content.apps[index].pictureSize = pictureSize(content.apps[index].item)
        }
        return content
    }

    /// Only the microphone names an app: no public API says who holds a camera.
    static func readouts(for activity: RecordingActivity) -> [Readout] {
        var readouts = activity.microphoneUsers.map {
            Readout(title: String(localized: "Microphone: \($0.name)"), device: .microphone)
        }
        if activity.isCameraInUse {
            readouts.append(Readout(title: String(localized: "Camera in Use"), device: .camera))
        }
        return readouts
    }

    /// Holding Option turns Quit into Restart.
    static func quitTitle(optionDown: Bool) -> String {
        optionDown ? String(localized: "Restart \(Constants.displayName)") : String(localized: "Quit \(Constants.displayName)")
    }

    /// Spelled out rather than composed so each title is a fixed key for translators.
    static func sectionToggleTitle(isHidden: Bool, name: MenuBarSectionName) -> String {
        switch (isHidden, name) {
        case (true, .hidden):
            String(localized: "Show Hidden Items")
        case (false, .hidden):
            String(localized: "Hide Hidden Items")
        case (true, .alwaysHidden):
            String(localized: "Show Always Hidden Items")
        case (false, .alwaysHidden):
            String(localized: "Hide Always Hidden Items")
        case (true, .visible):
            String(localized: "Show Visible Items")
        case (false, .visible):
            String(localized: "Hide Visible Items")
        }
    }
}

/// What the pane can ask for. The pane handles pin, the layout, move, undo, folds, drags, its menus and openItem
/// itself and hands the rest to its source.
nonisolated enum IconPaneCommand: Equatable {
    /// Pins the pane open, or unpins and closes it.
    case pin(Bool)
    case chooseLayout(PanelAppListLayout)
    /// Moves run one after another, with each moved item's app named for a refusal.
    case move([LayoutBatchMove], names: [String: String])
    /// Takes back the last move made in the pane.
    case undo
    /// Folds a sidebar card to its header, or opens it.
    case fold(IconPaneCard)
    /// A drag of these apps began in the pane.
    case dragStarted([String])
    /// A drag rested on a folded card long enough to open it until the drag ends.
    case holdOpen(IconPaneCard)
    /// Opens the sidebar's More menu under its button.
    case more
    /// Opens the sidebar's Profiles menu under its row.
    case profilesMenu
    case toggleSection(MenuBarSectionName)
    case search
    /// Opens an item as Search's Return does.
    case openItem(MenuBarItem)
    case setSwapBar(Bool)
    /// Trades the shown and hidden items, or trades them back, as the swap bar's Swap does.
    case toggleSwap
    case toggleZenMode
    case applyProfile(UUID)
    case whatsNew
    case settings
    case checkForUpdates
    case support
    case quit
    case restart

    /// A move and the switches keep the pane open so the bar can be watched as it changes, and pinned, so do a section's
    /// switch and a profile. Opening an item closes it as Search closes, unless pinned, which IconPane.openItem decides.
    func closesPane(pinned: Bool) -> Bool {
        switch self {
        case .chooseLayout, .move, .undo, .setSwapBar, .toggleSwap, .toggleZenMode, .fold, .dragStarted, .holdOpen, .more, .profilesMenu: false
        case let .pin(isPinned): !isPinned
        case .toggleSection, .applyProfile: !pinned
        default: true
        }
    }
}

/// The page shown in place of the pane's main content.
nonisolated enum IconPanePage: Equatable {
    case profiles
}

/// A sidebar card that folds: one per section. The raw values are stored settings: don't rename them.
nonisolated enum IconPaneCard: String, CaseIterable, Hashable {
    case visible
    case hidden
    case alwaysHidden

    init(_ section: MenuBarSectionName) {
        self = switch section {
        case .visible: .visible
        case .hidden: .hidden
        case .alwaysHidden: .alwaysHidden
        }
    }

    /// The section the card lists.
    var section: MenuBarSectionName {
        switch self {
        case .visible: .visible
        case .hidden: .hidden
        case .alwaysHidden: .alwaysHidden
        }
    }

    var title: String {
        section.localizedName
    }

    var systemImage: String {
        switch self {
        case .visible: "eye"
        case .hidden: "eye.slash"
        case .alwaysHidden: "eye.slash.circle"
        }
    }

    /// What VoiceOver calls the card's header.
    func spokenName(isFolded: Bool) -> String {
        isFolded
            ? String(localized: "\(title), collapsed", comment: "VoiceOver name of a folded card in the Thaw icon's sidebar.")
            : String(localized: "\(title), expanded", comment: "VoiceOver name of an open card in the Thaw icon's sidebar.")
    }
}

/// Where the pane opens.
nonisolated enum IconPanePlacement {
    /// Holds back a reopen by the same click that closed the pane, as a second click on a menu's item closes it.
    static let reopenGuard: TimeInterval = 0.5

    /// The frame the pane opens under: the item's own when the click landed on it or there was no click,
    /// else the click's spot on the bottom edge of its screen's menu bar, as a mirrored bar's icon has no frame of its own.
    static func anchor(
        itemFrame: CGRect?,
        click: CGPoint?,
        screens: [CGRect],
        menuBarHeight: (CGRect) -> CGFloat
    ) -> CGRect? {
        let itemOnScreen = itemFrame.flatMap { frame in
            !frame.isEmpty && screens.contains(where: { $0.intersects(frame) }) ? frame : nil
        }
        guard let click else { return itemOnScreen }
        guard let screen = screens.first(where: { $0.minX <= click.x && click.x < $0.maxX && $0.minY <= click.y && click.y <= $0.maxY }) else {
            return itemOnScreen
        }
        if let itemOnScreen, screen.intersects(itemOnScreen), itemOnScreen.minX <= click.x, click.x <= itemOnScreen.maxX {
            return itemOnScreen
        }
        return CGRect(x: click.x, y: screen.maxY - menuBarHeight(screen), width: 0, height: 0)
    }

    static func allowsReopen(at now: Date, closedByClickAt closed: Date?) -> Bool {
        guard let closed else { return true }
        return now.timeIntervalSince(closed) >= reopenGuard
    }
}

nonisolated extension PanelAppListLayout {
    /// How the apps show: while search has text, a sidebar names its results in rows, whatever the layout.
    func shown(inSidebar: Bool, query: String) -> Self {
        inSidebar && !query.isEmpty ? .list : self
    }
}
