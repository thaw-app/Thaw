//
//  EventTap+Location.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

nonisolated extension EventTap {
    /// The stage of the event stream that a tap listens at.
    enum Location {
        /// Where the window server first picks up hardware input.
        case hidEventTap

        /// Where hardware and remote control input reaches a login session.
        case sessionEventTap

        /// Where session events already addressed to an app travel.
        case annotatedSessionEventTap

        /// Where events are handed to a single process.
        case pid(pid_t)

        /// A short description of the location, for log messages.
        var logString: String {
            switch self {
            case .hidEventTap: "HID tap"
            case .sessionEventTap: "session tap"
            case .annotatedSessionEventTap: "annotated session tap"
            case let .pid(pid): "PID \(pid)"
            }
        }

        /// The system-wide tap location this case names, or nil when the tap
        /// targets one process instead of a shared stage of the stream.
        private var systemLocation: CGEventTapLocation? {
            switch self {
            case .hidEventTap: .cghidEventTap
            case .sessionEventTap: .cgSessionEventTap
            case .annotatedSessionEventTap: .cgAnnotatedSessionEventTap
            case .pid: nil
            }
        }

        /// Asks Core Graphics for a Mach port that delivers the events picked
        /// out by mask at this location, or nil if it refuses.
        ///
        /// userInfo is handed back verbatim to EventTap.sharedCallback.
        func openMachPort(
            mask: CGEventMask,
            place: CGEventTapPlacement,
            options: CGEventTapOptions,
            userInfo: UnsafeMutableRawPointer
        ) -> CFMachPort? {
            guard let systemLocation else {
                guard case let .pid(pid) = self else {
                    return nil
                }
                return CGEvent.tapCreateForPid(
                    pid: pid,
                    place: place,
                    options: options,
                    eventsOfInterest: mask,
                    callback: EventTap.sharedCallback,
                    userInfo: userInfo
                )
            }
            return CGEvent.tapCreate(
                tap: systemLocation,
                place: place,
                options: options,
                eventsOfInterest: mask,
                callback: EventTap.sharedCallback,
                userInfo: userInfo
            )
        }
    }
}
