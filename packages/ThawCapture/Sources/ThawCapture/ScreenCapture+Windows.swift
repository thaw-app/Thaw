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

    /// Captures only the status runs needed to follow icons during reflow.
    static func visibleMenuBarItemBounds(displayID: CGDirectDisplayID, menuEnd: CGFloat, notch: CGRect?) async -> [CGRect]? {
        guard let ticket = captureUITicket(), !Task.isCancelled else { return nil }
        if routesThroughCaptureService {
            return await MenuBarCaptureServiceClient.liveGeometry.captureVisibleItemBounds(
                displayID: displayID, menuEnd: menuEnd, notch: notch, visibilityGeneration: ticket
            )
        }
        let capture: MenuBarHostingCapture? = if let live = captureLiveHostingWindow(on: displayID) {
            live
        } else {
            await captureMenuBarHostingWindowAsync(displayID: displayID, forLiveGeometry: true)
        }
        guard let capture, isCaptureUITicketCurrent(ticket) else { return nil }
        return capture.visibleItemBounds(on: CGDisplayBounds(displayID), menuEnd: menuEnd, notch: notch)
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
            // An opaque region is not evidence of where its icons are.
            guard ink.lowerBound > region.lowerBound || ink.upperBound < region.upperBound - 1 else { return nil }
            bounds.append(CGRect(
                x: window.minX + CGFloat(start + ink.lowerBound) / scale,
                y: window.minY,
                width: CGFloat(ink.count) / scale,
                height: window.height
            ))
        }
        return bounds.isEmpty ? nil : bounds
    }

    private static func opaqueColumns(in region: Range<Int>, bytes: UnsafePointer<UInt8>, height: Int, rowStride: Int) -> ClosedRange<Int>? {
        var first = region.upperBound
        var last = region.lowerBound - 1
        for y in 0 ..< height {
            let row = bytes + y * rowStride
            // Ignore translucent reflow remnants and skip pixels inside the known span.
            var left = region.lowerBound
            while left < first, row[left] <= 128 { left += 1 }
            first = left
            var right = region.upperBound - 1
            while right > last, row[right] <= 128 { right -= 1 }
            last = right
        }
        return first <= last ? first ... last : nil
    }
}
