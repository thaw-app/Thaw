//
//  CustomMenuBarItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// What a helper's notification asks for. Read as numbers only; the items decide what they mean.
nonisolated struct CustomItemRequest: Equatable {
    let item: Int
    let entry: Int?

    init(item: Int, entry: Int?) {
        self.item = item
        self.entry = entry
    }

    init?(userInfo: [AnyHashable: Any]?) {
        guard let item = userInfo?["item"] as? Int else { return nil }
        if let raw = userInfo?["entry"] {
            guard let entry = raw as? Int else { return nil }
            self.entry = entry
        } else {
            entry = nil
        }
        self.item = item
    }
}

/// Any process can post the helpers' notification, so a request only picks among the user's actions
/// and never says what to open.
@MainActor
@Observable
final class CustomMenuBarItems {
    /// Exported with the settings: apps are kept by bundle identifier and files by path, so they carry over.
    static nonisolated let storeKey = "CustomMenuBarItems"

    private(set) var items: [CustomMenuBarItem]

    /// Set in the settings process, where the app saves the items and runs their helpers.
    @ObservationIgnored var remote: LayoutRemote?

    @ObservationIgnored let launcher: ExtraHelperLauncher<CustomItemSlot>
    @ObservationIgnored var runner = CustomItemActionRunner()
    /// The Dock badge of the app with a bundle identifier.
    @ObservationIgnored var badgeLabel: (String) -> String? = { _ in nil }
    /// The badge each slot's helper was last given, so a new count rewrites only that item.
    @ObservationIgnored private var shownBadges: [Int: String] = [:]
    @ObservationIgnored private var badgeTask: Task<Void, Never>?
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let announce: (Notification.Name) -> Void
    @ObservationIgnored private var chosenObserver: (any NSObjectProtocol)?
    @ObservationIgnored private(set) var isStarted = false
    @ObservationIgnored private let log = DiagLog(category: "CustomMenuBarItems")

    init(
        launcher: ExtraHelperLauncher<CustomItemSlot> = ExtraHelperLauncher(logCategory: "CustomMenuBarItems"),
        folder: URL = CustomItemSlot.folder,
        announce: @escaping (Notification.Name) -> Void = { name in
            DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
        }
    ) {
        self.launcher = launcher
        self.folder = folder
        self.announce = announce
        items = Defaults.store.data(forKey: Self.storeKey).flatMap { try? CustomMenuBarItem.decodeList($0) } ?? []
    }

    isolated deinit {
        badgeTask?.cancel()
    }

    var canAdd: Bool {
        freeSlot != nil
    }

    private var freeSlot: Int? {
        CustomItemSlot.numbers.first { number in !items.contains { $0.slot == number } }
    }

    /// Starts a helper for each item and listens for clicks. markKnown keeps a new item out of New Items.
    func start(controller: (any StandInSectionControlling)?, markKnown: ((String) -> Void)?) {
        guard !isStarted else { return }
        isStarted = true
        launcher.controller = controller
        launcher.markKnown = markKnown
        StandInSpacingRestart.customItemLauncher = launcher
        chosenObserver = DistributedNotificationCenter.default().addObserver(
            forName: CustomItemSlot.chosenNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let request = CustomItemRequest(userInfo: notification.userInfo)
            MainActor.assumeIsolated {
                guard let request else { return }
                self?.handle(request)
            }
        }
        for item in items {
            show(item)
        }
    }

    @discardableResult
    func add() -> CustomMenuBarItem? {
        guard let slot = freeSlot else { return nil }
        if let remote {
            remote.send(.customItems(.add))
            return nil
        }
        let item = CustomMenuBarItem(slot: slot, name: String(localized: "Untitled"), actions: [CustomItemAction(kind: .app)])
        items.append(item)
        persist()
        show(item, in: .visible)
        return item
    }

    /// Saves an edited item; its slot stays the one it was given.
    func update(_ item: CustomMenuBarItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var updated = item
        updated.slot = items[index].slot
        guard items[index] != updated else { return }
        items[index] = updated
        if let remote {
            remote.send(.customItems(.update(updated)))
            return
        }
        persist()
        publish(updated)
    }

    /// Changes the item as it is stored now: a view's copy goes stale after its first change, so a
    /// control that makes two in a row would undo the first.
    func edit(_ id: UUID, _ change: (inout CustomMenuBarItem) -> Void) {
        guard var item = items.first(where: { $0.id == id }) else { return }
        change(&item)
        update(item)
    }

