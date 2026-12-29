//
//  ScreenCapture+HostingWindow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import MenuBarModel
import os.lock
import ScreenCaptureKit

public extension ScreenCapture {
    /// How long a display's failed hosting-window lookup is trusted before the
    /// window enumeration is repeated. Longer than a live refresh tick, short
    /// enough that a reconnected display is picked up within a few seconds.
    static let hostingWindowMissTTL: Duration = .seconds(3)

    /// When each display's hosting-window lookup last found nothing, so ticks
    /// skip a full SCShareableContent enumeration for the same answer.
    private static let hostingWindowMisses = OSAllocatedUnfairLock<[CGDirectDisplayID: ContinuousClock.Instant]>(
        initialState: [:]
    )

    /// Registered once, on the first recorded miss. A display change makes
    /// every remembered miss stale, so it empties the table outright.
    private static let hostingWindowMissReconfigurationObserver: Void = {
        _ = CGDisplayRegisterReconfigurationCallback({ _, _, _ in
            ScreenCapture.clearHostingWindowMisses()
        }, nil)
    }()

    /// Whether a miss recorded for this display is still within its TTL.
    static func isHostingWindowMissFresh(
        on displayID: CGDirectDisplayID,
        now: ContinuousClock.Instant = .now
    ) -> Bool {
        hostingWindowMisses.withLock { misses in
            guard let missedAt = misses[displayID] else { return false }
            return now - missedAt < hostingWindowMissTTL
        }
    }

    /// Records a miss and reports whether it is the first since the display
    /// last resolved, so the caller can warn once and demote the repeats.
    static func recordHostingWindowMiss(
        on displayID: CGDirectDisplayID,
        now: ContinuousClock.Instant = .now
    ) -> Bool {
        _ = hostingWindowMissReconfigurationObserver
        return hostingWindowMisses.withLock { misses in
            misses.updateValue(now, forKey: displayID) == nil
        }
    }

    /// Forgets a display's miss once its hosting window resolves again.
    static func clearHostingWindowMiss(on displayID: CGDirectDisplayID) {
        hostingWindowMisses.withLock { _ = $0.removeValue(forKey: displayID) }
    }

    /// Whether the ScreenCaptureKit window filter may back the hosting window.
    /// The capture helper turns it off: SkyLight asserts inside that filter.
    static nonisolated(unsafe) var desktopIndependentWindowCaptureEnabled = true

    /// Forgets every remembered miss; used on display reconfiguration.
    static func clearHostingWindowMisses() {
        hostingWindowMisses.withLock { $0.removeAll() }
    }

    static func menuBarHostingWindowCandidates(
        in content: SCShareableContent,
        displayFrame: CGRect
    ) -> [SCWindow] {
        content.windows.filter { w in
            guard w.owningApplication?.bundleIdentifier == SharedConstants.menuBarHostingBundleID else {
                return false
            }
            return windowMatchesMenuBarStripGeometry(w.frame, displayFrame: displayFrame)
        }
    }

    /// While the bar is hidden, or its display shows a full-screen Space, there is a second window with nothing on it.
    internal static func hostingOrder(_ windows: [(id: CGWindowID, layer: Int)]) -> [CGWindowID] {
        let barLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
        // The highest id is the most recently realized.
        return windows.sorted { ($0.layer == barLayer ? 0 : 1, $1.id) < ($1.layer == barLayer ? 0 : 1, $0.id) }.map(\.id)
    }

    internal static func hasInk(_ image: CGImage) -> Bool {
        var alpha = [UInt8](repeating: 0, count: image.width * image.height)
        guard let context = CGContext(
            data: &alpha,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else { return true }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return alpha.contains { $0 > 12 }
    }

    static func logMenuBarHostingWindowCandidates(
        displayID: CGDirectDisplayID,
        reason: String
    ) async {
        guard isProbeLoggingEnabled() else {
            return
        }

        let content: SCShareableContent
        do {
            content = try await getShareableContent()
        } catch {
            diagLog.error("hostingCandidates[\(reason)]: SCShareableContent failed: \(error)")
            return
        }

        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            diagLog.warning("hostingCandidates[\(reason)]: display \(displayID) not found")
            return
        }

        let candidates = menuBarHostingWindowCandidates(in: content, displayFrame: display.frame)
        let descriptions = candidates
            .sorted { $0.windowID < $1.windowID }
            .map { window in
                "wid=\(window.windowID) frame=\(NSStringFromRect(window.frame))"
            }
        diagLog.info(
            "hostingCandidates[\(reason)]: displayID=\(displayID) " +
                "count=\(candidates.count) \(descriptions.joined(separator: " | "))"
        )
    }

    internal static func captureMenuBarHostingWindowLocally(
        displayID: CGDirectDisplayID,
        visibilityGeneration: UInt64,
        forLiveGeometry: Bool = false
    ) async -> MenuBarHostingCapture? {
        guard let (windows, displayFrame) = await findHostingWindows(displayID: displayID, forLiveGeometry: forLiveGeometry) else { return nil }
        var blank: MenuBarHostingCapture?
        for window in windows {
            guard isCaptureUITicketCurrent(visibilityGeneration), !Task.isCancelled else { return nil }
            let capture = await captureHostingWindow(window, displayID: displayID, displayFrame: displayFrame, visibilityGeneration: visibilityGeneration)
            // With one window the caller judges the picture, as a bar with nothing on it is blank too.
            if windows.count == 1 || capture.map({ hasInk($0.image) }) == true { return capture }
            blank = blank ?? capture
        }
        return blank
    }

