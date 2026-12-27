//
//  MenuBarItemGrouping.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Synchronization

/// Groups same-bundle items within a section so the UI can gather scattered members into one movable cluster.
/// Pure, tag-driven rules allow tests without a live menu bar or AppKit views.
public enum MenuBarItemGrouping {
    /// A set of same-bundle items within an ordered sequence.
    public struct Group: Equatable, Sendable {
        /// The shared namespace (bundle identity) of the members.
        public let namespace: MenuBarItemTag.Namespace
        /// Ascending indices in the source array; members need not be contiguous.
        public let memberIndices: [Int]

        public init(namespace: MenuBarItemTag.Namespace, memberIndices: [Int]) {
            self.namespace = namespace
            self.memberIndices = memberIndices
        }

        public var count: Int {
            memberIndices.count
        }

        /// Half-open span for the cluster background and handle; may enclose non-members.
        public var range: Range<Int> {
            guard let first = memberIndices.first, let last = memberIndices.last else {
                return 0 ..< 0
            }
            return first ..< (last + 1)
        }
    }

    private static let singlyHiddenBundles = Mutex<Set<String>>([])

    /// Names the bundles that hide each of their items when Thaw asks, so macOS hiding apps as a whole doesn't tie
    /// those items together. Empty until the app says otherwise.
    public static func setSinglyHiddenBundles(_ bundleIDs: Set<String>) {
        singlyHiddenBundles.withLock { $0 = bundleIDs }
    }

    static func hidesItemsSingly(_ tag: MenuBarItemTag) -> Bool {
        guard let bundleID = tag.namespace.bundleIdentifier else { return false }
        return singlyHiddenBundles.withLock { $0.contains(bundleID) }
    }

    /// Only third-party apps group; system and MenuBarAgent namespaces would merge unrelated Apple modules.
    /// Excludes Thaw controls, fixed anchors, immovable items, UUID or null namespaces, and bundles that hide
    /// their items one by one.
    public static func isGroupable(_ tag: MenuBarItemTag) -> Bool {
        guard tag.namespace.isString else { return false }
        guard !tag.isSystemItem else { return false }
        guard tag.namespace != .menuBarAgent else { return false }
        guard !tag.isThawOwnedNamespace else { return false }
        guard !tag.isLayoutAnchoredSystemItem else { return false }
        guard !hidesItemsSingly(tag) else { return false }
        return tag.isMovable
    }

    /// Returns one group per bundle with at least two groupable items, ordered by first member.
    /// Includes nonadjacent siblings but never non-groupable items.
    public static func groups(in tags: [MenuBarItemTag]) -> [Group] {
        var indicesByNamespace = [MenuBarItemTag.Namespace: [Int]]()
        var firstSeen = [MenuBarItemTag.Namespace: Int]()

        for (index, tag) in tags.enumerated() {
            guard isGroupable(tag) else { continue }
            indicesByNamespace[tag.namespace, default: []].append(index)
            if firstSeen[tag.namespace] == nil {
                firstSeen[tag.namespace] = index
            }
        }

        return indicesByNamespace
            .filter { $0.value.count >= 2 }
            .sorted { (firstSeen[$0.key] ?? 0) < (firstSeen[$1.key] ?? 0) }
            .map { Group(namespace: $0.key, memberIndices: $0.value) }
    }

    /// The group containing the item at index, if that item is part of one.
    public static func group(containing index: Int, in tags: [MenuBarItemTag]) -> Group? {
        groups(in: tags).first { $0.memberIndices.contains(index) }
    }
}
