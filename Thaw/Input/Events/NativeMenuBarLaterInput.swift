//
//  NativeMenuBarLaterInput.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

nonisolated struct NativeMenuBarLaterInput {
    private let count: @Sendable (CGEventType) -> UInt32
    private let baseline: [UInt32]

    init(count: @escaping @Sendable (CGEventType) -> UInt32 = {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: $0)
    }) {
        self.count = count
        baseline = Self.counts(using: count)
    }

    var hasArrived: Bool {
        Self.counts(using: count) != baseline
    }

    private static func counts(using count: (CGEventType) -> UInt32) -> [UInt32] {
        [CGEventType.keyDown, .rightMouseDown, .otherMouseDown].map(count)
    }
}