    private static func captureHostingWindow(
        _ window: SCWindow,
        displayID: CGDirectDisplayID,
        displayFrame: CGRect,
        visibilityGeneration: UInt64
    ) async -> MenuBarHostingCapture? {
        // The scale comes from the display, not a ScreenCaptureKit filter:
        // building that filter trips a SkyLight assertion and aborts the helper.
        let reportedScale = displayPixelScale(displayID)

        // SkyLight first: it takes the window's own contents, where SCK shreds
        // off-screen Liquid Glass into columns.
        if let skyLightImage = Bridging.captureWindowsImage(
               windowIDs: [window.windowID],
               options: [.boundsIgnoreFraming, .bestResolution]
           ),
           let normalized = normalizedHostingCapture(
               image: skyLightImage,
               windowFrame: window.frame,
               displayFrame: displayFrame,
               reportedScale: reportedScale
           )
        {
            diagLog.debug(
                "captureMenuBarHostingWindowAsync: SkyLight took wid=\(window.windowID) " +
                    "\(skyLightImage.width)×\(skyLightImage.height)px scale=\(normalized.scale); " +
                    "ScreenCaptureKit not consulted"
            )
            return normalized
        }

        guard desktopIndependentWindowCaptureEnabled else {
            diagLog.debug(
                "captureMenuBarHostingWindowAsync: SkyLight declined wid=\(window.windowID) and the " +
                    "ScreenCaptureKit window filter is disabled in this process"
            )
            return nil
        }
        guard captureGate.remaining == nil else { return nil }
        return await captureDesktopIndependentHostingWindow(
            window,
            displayID: displayID,
            displayFrame: displayFrame,
            reportedScale: reportedScale,
            visibilityGeneration: visibilityGeneration
        )
    }

    private static func findHostingWindows(
        displayID: CGDirectDisplayID,
        forLiveGeometry: Bool
    ) async -> ([SCWindow], CGRect)? {
        if isHostingWindowMissFresh(on: displayID) {
            diagLog.debug(
                "captureMenuBarHostingWindowAsync: no MenuBarAgent hosting window on display \(displayID); " +
                    "recent miss, lookup skipped"
            )
            return nil
        }
        let content: SCShareableContent
        do {
            content = try await getShareableContentForHostingCapture(forLiveGeometry: forLiveGeometry)
        } catch is CancellationError {
            return nil
        } catch {
            diagLog.error("captureMenuBarHostingWindowAsync: SCShareableContent failed: \(error)")
            return nil
        }

        guard let displayFrame = content.displays.first(where: { $0.displayID == displayID })?.frame else {
            logHostingWindowMiss(on: displayID, "display \(displayID) not found")
            return nil
        }

        // isOnScreen is not checked: SCK reports these windows off-screen. The
        // bundle ID filter excludes per-app proxy windows.
        let candidates = menuBarHostingWindowCandidates(in: content, displayFrame: displayFrame)
        let windows = hostingOrder(candidates.map { ($0.windowID, $0.windowLayer) }).compactMap { id in candidates.first { $0.windowID == id } }

        guard !windows.isEmpty else {
            // No strip fallback: it includes app menus that would poison
            // thumbnails. A clean miss lets callers use app icons.
            logHostingWindowMiss(on: displayID, "no MenuBarAgent hosting window on display \(displayID)")
            return nil
        }
        clearHostingWindowMiss(on: displayID)
        return (windows, displayFrame)
    }

    private static func captureDesktopIndependentHostingWindow(
        _ window: SCWindow,
        displayID: CGDirectDisplayID,
        displayFrame: CGRect,
        reportedScale: CGFloat,
        visibilityGeneration: UInt64
    ) async -> MenuBarHostingCapture? {
        let pixelSize = hostingCapturePixelSize(
            windowFrame: window.frame,
            displayFrame: displayFrame,
            reportedScale: reportedScale
        )

        do {
            let image = try await captureDesktopIndependentWindowImage(
                window,
                width: pixelSize.width,
                height: pixelSize.height,
                visibilityGeneration: visibilityGeneration
            )
            guard isCaptureUITicketCurrent(visibilityGeneration) else { return nil }
            guard let normalized = normalizedHostingCapture(
                image: image,
                windowFrame: window.frame,
                displayFrame: displayFrame,
                reportedScale: reportedScale
            ) else {
                diagLog.warning(
                    "captureMenuBarHostingWindowAsync: rejected unnormalizable capture " +
                        "\(image.width)×\(image.height)px frame=\(window.frame) " +
                        "display=\(displayFrame) reportedScale=\(reportedScale)"
                )
                return nil
            }
            diagLog.debug(
                "captureMenuBarHostingWindowAsync: captured \(image.width)×\(image.height)px " +
                    "(wid=\(window.windowID)) scale=\(normalized.scale) " +
                    "pointFrame=\(normalized.windowFrame) for displayID=\(displayID)"
            )
            return normalized
        } catch is TaskTimeoutError {
            captureGate.noteHang()
            diagLog.error(
                "captureMenuBarHostingWindowAsync: SCScreenshotManager.captureImage timed out after \(Self.screenshotTimeout.components.seconds)s"
            )
            return nil
        } catch is CancellationError {
            // Debug, not error: cancellation is how a superseded capture retires.
            diagLog.debug("captureMenuBarHostingWindowAsync: capture cancelled; superseded")
            return nil
        } catch {
            diagLog.error("captureMenuBarHostingWindowAsync: SCScreenshotManager.captureImage failed: \(error)")
            return nil
        }
    }

    /// Records the miss and logs it once at warning; the same miss repeating
    /// every tick is expected and goes to debug.
    private static func logHostingWindowMiss(on displayID: CGDirectDisplayID, _ detail: String) {
        let message = "captureMenuBarHostingWindowAsync: \(detail)"
        if recordHostingWindowMiss(on: displayID) {
            diagLog.warning(message)
        } else {
            diagLog.debug(message)
        }
    }
}