    func remove(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: index)
        if let remote {
            remote.send(.customItems(.remove(id)))
            return
        }
        persist()
        guard let slot = item.slotIdentity else { return }
        forgetCustomName(of: slot)
        guard isStarted else { return }
        shownBadges[slot.number] = nil
        launcher.stop(slot)
        try? FileManager.default.removeItem(at: slot.descriptionFile(in: folder))
        try? FileManager.default.removeItem(at: slot.imageFile(in: folder))
    }

    /// Runs the action a helper asked for, when the item and the entry are ones the user set up.
    @discardableResult
    func handle(_ request: CustomItemRequest) -> Bool {
        guard let item = items.first(where: { $0.slot == request.item }),
              let action = item.action(forEntry: request.entry)
        else {
            log.info("Ignored a request for item \(request.item), entry \(String(describing: request.entry))")
            return false
        }
        guard runner.run(action) else {
            log.error("Item \(request.item) could not find what its \(action.kind.rawValue) action opens")
            return false
        }
        return true
    }

    /// The app whose Dock badge the item shows, when it opens one and its switch is on.
    func badgeApp(for item: CustomMenuBarItem) -> String? {
        guard item.showsAppBadge, let action = item.appAction else { return nil }
        let target = action.target.trimmingCharacters(in: .whitespacesAndNewlines)
        if !target.isEmpty {
            return target
        }
        return runner.resolver.application(for: action).flatMap { Bundle(url: $0)?.bundleIdentifier }
    }

    var badgeApps: Set<String> {
        Set(items.compactMap(badgeApp(for:)))
    }

    /// The app whose badge an item of this bundle shows: the bundle's own, or for one of these items the
    /// app it opens, if any.
    func badgeOwner(ofBundleID bundleID: String) -> String? {
        guard let slot = CustomItemSlot(bundleIdentifier: bundleID) else { return bundleID }
        return items.first { $0.slot == slot.number }.flatMap(badgeApp(for:))
    }

    func badge(for item: CustomMenuBarItem) -> String? {
        badgeApp(for: item).flatMap(badgeLabel)
    }

    private func badges() -> [String?] {
        items.map(badge(for:))
    }

    /// Draws each item's app badge from badges from now on.
    func showBadges(from badges: HiddenAppBadges) {
        badgeLabel = { [weak badges] in badges?.label(forBundleID: $0) }
        badgeTask?.cancel()
        badgeTask = Task { [weak self] in
            for await _ in Observations({ [weak self] in self?.badges() ?? [] }) {
                guard let self else { return }
                refreshBadges()
            }
        }
    }

    /// Gives a helper its item's badge when it changed.
    func refreshBadges() {
        for item in items where shownBadges[item.slot] != badge(for: item) {
            publish(item)
        }
    }

    /// The icon the item draws: the app's when chosen and found, else the chosen symbol or image.
    func iconImage(for item: CustomMenuBarItem) -> NSImage? {
        if item.usesAppIcon, let appIcon = appIcon(for: item) {
            return appIcon
        }
        return GroupFolders.Style(storedEntry: item.icon).menuBarImage(fallbackSymbol: CustomMenuBarItem.defaultSymbol)
    }

    /// The icon of the app the item's first app action opens, at menu bar size.
    func appIcon(for item: CustomMenuBarItem) -> NSImage? {
        guard let action = item.appAction, let url = runner.resolver.application(for: action) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))
        icon.size = NSSize(width: Self.appIconSide, height: Self.appIconSide)
        return icon
    }

    private static let appIconSide: CGFloat = 16
    private static let imageMaxHeight: CGFloat = 18

    /// A new item starts in section; one made before goes back where the user left it.
    private func show(_ item: CustomMenuBarItem, in section: MenuBarSectionName? = nil) {
        guard isStarted, let slot = item.slotIdentity else { return }
        publish(item)
        let identifier = MenuBarItemTag.canonicalPersistentIdentifier(slot.itemIdentifier)
        let section = section ?? launcher.controller?.authoredSection(for: identifier) ?? .visible
        Task {
            do {
                try await launcher.launch(slot, replacing: "", in: section)
            } catch {
                log.error("Item \(slot.number) did not start: \(error.localizedDescription)")
            }
        }
    }

    /// Writes the icon and the description the helper draws, and tells it to read them again.
    private func publish(_ item: CustomMenuBarItem) {
        guard isStarted, let slot = item.slotIdentity else { return }
        let image = iconImage(for: item)
        let badge = badge(for: item)
        let description = item.helperDescription(isTemplate: image?.isTemplate ?? true, badge: badge)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let png = image.flatMap(Self.pngData) {
                try png.write(to: slot.imageFile(in: folder), options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: slot.imageFile(in: folder))
            }
            try JSONEncoder().encode(description).write(to: slot.descriptionFile(in: folder), options: .atomic)
            shownBadges[slot.number] = badge
        } catch {
            log.error("Could not write item \(slot.number): \(error.localizedDescription)")
        }
        announce(slot.updateNotification)
    }

    /// In the settings process, shows the items as the app has them.
    func mirror(_ shown: [CustomMenuBarItem]) {
        if items != shown {
            items = shown
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            Defaults.store.set(data, forKey: Self.storeKey)
        }
        let labels = Dictionary(items.compactMap { item in
            item.slotIdentity.map { ($0.bundleIdentifier, item.name) }
        }, uniquingKeysWith: { first, _ in first })
        guard labels != Defaults.store.dictionary(forKey: CustomItemSlot.labelsKey) as? [String: String] else { return }
        Defaults.store.set(labels, forKey: CustomItemSlot.labelsKey)
        MenuBarItemDisplayName.clear()
    }

    /// A name typed for a removed item would otherwise pass to the next item made in its slot.
    private func forgetCustomName(of slot: CustomItemSlot) {
        var names = Defaults.dictionary(forKey: .menuBarItemCustomNames) as? [String: String] ?? [:]
        let stale = names.keys.filter { $0.hasPrefix("\(slot.bundleIdentifier):") }
        guard !stale.isEmpty else { return }
        stale.forEach { names[$0] = nil }
        Defaults.set(names, forKey: .menuBarItemCustomNames)
    }

    /// PNG at no more than menu bar height, at 2x so it stays sharp.
    static func pngData(for image: NSImage) -> Data? {
        guard image.size.height > 0 else { return nil }
        let height = min(image.size.height, imageMaxHeight)
        let size = NSSize(width: image.size.width * height / image.size.height, height: height)
        return image.pngData(
            pixelsWide: Int((size.width * 2).rounded(.up)),
            pixelsHigh: Int((size.height * 2).rounded(.up)),
            pointSize: size
        )
    }
}
