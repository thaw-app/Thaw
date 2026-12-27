//
//  SharedEdgeRead.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// One read of an element's position at a time. Whoever asks while it runs gets its answer.
@MainActor
final class SharedEdgeRead<Element> {
    private let isSame: (Element, Element) -> Bool
    private var running: (id: Int, element: Element, task: Task<CGFloat?, Never>)?
    private var lastID = 0

    init(isSame: @escaping (Element, Element) -> Bool) {
        self.isSame = isSame
    }

    /// Whoever asks next gets a read of their own, though one may still be running.
    func forget() {
        running = nil
    }

    func value(for element: Element, read: @escaping @MainActor () async -> CGFloat?) async -> CGFloat? {
        if let running, isSame(running.element, element) { return await running.task.value }
        lastID += 1
        let id = lastID
        // Its own task, so a caller that is cancelled does not end it for the others.
        let task = Task { await read() }
        running = (id, element, task)
        let value = await task.value
        if running?.id == id { running = nil }
        return value
    }
}
