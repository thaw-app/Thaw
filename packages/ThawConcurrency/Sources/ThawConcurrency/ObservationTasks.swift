//
//  ObservationTasks.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// The sequences one object follows for as long as it lives. Releasing it stops them all.
@MainActor
public final class ObservationTasks {
    private var tasks: [Task<Void, Never>] = []

    public init() {}

    /// Calls action with every element of changes. Capture the owner weakly in action, or the owner never goes away.
    public func observe<Element>(
        _ changes: some AsyncSequence<Element, Never>,
        _ action: @escaping @MainActor (Element) -> Void
    ) {
        tasks.append(Task { @MainActor in
            for await element in changes {
                guard !Task.isCancelled else { return }
                action(element)
            }
        })
    }

    public func cancelAll() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
    }

    deinit {
        tasks.forEach { $0.cancel() }
    }
}
