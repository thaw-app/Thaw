//
//  ScreenCapture+MenuBarDrag.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension ScreenCapture.MenuBarHostingCapture {
    func dragSource(in bounds: CGRect) -> Self? {
        guard let mapping = cropMapping(forItemBounds: bounds), mapping.isComplete,
              let crop = image.cropping(to: mapping.clamped) else { return nil }
        return Self(image: crop, windowFrame: bounds, scale: scale)
    }
}

public extension ScreenCapture {
    enum DragPreview: Codable, Equatable, Sendable {
        case awaitingWindow
        case visible
        case empty(CGWindowID)

        /// Only an entirely clear image needs a replacement. Even a faint native image wins.
        init?(windowID: CGWindowID, image: CGImage) {
            // A gray mask can lose black glyphs. Read alpha explicitly, independent of ink color.
            let stride = image.width * 4
            guard let bitmap = CGContext(
                data: nil,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: stride,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let data = bitmap.data else { return nil }
            let bytes = data.assumingMemoryBound(to: UInt8.self)
            let hasInk = withExtendedLifetime(bitmap) {
                Swift.stride(from: 3, to: stride * image.height, by: 4).contains { bytes[$0] != 0 }
            }
            self = hasInk ? .visible : .empty(windowID)
        }
    }

    /// MenuBarAgent on macOS 27.3 moves a separate window one level above pop-up menus.
    /// Read only that window, never the composite under the pointer or a caller-supplied ID.
    static func dragPreviewForService() -> DragPreview? {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: SharedConstants.menuBarHostingBundleID)
            .first?.processIdentifier else { return nil }
        let level = CGWindowLevelForKey(.popUpMenuWindow) + 1
        for id in Bridging.getWindowList(forProcess: pid) where Bridging.getWindowLevel(for: id) == level {
            guard let frame = Bridging.getWindowBounds(for: id), let pointer = CGEvent(source: nil)?.location,
                  frame.contains(pointer), Bridging.isWindowOnScreen(id),
                  let image = Bridging.captureWindowsImage(windowIDs: [id], options: [.boundsIgnoreFraming, .bestResolution])
            else { continue }
            return DragPreview(windowID: id, image: image)
        }
        return .awaitingWindow
    }
}
