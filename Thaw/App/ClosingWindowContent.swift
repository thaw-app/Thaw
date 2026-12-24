//
//  ClosingWindowContent.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation

/// AppKit reports a window as no longer visible in the middle of closing it; without its content SwiftUI aborts Thaw.
@MainActor
@Observable
final class ClosingWindowContent {
    private(set) var windows = Set<ThawWindowIdentifier>()
    @ObservationIgnored private var releases = [ThawWindowIdentifier: Task<Void, Never>]()

    /// Holds for the rest of this turn of the main thread.
    func hold(_ id: ThawWindowIdentifier) {
        windows.insert(id)
        releases[id]?.cancel()
        releases[id] = Task { [weak self] in
            try? await Task.sleep(for: .zero)
            guard !Task.isCancelled else { return }
            self?.windows.remove(id)
        }
    }
}

extension AppState {
    /// Gates scene content because SwiftUI retains closed NSWindows and would otherwise retain every built view.
    /// Set before ordering the window front so content returns before display.
    func isWindowOpen(_ id: ThawWindowIdentifier) -> Bool {
        openWindows.contains(id) || closingContent.windows.contains(id)
    }
}
