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
        guard captureGate.remaining == nil, let ticket = captureUITicket(), !Task.isCancelled else { return nil }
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
        // A hang in the helper has started a pause by now, so it is not repeated here.
        let image = await captureGate.run(within: screenshotTimeout) {
            await Bridging.captureWindowsImageSCK(windowIDs: windowIDs, screenBounds: screenBounds, options: option, shouldCapture: { captureGate.remaining == nil && isCaptureUITicketCurrent(ticket) })
        }
        return isCaptureUITicketCurrent(ticket) ? image : nil
    }

    /// Captures MenuBarAgent's full-width window as glyphs on transparency.
    /// A missing or unreadable hosting window returns nil.
    static func captureMenuBarHostingWindowAsync(displayID: CGDirectDisplayID) async -> MenuBarHostingCapture? {
        guard let ticket = captureUITicket(), !Task.isCancelled else { return nil }
        if routesThroughCaptureService {
            guard !isHostingWindowMissFresh(on: displayID) else { return nil }
            // Do not retry in-process: SkyLight's per-call leak stays in the helper.
            return await MenuBarCaptureServiceClient.shared.captureMenuBarHostingWindow(
                displayID: displayID,
                visibilityGeneration: ticket
            )
        }
        return await captureMenuBarHostingWindowLocally(displayID: displayID, visibilityGeneration: ticket)
    }

    /// Samples drawn status items through the helper. Nil lets the app fall back to Accessibility.
    static func visibleMenuBarItemBounds(displayID: CGDirectDisplayID, menuEnd: CGFloat, notch: CGRect?) async -> [CGRect]? {
        guard routesThroughCaptureService, let ticket = captureUITicket(), !Task.isCancelled else { return nil }
        return await MenuBarCaptureServiceClient.liveGeometry.captureVisibleItemBounds(
            displayID: displayID,
            menuEnd: menuEnd,
            notch: notch,
            visibilityGeneration: ticket
        )
    }

    /// The helper obtained a usable image, even if it could not derive item bounds.
    struct VisibleMenuBarItemSample: Sendable {
        public let bounds: [CGRect]?
    }

    /// Takes a local sample in the capture service, without routing through XPC.
    /// Nil means neither capture path provided a usable hosting image.
    static func sampleVisibleMenuBarItemsForService(
        displayID: CGDirectDisplayID,
        menuEnd: CGFloat,
        notch: CGRect?
    ) async -> VisibleMenuBarItemSample? {
        guard let ticket = captureUITicket(), !Task.isCancelled else { return nil }
        let capture: MenuBarHostingCapture? = if let live = captureLiveHostingWindow(on: displayID) {
            live
        } else {
            await captureMenuBarHostingWindowLocally(displayID: displayID, visibilityGeneration: ticket, forLiveGeometry: true)
        }
        guard let capture, isCaptureUITicketCurrent(ticket) else { return nil }
        return VisibleMenuBarItemSample(bounds: capture.visibleItemBounds(on: CGDisplayBounds(displayID), menuEnd: menuEnd, notch: notch))
    }

    /// Take only the indicated seat from the known host, never from the desktop underneath.
    static func captureDragSourceForService(displayID: CGDirectDisplayID, bounds: CGRect) -> MenuBarHostingCapture? {
        captureLiveHostingWindow(on: displayID)?.dragSource(in: bounds)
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

public extension ScreenCapture.MenuBarHostingCapture {
    private static let inkAlphaThreshold: UInt8 = 128

    /// MenuBarAgent can keep old accessibility slots after their icons disappear.
    /// Locate the opaque glyphs without counting the app menus or the notch itself.
    func visibleItemBounds(on screen: CGRect, menuEnd: CGFloat, notch: CGRect?) -> [CGRect]? {
        let window = windowFrame
        guard scale > 0, menuEnd.isFinite, abs(window.minX - screen.minX) <= 1, abs(window.maxX - screen.maxX) <= 1 else {
            return nil
        }
        func column(at x: CGFloat, rounding: FloatingPointRoundingRule) -> Int {
            let pixels = ((x - window.minX) * scale).rounded(rounding)
            return Int(min(max(pixels, 0), CGFloat(image.width)))
        }
        let start = column(at: menuEnd, rounding: .up)
        guard start < image.width,
              let strip = image.cropping(to: CGRect(x: start, y: 0, width: image.width - start, height: image.height)),
              let mask = CGContext(
                  data: nil,
                  width: strip.width,
                  height: strip.height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceGray(),
                  bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
              ), let data = mask.data
        else { return nil }
        mask.draw(strip, in: CGRect(x: 0, y: 0, width: strip.width, height: strip.height))

        let regions: [Range<Int>] = if let notch, notch.minX.isFinite, notch.maxX.isFinite {
            [
                0 ..< max(0, column(at: notch.minX, rounding: .down) - start),
                max(0, column(at: notch.maxX, rounding: .up) - start) ..< strip.width,
            ]
        } else {
            [0 ..< strip.width]
        }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        var bounds: [CGRect] = []
        for region in regions where !region.isEmpty {
            guard let ink = Self.opaqueColumns(in: region, bytes: bytes, height: strip.height, rowStride: mask.bytesPerRow)
            else { continue }
            // Edge glyphs can span the crop without filling it. Reject a solid background, not those glyphs.
            if ink.lowerBound == region.lowerBound, ink.upperBound == region.upperBound - 1,
               Self.isOpaque(region, bytes: bytes, height: strip.height, rowStride: mask.bytesPerRow)
            {
                return nil
            }
            bounds.append(CGRect(
                x: window.minX + CGFloat(start + ink.lowerBound) / scale,
                y: window.minY,
                width: CGFloat(ink.count) / scale,
                height: window.height
            ))
        }
        return bounds.isEmpty ? nil : bounds
    }

    private static func isOpaque(_ region: Range<Int>, bytes: UnsafePointer<UInt8>, height: Int, rowStride: Int) -> Bool {
        for y in 0 ..< height {
            let row = bytes + y * rowStride
            if region.contains(where: { row[$0] <= inkAlphaThreshold }) { return false }
        }
        return true
    }

    private static func opaqueColumns(in region: Range<Int>, bytes: UnsafePointer<UInt8>, height: Int, rowStride: Int) -> ClosedRange<Int>? {
        var first = region.upperBound
        var last = region.lowerBound - 1
        for y in 0 ..< height {
            let row = bytes + y * rowStride
            // Ignore translucent reflow remnants and skip pixels inside the known span.
            var left = region.lowerBound
            while left < first, row[left] <= inkAlphaThreshold { left += 1 }
            first = left
            var right = region.upperBound - 1
            while right > last, row[right] <= inkAlphaThreshold { right -= 1 }
            last = right
        }
        return first <= last ? first ... last : nil
    }
}
