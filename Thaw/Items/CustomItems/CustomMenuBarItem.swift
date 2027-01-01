//
//  CustomMenuBarItem.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

nonisolated struct CustomMenuBarItem: Codable, Equatable, Identifiable {
    enum Click: String, Codable, CaseIterable {
        case runAction = "action"
        case showMenu = "menu"
    }

    let id: UUID
    /// Which of the fixed helper bundles draws the item, 1 to 4. Nil for an item only the panel shows.
    var slot: Int?
    var name: String
    /// The icon in GroupFolders.Style's stored form.
    var icon: [String: String]
    /// Draws the icon of the app the first action opens, when it has one.
    var usesAppIcon: Bool
    /// Draws the Dock badge of that app, such as an unread count, on the icon.
    var showsAppBadge: Bool
    var click: Click
    var actions: [CustomItemAction]

    /// Visual defaults for a newly created custom item.
    nonisolated struct Appearance: Equatable {
        var icon: [String: String] = ["symbol": CustomMenuBarItem.defaultSymbol]
        var usesAppIcon = false
        var showsAppBadge = true
    }

    init(
        id: UUID = UUID(),
        slot: Int? = nil,
        name: String,
        appearance: Appearance = .init(),
        click: Click = .runAction,
        actions: [CustomItemAction] = []
    ) {
        self.id = id
        self.slot = slot
        self.name = name
        self.icon = appearance.icon
        self.usesAppIcon = appearance.usesAppIcon
        self.showsAppBadge = appearance.showsAppBadge
        self.click = click
        self.actions = actions
    }

    static let defaultSymbol = "star"

    /// A new icon for the panel.
    static func newPanelIcon() -> CustomMenuBarItem {
        CustomMenuBarItem(
            name: String(localized: "Your Items"),
            appearance: .init(icon: ["symbol": "square.grid.2x2"]),
            actions: [CustomItemAction(kind: .panel)]
        )
    }

    /// A new item of a kind that is typed in, still to be filled in.
    static func new(_ kind: CustomItemAction.Kind) -> CustomMenuBarItem {
        let symbol = kind == .link ? "link" : "square.stack.3d.up"
        return CustomMenuBarItem(name: "", appearance: .init(icon: ["symbol": symbol]), actions: [CustomItemAction(kind: kind)])
    }

    /// A new item for an app, file or folder that was picked, named and drawn after it.
    static func opening(_ url: URL, as kind: CustomItemAction.Kind) -> CustomMenuBarItem {
        let name = kind == .app ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
        return CustomMenuBarItem(
            name: name,
            appearance: .init(icon: ["symbol": url.hasDirectoryPath && kind == .file ? "folder" : "doc"], usesAppIcon: kind == .app),
            actions: [CustomItemAction(kind: kind).choosing(url)]
        )
    }

    /// Fields a newer or older build doesn't write keep their defaults, and an action this
    /// build can't read is dropped rather than losing the whole item.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        slot = try container.decodeIfPresent(Int.self, forKey: .slot)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        icon = try container.decodeIfPresent([String: String].self, forKey: .icon) ?? ["symbol": Self.defaultSymbol]
        usesAppIcon = try container.decodeIfPresent(Bool.self, forKey: .usesAppIcon) ?? false
        showsAppBadge = try container.decodeIfPresent(Bool.self, forKey: .showsAppBadge) ?? true
        click = (try? container.decodeIfPresent(Click.self, forKey: .click)) ?? .runAction
        actions = try container.decodeIfPresent([Lenient<CustomItemAction>].self, forKey: .actions)?
            .compactMap(\.value) ?? []
    }

    var slotIdentity: CustomItemSlot? {
        slot.flatMap(CustomItemSlot.init(number:))
    }

    func withSlot(_ slot: Int?) -> CustomMenuBarItem {
        var item = self
        item.slot = slot
        return item
    }

    /// What the item is called: its name, or what it opens while it has none.
    var displayName: String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            return name
        }
        guard let action = runnableActions.first else { return String(localized: "Untitled") }
        if action.kind == .link, action.title.isEmpty, let host = CustomItemActionResolver.link(from: action.target)?.host() {
            return host
        }
        return action.menuTitle
    }

    /// The actions settings show: all of them for a menu, only the first for a click. Others stay
    /// stored for switching back, and never run.
    var activeActions: [CustomItemAction] {
        click == .showMenu ? actions : Array(actions.prefix(1))
    }

    /// The actions that can run, in order: the menu's entries, or the click's one.
    var runnableActions: [CustomItemAction] {
        activeActions.filter(\.isComplete)
    }

    /// Whether all it does is open the panel.
    var isPanelIcon: Bool {
        !actions.isEmpty && actions.allSatisfy { $0.kind == .panel }
    }

    /// The first action that opens an app, whose icon the item can show.
    var appAction: CustomItemAction? {
        activeActions.first { $0.kind == .app && $0.isComplete }
    }

    mutating func replaceAction(_ action: CustomItemAction) {
        guard let index = actions.firstIndex(where: { $0.id == action.id }) else { return }
        actions[index] = action
    }

    /// What the helper draws: the name, the badge, and the menu entries when a click opens a menu.
    func helperDescription(isTemplate: Bool, badge: String? = nil) -> CustomItemDescription {
        CustomItemDescription(
            name: displayName,
            isTemplate: isTemplate,
            menu: click == .showMenu ? runnableActions.map(\.menuTitle) : nil,
            badge: badge
        )
    }

    /// The action a click or a menu choice from the helper asks for. Only an action the
    /// user set up can come back: a click with a menu, or an entry that isn't there, runs nothing.
    func action(forEntry entry: Int?) -> CustomItemAction? {
        let runnable = runnableActions
        switch (click, entry) {
        case (.runAction, nil):
            return runnable.first
        case let (.showMenu, entry?) where runnable.indices.contains(entry):
            return runnable[entry]
        default:
            return nil
        }
    }

    /// Reads the stored list, keeping items whose slot is valid and not already taken.
    static func decodeList(_ data: Data) throws -> [CustomMenuBarItem] {
        var seen = Set<CustomItemSlot>()
        return try JSONDecoder().decode([Lenient<CustomMenuBarItem>].self, from: data)
            .compactMap(\.value)
            .filter { $0.slotIdentity.map { seen.insert($0).inserted } ?? false }
    }
}

