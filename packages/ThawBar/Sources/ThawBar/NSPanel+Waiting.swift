//
//  NSPanel+Waiting.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import SwiftUI
import ThawConcurrency

extension NSPanel {
    /// Waits until the panel is no longer visible, or until timeout elapses. A panel whose glass is closing
    /// counts as closed: it is still on screen but takes no input.
    /// Observes isVisible with KVO rather than polling the main thread.
    @MainActor
    public func waitUntilClosed(timeout: Duration = .milliseconds(200)) async {
        guard isVisible, (self as? any MorphingPanel)?.morph.isClosing != true else { return }

        // The wait observes cancellation, so the timeout ends it.
        try? await Task<Void, any Error>.withTimeout(timeout) {
            await self.waitForInvisibleWithKVO()
        }
    }

    @MainActor
    private func waitForInvisibleWithKVO() async {
        // The values iterator ends when the task is cancelled.
        for await visible in publisher(for: \.isVisible).values where !visible {
            return
        }
    }
}
