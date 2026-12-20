//
//  MenuBarManager+ZenModeLog.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension MenuBarManager {
    /// setAutomaticZenMode(_:reason:), and notes in the log when the request turned Zen Mode on or off.
    func setAutomaticZenMode(_ cause: ZenModeCause?, reason: AutomaticZenReason, log: AutomationLog) {
        let wasOn = isZenModeActive
        let causeBefore = automaticZenRequests.cause
        setAutomaticZenMode(cause, reason: reason)
        let event = AutomationEvent.zenMode(
            wasOn: wasOn,
            isOn: isZenModeActive,
            causeBefore: causeBefore,
            causeAfter: automaticZenRequests.cause
        )
        if let event {
            log.record(event)
        }
    }
}
