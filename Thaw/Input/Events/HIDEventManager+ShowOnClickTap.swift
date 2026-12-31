//
//  HIDEventManager+ShowOnClickTap.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Observation

extension HIDEventManager {
    /// Whether a press is kept from the system, so its drags and release have to be too.
    var holdsBackPress: Bool {
        capturedBlankMenuBarPress != nil || guardedMouseNumber != nil
    }

    /// Whether the guard tap has anything to do. A press it holds back still owes its release after the manager stops.
    static nonisolated func needsShowOnClickTap(isEnabled: Bool, showOnClick: Bool, isGuarding: Bool, holdsPress: Bool) -> Bool {
        holdsPress || (isEnabled && (showOnClick || isGuarding))
    }

    func synchronizeShowOnClickTap() {
        guard Self.needsShowOnClickTap(
            isEnabled: isEnabled,
            showOnClick: configuration.showOnClick,
            isGuarding: showOnClickGuardRegion != nil,
            holdsPress: holdsBackPress
        ) else {
            showOnClickGuardTap.stop()
            return
        }
        showOnClickGuardTap.ensureRunning()
        showOnClickGuardTap.holdsPress = holdsBackPress
    }

    /// Starts or stops the guard tap as the Click setting changes.
    func showOnClickFollower() -> Set<AnyCancellable> {
        guard let visibility = appState?.settings.visibility else { return [] }
        let task = Task { @MainActor [weak self] in
            for await _ in Observations({ visibility.showOnClick }) {
                guard let self else { return }
                synchronizeShowOnClickTap()
            }
        }
        return [AnyCancellable { task.cancel() }]
    }
}
