//
//  LearnedOpenMethods.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation

/// App updates can change responses, so learned methods are version-specific.
nonisolated struct OpenMethodIdentity: Hashable {
    let key: String
    let appVersion: String
}

/// What one left click on a shown item teaches LearnedOpenMethods.
nonisolated enum ShownItemLesson: Equatable {
    /// The real click opened the item.
    case neededRealClick
    /// The press landed, and neither it nor the real click after it was seen opening anything.
    case quietOpening
    /// Anything else: a run of either kind ends there.
    case endsRuns
}

/// The concealed-click method that last opened each item, kept in defaults. A shown item's left
/// click reads and teaches the same entry: see ClickAttemptPolicy.shownItemOpening(learned:).
///
/// The real click moves the pointer, so it is learned only when it was needed for two opens of
/// the item in a row: a menu that opened from a press but wasn't seen, or one closed right away,
/// can't send the item to it. Pressing a shown item alone is learned the same way, after two
/// quiet openings in a row, so one missed menu can't stop the item from being clicked.
nonisolated struct LearnedOpenMethods {
    static let defaultsKey = "MenuBarItemManager.learnedOpenMethods"
    static var standard: LearnedOpenMethods {
        LearnedOpenMethods(defaults: MenuBarEngineDefaults.store)
    }

    let defaults: UserDefaults

    func method(for identity: OpenMethodIdentity) -> ConcealedItemOpenMethod? {
        guard let entry = stored()[identity.key], entry["version"] == identity.appVersion else { return nil }
        return entry["method"].flatMap(ConcealedItemOpenMethod.init(rawValue:))
    }

    /// Remembers the method that opened the item, or forgets the item when nothing did.
    /// Right clicks and clicks from another display try a fixed order, so they neither teach nor
    /// forget the left-click method.
    func record(
        _ opened: ConcealedItemOpenMethod?,
        for identity: OpenMethodIdentity,
        clickedWith button: CGMouseButton,
        fromAnotherDisplay: Bool = false
    ) {
        guard button != .right, !fromAnotherDisplay else { return }
        update(identity) { Self.entry(after: opened, current: $0, appVersion: identity.appVersion) }
    }

    /// Learns from a left click on a shown item.
    func learn(_ lesson: ShownItemLesson, for identity: OpenMethodIdentity) {
        guard lesson != .neededRealClick else {
            record(.revealAndClick, for: identity, clickedWith: .left)
            return
        }
        update(identity) { Self.entry(afterQuietOpening: lesson == .quietOpening, current: $0, appVersion: identity.appVersion) }
    }

    /// The entry to keep after a left click: the method that opened the item, the real click only
    /// on its second open in a row, and nil when nothing opened it. The first real click keeps
    /// what was learned and marks it, so the next one can tell.
    static func entry(
        after opened: ConcealedItemOpenMethod?,
        current: [String: String]?,
        appVersion: String
    ) -> [String: String]? {
        guard let opened else { return nil }
        var entry = ["version": appVersion]
        guard opened == .revealAndClick else {
            entry["method"] = opened.rawValue
            return entry
        }
        if current?[realClickKey] != nil || current?["method"] == opened.rawValue {
            entry["method"] = opened.rawValue
        } else {
            entry["method"] = current?["method"]
        }
        entry[realClickKey] = "1"
        return entry
    }

    /// The entry to keep after a shown item's quiet opening, or after anything else that ends a
    /// run: the press alone on the second quiet opening in a row. Otherwise the learned method
    /// stays, a run of real clicks ends, and a quiet opening starts a run of its own.
    static func entry(
        afterQuietOpening quiet: Bool,
        current: [String: String]?,
        appVersion: String
    ) -> [String: String]? {
        if quiet, current?[quietOpeningKey] != nil {
            return ["version": appVersion, "method": ConcealedItemOpenMethod.pressInPlace.rawValue]
        }
        var entry = ["version": appVersion]
        entry["method"] = current?["method"]
        if quiet {
            entry[quietOpeningKey] = "1"
        }
        // Nothing learned and no run under way: there is nothing to keep.
        return entry.count > 1 ? entry : nil
    }

    /// Items whose app quit right after Thaw pressed them, with that app's version. Kept apart from
    /// the methods, which forget an item when nothing opens it, as nothing does once its app quits.
    static let pressEndedAppKey = "MenuBarItemManager.pressEndedApp"

    /// Whether the item's app, in this version, quit right after a press: it gets only real clicks.
    func pressEndsApp(_ identity: OpenMethodIdentity) -> Bool {
        pressEndedApps()[identity.key] == identity.appVersion
    }

    /// Remembers that the item's app quit right after a press.
    func recordPressEndedApp(_ identity: OpenMethodIdentity) {
        var apps = pressEndedApps()
        guard apps[identity.key] != identity.appVersion else { return }
        apps[identity.key] = identity.appVersion
        defaults.set(apps, forKey: Self.pressEndedAppKey)
    }

    /// Items whose app took no real click but opened from a press right after: that app's version, once for each time in
    /// a row. One missed click proves nothing, and the press can open another menu than the click.
    static let ignoredClicksKey = "MenuBarItemManager.ignoredRealClicks"

    func ignoresClick(_ identity: OpenMethodIdentity) -> Bool {
        ignoredClicks(of: identity).count >= 2
    }

    func recordIgnoredClick(_ identity: OpenMethodIdentity) {
        let ignored = ignoredClicks(of: identity)
        guard ignored.count < 2 else { return }
        setIgnoredClicks(ignored + [identity.appVersion], of: identity)
    }

    func forgetIgnoredClicks(_ identity: OpenMethodIdentity) {
        guard !ignoredClicks(of: identity).isEmpty else { return }
        setIgnoredClicks(nil, of: identity)
    }

    /// What a real click on a shown item, and the press after it, say about the click.
    /// `reacted` is nil when no click went out, which says nothing about the app.
    func noteShownClick(reacted: Bool?, pressOpened: Bool, for identity: OpenMethodIdentity) {
        switch reacted {
        case true: forgetIgnoredClicks(identity)
        case false where pressOpened: recordIgnoredClick(identity)
        default: break
        }
    }

    private func ignoredClicks(of identity: OpenMethodIdentity) -> [String] {
        let apps = defaults.dictionary(forKey: Self.ignoredClicksKey) as? [String: [String]]
        return apps?[identity.key]?.filter { $0 == identity.appVersion } ?? []
    }

    private func setIgnoredClicks(_ ignored: [String]?, of identity: OpenMethodIdentity) {
        var apps = defaults.dictionary(forKey: Self.ignoredClicksKey) as? [String: [String]] ?? [:]
        apps[identity.key] = ignored
        defaults.set(apps, forKey: Self.ignoredClicksKey)
    }

    private func pressEndedApps() -> [String: String] {
        defaults.dictionary(forKey: Self.pressEndedAppKey) as? [String: String] ?? [:]
    }

    /// Marks an entry whose last open needed the real click.
    private static let realClickKey = "neededRealClick"

    /// Marks an entry whose last shown opening was quiet.
    private static let quietOpeningKey = "quietOpening"

    /// Replaces the item's entry for this app version with what makeEntry returns for it, or
    /// removes the entry when that is nil.
    private func update(_ identity: OpenMethodIdentity, to makeEntry: ([String: String]?) -> [String: String]?) {
        var stored = stored()
        let current = stored[identity.key].flatMap { $0["version"] == identity.appVersion ? $0 : nil }
        if let entry = makeEntry(current) {
            guard stored[identity.key] != entry else { return }
            stored[identity.key] = entry
        } else {
            guard stored.removeValue(forKey: identity.key) != nil else { return }
        }
        defaults.set(stored, forKey: Self.defaultsKey)
    }

    private func stored() -> [String: [String: String]] {
        defaults.dictionary(forKey: Self.defaultsKey) as? [String: [String: String]] ?? [:]
    }
}
