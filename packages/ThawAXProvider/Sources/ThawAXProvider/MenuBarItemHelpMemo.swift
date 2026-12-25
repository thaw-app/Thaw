//
//  MenuBarItemHelpMemo.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Synchronization

/// Concealed and folded items drop out of Accessibility, so their help is kept from the last read.
public nonisolated struct MenuBarItemHelpStore: Sendable {
    /// Titles can change all the time.
    static let capacity = 512

    /// copy tells apart items of one app that share a title.
    private struct Key: Hashable {
        let namespace: MenuBarItemTag.Namespace
        let title: String
        var copy = 0
    }

    private var helps: [Key: (help: String, readAt: Int)] = [:]
    private var reads = 0

    public init() {
        // Starts empty; walks fill it.
    }

    public var count: Int {
        helps.count
    }

    /// Forgets the help of an item that answered with none.
    public mutating func record(_ help: String?, namespace: MenuBarItemTag.Namespace, title: String, copy: Int = 0) {
        let key = Key(namespace: namespace, title: title, copy: copy)
        guard let help = Self.cleaned(help) else {
            helps.removeValue(forKey: key)
            return
        }
        if helps[key] == nil, helps.count >= Self.capacity, let oldest = helps.min(by: { $0.value.readAt < $1.value.readAt }) {
            helps.removeValue(forKey: oldest.key)
        }
        reads += 1
        helps[key] = (help, reads)
    }

    public func help(namespace: MenuBarItemTag.Namespace, title: String, copy: Int = 0) -> String? {
        helps[Key(namespace: namespace, title: title, copy: copy)]?.help
    }

    /// Each item's place, left to right, among those with its namespace and title, which is how assembly numbers them.
    /// Joined with a colon as there, so two names that read the same once joined share one count.
    static func copies(of items: [(namespace: MenuBarItemTag.Namespace, title: String, minX: CGFloat)]) -> [Int] {
        var seen = [String: Int]()
        var copies = [Int](repeating: 0, count: items.count)
        for index in items.indices.sorted(by: { items[$0].minX < items[$1].minX }) {
            let name = "\(items[index].namespace):\(items[index].title)"
            copies[index] = seen[name, default: 0]
            seen[name] = copies[index] + 1
        }
        return copies
    }

    static func cleaned(_ help: String?) -> String? {
        guard let help else { return nil }
        let line = help.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return line.isEmpty ? nil : line
    }
}

public nonisolated enum MenuBarItemHelpMemo {
    private static let shared = Mutex(MenuBarItemHelpStore())

    /// Takes the items once their identities are settled, so a help is kept under the name its tag carries.
    public static func recording(_ helps: [String?], for items: [MenuBarItemAXProvider.RawItem]) -> [MenuBarItemAXProvider.RawItem] {
        let copies = MenuBarItemHelpStore.copies(of: items.map { (namespace: $0.namespace, title: $0.identityTitle, minX: $0.bounds.minX) })
        shared.withLock { store in
            for (index, help) in helps.enumerated() where items.indices.contains(index) {
                store.record(help, namespace: items[index].namespace, title: items[index].identityTitle, copy: copies[index])
            }
        }
        return items
    }

    public static func help(for tag: MenuBarItemTag) -> String? {
        shared.withLock { $0.help(namespace: tag.namespace, title: tag.title, copy: tag.instanceIndex) }
    }
}
