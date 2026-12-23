//
//  MenuBarOverflowSampling.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import CoreGraphics
import ThawCapture

private typealias ItemSpans = MenuBarSplitPillGeometry.ItemSpans

extension MenuBarGeometryRefresh {
    static func withCaptureHelper(_ sample: @MainActor () async -> Void) async {
        let usesHelper = ScreenCapture.routesThroughCaptureService && ScreenCapture.hasCachedScreenRecordingPermission
        if usesHelper { await MenuBarCaptureServiceClient.liveGeometry.beginLiveConsumer() }
        await sample()
        if usesHelper { await MenuBarCaptureServiceClient.liveGeometry.endLiveConsumer() }
    }

    enum Event {
        case geometryChanged
        case visibilityChanged
        case immediate

        var delay: Duration {
            switch self {
            case .geometryChanged: .milliseconds(200)
            case .visibilityChanged: .milliseconds(750)
            case .immediate: .zero
            }
        }
    }

    struct OverflowInk {
        private var lastReadAt: ContinuousClock.Instant?
        private var conflictingAXSince: ContinuousClock.Instant?

        var hasSample: Bool { lastReadAt != nil }

        /// Keep the last drawn overflow through brief AX disagreements, but let sustained AX take over.
        mutating func reconcile(
            _ drawn: Snapshot, with current: @autoclosure () -> Snapshot, readAt: ContinuousClock.Instant, notch: CGRect?
        ) -> Snapshot {
            guard let notch else { return drawn }
            guard let lastReadAt else {
                if drawn.hasInkBounds { self.lastReadAt = readAt }
                return drawn
            }
            let current = current()
            let agrees = ItemSpans(drawn.itemBounds, notch: notch).overflow == ItemSpans(current.itemBounds, notch: notch).overflow
            if readAt >= lastReadAt {
                self.lastReadAt = readAt
                if drawn.hasInkBounds || agrees {
                    conflictingAXSince = nil
                    return drawn
                }
                if let since = conflictingAXSince, readAt >= since + .milliseconds(500) {
                    self = OverflowInk()
                    return drawn
                }
                if conflictingAXSince == nil { conflictingAXSince = readAt }
            }
            if agrees { return drawn }
            var protected = drawn
            protected.replaceOverflow(with: current.itemBounds, notch: notch)
            return protected
        }
    }

    enum OverflowFollow: Equatable {
        case none, nativeClick, reveal, conceal, placedStatus(CGRect), resume

        static let nativeTrailingGrace: Duration = .milliseconds(650)

        var placedFrame: CGRect? {
            if case let .placedStatus(frame) = self { frame } else { nil }
        }

        // MenuBarAgent can keep moving the right run after the fast window.
        func trailingDeadline(fastUntil: ContinuousClock.Instant) -> ContinuousClock.Instant {
            switch self {
            case .nativeClick: fastUntil + Self.nativeTrailingGrace
            case .conceal: fastUntil + .milliseconds(350)
            default: fastUntil
            }
        }

        func deadline(from requestedAt: ContinuousClock.Instant, fastUntil: ContinuousClock.Instant) -> ContinuousClock.Instant {
            switch self {
            case .none, .nativeClick, .placedStatus, .resume: fastUntil
            case .reveal: requestedAt + .seconds(10)
            case .conceal: fastUntil + .seconds(2)
            }
        }

        func interval(isFast: Bool, inProbe: Bool, hasOverflow: Bool) -> Duration? {
            if case .placedStatus = self { return isFast ? .milliseconds(32) : .milliseconds(125) }
            if isFast || (self == .conceal && inProbe && hasOverflow) { return .milliseconds(16) }
            if hasOverflow { return .milliseconds(125) }
            return self == .reveal && inProbe ? .milliseconds(250) : nil
        }
    }
}

extension MenuBarOverlayPanel {
    func followMenuBarClick(_ click: CGEvent) {
        followNativeOverflowClick(
            at: click.location,
            inMenuBar: frame.contains(click.unflippedLocation),
            withCommand: click.flags.contains(.maskCommand)
        )
    }
}
