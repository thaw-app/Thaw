//
//  ResponseSignposts.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreFoundation
import OSLog

/// Signpost intervals from a request to the first frame that answers it, on the paths that have to feel instant.
/// Instruments shows them under Points of Interest; the latency benchmark reads them through recorder.
enum ResponseSignposts {
    nonisolated enum Interval: Sendable {
        case searchOpen
        case thawBarOpen
        case iconPaneOpen
        case sectionShow
        case sectionHide
        /// From the kit reporting a reveal or hide transition until it reports it over: MenuBarAgent's time, not Thaw's.
        case agentTransition

        /// The name Instruments shows, which stays stable so traces from different builds compare.
        var name: StaticString {
            switch self {
            case .searchOpen: "search-open"
            case .thawBarOpen: "thaw-bar-open"
            case .iconPaneOpen: "icon-pane-open"
            case .sectionShow: "section-show"
            case .sectionHide: "section-hide"
            case .agentTransition: "agent-transition"
            }
        }
    }

    struct Mark {
        fileprivate let interval: Interval
        fileprivate let state: OSSignpostIntervalState
        fileprivate let start: ContinuousClock.Instant
    }

    /// Core Animation commits the frame in a before-waiting observer of order 2,000,000; this one runs after it.
    private static let afterCommitOrder = 2_100_000

    private static let signposter = OSSignposter(subsystem: Constants.bundleIdentifier, category: .pointsOfInterest)

    /// Set only by the latency benchmark, so a normal launch records nothing.
    static var recorder: ((Interval, Duration) -> Void)?

    private static var agentMark: Mark?

    /// Each interval gets its own ID, so two of the same kind that overlap still pair up in Instruments.
    static func begin(_ interval: Interval) -> Mark {
        Mark(interval: interval, state: signposter.beginInterval(interval.name, id: signposter.makeSignpostID()), start: .now)
    }

    static func end(_ mark: Mark) {
        signposter.endInterval(mark.interval.name, mark.state)
        recorder?(mark.interval, mark.start.duration(to: .now))
    }

    /// Ends the interval once the run loop has committed the frame it is building, which is when the window
    /// server has it. Work queued from the same event can still run before that commit, so it counts.
    static func endAtNextFrame(_ mark: Mark) {
        guard signposter.isEnabled || recorder != nil else { return }
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, afterCommitOrder) { _, _ in
            end(mark)
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    /// Spans from the kit's first report that a transition is running to its next report that none is.
    static func agentTransition(active: Bool) {
        if active {
            guard agentMark == nil else { return }
            agentMark = begin(.agentTransition)
        } else if let mark = agentMark {
            agentMark = nil
            end(mark)
        }
    }
}
