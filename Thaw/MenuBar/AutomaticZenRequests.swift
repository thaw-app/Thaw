//
//  AutomaticZenRequests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation

/// Which automatic sources want Zen Mode, which the user has overruled, and why Zen Mode is on.
///
/// Sources reevaluate their signal on every poll rather than report edges, so a
/// repeated request is not a new one. A manual toggle declines the sources that
/// are asking at that moment until their signal ends.
@Observable
final class AutomaticZenRequests {
    /// Zen stays engaged until the last automatic source clears, so presenting and recording cannot cancel each other.
    enum Reason: Sendable, Hashable {
        /// PresentationMonitor sees mirroring or screen sharing.
        case screenSharing
        /// RecordingWatchManager sees the camera or microphone in use.
        case recording
    }

    /// What Zen Mode should do after a request.
    enum Change: Equatable {
        case none
        case engage
        case withdraw
    }

    /// Why Zen Mode is on, or nil while it is off. Assigned only when it changes, because the sources ask every second.
    private(set) var cause: ZenModeCause?

    /// The sources currently asking for Zen Mode, each with what it sees.
    @ObservationIgnored private var causes: [Reason: ZenModeCause] = [:]

    /// Sources that were asking when the user toggled by hand; ignored until they clear.
    @ObservationIgnored private var declined: Set<Reason> = []

    /// Only automatic engagements withdraw automatically; ending a recording or presentation cannot cancel manual zen.
    @ObservationIgnored private var engagedAutomatically = false

    /// Records one source's current answer, nil when it no longer asks. Records sources during manual zen too, but never
    /// withdraws a manual engagement.
    func set(_ cause: ZenModeCause?, from reason: Reason, isZenModeActive: Bool) -> Change {
        let change = record(cause, from: reason, isZenModeActive: isZenModeActive)
        publish(isZenModeActive: change == .engage || isZenModeActive && change != .withdraw)
        return change
    }

    /// Manual ownership outlives automatic presentation or recording requests.
    func takeManualOwnership(turningOn: Bool) {
        engagedAutomatically = false
        declined.formUnion(causes.keys)
        causes.removeAll()
        publish(isZenModeActive: turningOn)
    }

    /// The settings process shows the app's cause, since only the app runs Zen Mode.
    func show(appCause: ZenModeCause?) {
        if cause != appCause {
            cause = appCause
        }
    }

    private func record(_ cause: ZenModeCause?, from reason: Reason, isZenModeActive: Bool) -> Change {
        if let cause {
            guard !declined.contains(reason) else { return .none }
            causes[reason] = cause
            guard !isZenModeActive else { return .none }
            engagedAutomatically = true
            return .engage
        }
        declined.remove(reason)
        causes[reason] = nil
        guard isZenModeActive, engagedAutomatically, causes.isEmpty else { return .none }
        engagedAutomatically = false
        return .withdraw
    }

    /// A shared screen names the cause while a recording also holds: it is the one that shows the bar to others.
    private func publish(isZenModeActive: Bool) {
        let now: ZenModeCause? = if !isZenModeActive {
            nil
        } else if engagedAutomatically {
            causes[.screenSharing] ?? causes[.recording]
        } else {
            .turnedOnByYou
        }
        if cause != now {
            cause = now
        }
    }
}