nonisolated struct CustomItemAction: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case app, file, link, shortcut
        /// Opens the panel with all of the user's items, for an item in the menu bar.
        case panel
    }

    let id: UUID
    var kind: Kind
    /// A bundle identifier for an app, a path for a file or folder, a link, or a Shortcut's name.
    var target: String
    /// Where an app was when it was picked, used when its bundle identifier finds nothing.
    var path: String?
    /// The menu entry's text; empty shows a name made from the target.
    var title: String

    init(id: UUID = UUID(), kind: Kind, target: String = "", path: String? = nil, title: String = "") {
        self.id = id
        self.kind = kind
        self.target = target
        self.path = path
        self.title = title
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try container.decode(Kind.self, forKey: .kind)
        target = try container.decodeIfPresent(String.self, forKey: .target) ?? ""
        path = try container.decodeIfPresent(String.self, forKey: .path)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
    }

    /// Apps by bundle identifier with the path as a fallback, files by path, so an export works on another Mac.
    func choosing(_ url: URL) -> CustomItemAction {
        var chosen = self
        let path = url.path(percentEncoded: false)
        chosen.target = kind == .app ? Bundle(url: url)?.bundleIdentifier ?? "" : path
        chosen.path = kind == .app ? path : nil
        return chosen
    }

    private var trimmedTarget: String {
        target.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isComplete: Bool {
        switch kind {
        case .app: !trimmedTarget.isEmpty || !(path ?? "").isEmpty
        case .file, .shortcut: !trimmedTarget.isEmpty
        case .link: CustomItemActionResolver.link(from: target) != nil
        case .panel: true
        }
    }

    var menuTitle: String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            return title
        }
        switch kind {
        case .app:
            if let path, !path.isEmpty {
                return URL(filePath: path).deletingPathExtension().lastPathComponent
            }
            return trimmedTarget
        case .file:
            return URL(filePath: trimmedTarget).lastPathComponent
        case .link, .shortcut:
            return trimmedTarget
        case .panel:
            return String(localized: "Your Items")
        }
    }
}

/// Decodes to nil instead of failing the list around it.
nonisolated struct Lenient<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}
