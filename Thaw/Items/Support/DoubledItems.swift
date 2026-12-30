//
//  DoubledItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// An app macOS is just switching on can give two items one name for a moment, and the second is saved with a copy number.
/// It is left out of the lists only when the app twice answers with everything else saved for it. A real second item
/// can be away just as long, so its saved section and order are kept, and it is listed again once the app shows it.
nonisolated struct DoubledItems {
    /// Well past the time macOS takes to switch an app on.
    static let confirmation: Duration = .seconds(5)

    private var missingSince = [String: ContinuousClock.Instant]()
    private var listedSince = [String: ContinuousClock.Instant]()
    /// One that was listed long enough keeps its place when it goes away.
    private var real = Set<String>()
    private(set) var leftOut: Set<String>
    /// The names one item has while its app runs twice, as during an update, each with its process.
    private var sharedNames = [String: [String: pid_t]]()
    /// Those names once a process quit, and how many of them are still in use.
    private var namesAfterExit = [String: (names: Set<String>, inUse: Int)]()

    init(leftOut: Set<String> = []) {
        self.leftOut = leftOut
    }

    mutating func noteListed(_ fresh: Set<String>) {
        leftOut.subtract(fresh)
        // The numbers go by place on the bar, so the item that stays can come back under the other name.
        for (original, after) in namesAfterExit {
            let listed = after.names.intersection(fresh)
            if listed.count > after.inUse {
                namesAfterExit[original] = nil
            } else if listed.count == after.inUse {
                leftOut.formUnion(after.names.subtracting(fresh))
            }
        }
    }

    mutating func noteOwners(_ items: [MenuBarItem]) {
        for (original, copies) in Dictionary(grouping: items.filter { $0.ownerPID > 0 }, by: Self.nameWithoutCopyNumber) {
            var owners = Dictionary(copies.map { ($0.uniqueIdentifier, $0.ownerPID) }) { first, _ in first }
            // A process that still runs without its item keeps a name the others don't use now.
            let known = sharedNames[original] ?? [:]
            let freeNames = known.keys.filter { owners[$0] == nil }.sorted()
            let withoutItem = known.values.filter { !owners.values.contains($0) }.sorted()
            owners.merge(zip(freeNames, withoutItem)) { current, _ in current }
            sharedNames[original] = Set(owners.values).count > 1 ? owners : nil
        }
    }

    /// Leaves out the names a process that quit had for items another process of its app still shows.
    /// A hidden app may not be read again for long, so this doesn't wait for an answer.
    @discardableResult
    mutating func noteExit(of pid: pid_t) -> Set<String> {
        var gone = Set<String>()
        for (original, owners) in sharedNames {
            let staying = owners.filter { $0.value != pid }
            guard staying.count < owners.count else { continue }
            sharedNames[original] = Set(staying.values).count > 1 ? staying : nil
            let names = namesAfterExit[original]?.names ?? []
            namesAfterExit[original] = (names.union(owners.keys), staying.count)
            gone.formUnion(Set(owners.keys).subtracting(staying.keys))
        }
        real.subtract(gone)
        leftOut.formUnion(gone)
        return gone
    }

    private static func nameWithoutCopyNumber(_ item: MenuBarItem) -> String {
        let name = item.uniqueIdentifier
        let suffix = ":\(item.tag.instanceIndex)"
        return item.tag.instanceIndex > 0 && name.hasSuffix(suffix) ? String(name.dropLast(suffix.count)) : name
    }

    mutating func confirmed(saved: [String], fresh: Set<String>, now: ContinuousClock.Instant = .now) -> Set<String> {
        for copy in fresh where Self.original(of: copy).map(fresh.contains) == true {
            let since = listedSince[copy] ?? now
            listedSince[copy] = since
            if now - since >= Self.confirmation { real.insert(copy) }
        }
        // An answer that says otherwise starts the wait over. One without the app says nothing.
        let answered = Set(fresh.compactMap(Self.namespace(of:)))
        listedSince = listedSince.filter { entry in
            fresh.contains(entry.key) || Self.namespace(of: entry.key).map { !answered.contains($0) } == true
        }
        let doubtful = Self.doubtful(saved: saved, fresh: fresh).subtracting(real).subtracting(leftOut)
        missingSince = missingSince.filter { entry in
            doubtful.contains(entry.key) || Self.namespace(of: entry.key).map { !answered.contains($0) } == true
        }
        var confirmed = Set<String>()
        for identifier in doubtful {
            guard let since = missingSince[identifier] else {
                missingSince[identifier] = now
                continue
            }
            if now - since >= Self.confirmation {
                confirmed.insert(identifier)
                missingSince[identifier] = nil
            }
        }
        leftOut.formUnion(confirmed)
        return confirmed
    }

    static func doubtful(saved: [String], fresh: Set<String>) -> Set<String> {
        let missing = saved.filter { !fresh.contains($0) }
        let copies = missing.filter { identifier in
            original(of: identifier).map { fresh.contains($0) && saved.contains($0) } ?? false
        }
        guard !copies.isEmpty else { return [] }
        let incomplete = Set(Set(missing).subtracting(copies).compactMap(namespace(of:)))
        return Set(copies.filter { copy in namespace(of: copy).map { !incomplete.contains($0) } ?? false })
    }

    /// Nil when it has no copy number.
    static func original(of identifier: String) -> String? {
        guard let separator = identifier.lastIndex(of: ":"), let number = Int(identifier[identifier.index(after: separator)...]), number > 0,
              let parts = MenuBarItemTag.persistentIdentifierParts(String(identifier[..<separator])), !parts.title.isEmpty
        else { return nil }
        return String(identifier[..<separator])
    }

    private static func namespace(of identifier: String) -> String? {
        MenuBarItemTag.persistentIdentifierParts(identifier)?.namespace
    }
}
