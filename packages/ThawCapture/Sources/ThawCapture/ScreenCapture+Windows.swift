//
//  ScreenCapture+Windows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CoreGraphics
import MenuBarModel

public extension ScreenCapture {
    // MARK: Capture Window(s)

    /// Captures a composite image of an array of windows.
    ///
    /// The windows are composited front to back, in the order of windowIDs.
    ///
    /// ScreenCaptureKit's content filter is bounded by the display: a window
    /// outside display bounds fails the capture with -3812 for a display
    /// filter and -3811 for a window one. That holds for everything Thaw
    /// captures, since status items have no WindowServer windows of their own
    /// and the item cache filters concealed items off this path.
    ///
    /// - Parameters:
    ///   - windowIDs: The identifiers of the windows to capture.
    ///   - screenBounds: The bounds to capture, specified in screen coordinates.
    ///     Pass nil to capture the minimum rectangle that encloses the windows.
    ///   - option: Options that specify which parts of the windows are captured.
    static func captureWindows(
        with windowIDs: [CGWindowID],
        screenBounds: CGRect? = nil,
        option: CGWindowImageOption = []
    ) async -> CGImage? {
        guard let ticket = captureUITicket(), !Task.isCancelled else { return nil }
        if routesThroughCaptureService,
           let viaService = await MenuBarCaptureServiceClient.shared.captureWindows(
               with: windowIDs,
               screenBounds: screenBounds,
               option: option,
               visibilityGeneration: ticket
           )
        {
            return viaService
        }
        let image = await Bridging.captureWindowsImageSCK(windowIDs: windowIDs, screenBounds: screenBounds, options: option, shouldCapture: { isCaptureUITicketCurrent(ticket) })
        return isCaptureUITicketCurrent(ticket) ? image : nil
    }

    /// Captures the host for visibility transitions, where enumeration can miss several frames.
    static func captureMenuBarHostingWindowForLiveGeometry(displayID: CGDirectDisplayID) async -> MenuBarHostingCapture? {
        guard let ticket = captureUITicket(), !Task.isCancelled else { return nil }
        if routesThroughCaptureService {
            return await MenuBarCaptureServiceClient.liveGeometry.captureMenuBarHostingWindow(
                displayID: displayID, forLiveGeometry: true, visibilityGeneration: ticket
            )
        }
        if let capture = captureLiveHostingWindow(on: displayID) {
            return isCaptureUITicketCurrent(ticket) ? capture : nil
        }
        return await captureMenuBarHostingWindowAsync(displayID: displayID, forLiveGeometry: true)
    }

    /// Follow the live strip without enumerating ScreenCaptureKit content during a reveal.
    private static func captureLiveHostingWindow(on displayID: CGDirectDisplayID) -> MenuBarHostingCapture? {
        let display = CGDisplayBounds(displayID)
        guard display.width > 0,
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: SharedConstants.menuBarHostingBundleID)
                  .first?.processIdentifier
        else { return nil }

        // Unlike the process menu-bar list, the owner-scoped list excludes proxy
        // windows and can find the off-screen host even inside the capture helper.
        var best: (id: CGWindowID, frame: CGRect)?
        for id in Bridging.getWindowList(forProcess: pid) where id > (best?.id ?? 0) {
            guard let frame = Bridging.getWindowBounds(for: id),
                  windowMatchesMenuBarStripGeometry(frame, displayFrame: display)
            else { continue }
            best = (id, frame)
        }
        guard let best, let image = Bridging.captureWindowsImage(
            windowIDs: [best.id], options: [.boundsIgnoreFraming, .bestResolution]
        ) else { return nil }
        return normalizedHostingCapture(
            image: image, windowFrame: best.frame, displayFrame: display, reportedScale: displayPixelScale(displayID)
        )
    }
}
