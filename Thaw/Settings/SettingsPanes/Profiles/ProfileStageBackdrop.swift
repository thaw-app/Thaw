//
//  ProfileStageBackdrop.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ImageIO
import SwiftUI
import ThawUI

/// The desktop picture a profile's menu bar is drawn over, read only where macOS asks no permission for it.
nonisolated enum DesktopPicture {
    /// Where macOS keeps the pictures it ships and the wallpapers it sets up. A picture anywhere else may be where macOS
    /// asks before an app reads it, such as Desktop, Documents or iCloud Drive, so the stage leaves it unread.
    static func readableFolders(home: URL) -> [String] {
        [
            // The system volume, not /System/Volumes, which leads back into the data volume.
            "/System/Library/",
            "/Library/Desktop Pictures/",
            home.appending(path: "Library/Application Support/com.apple.wallpaper").path(percentEncoded: false) + "/",
        ]
    }

    /// The picture's file when both it and the file it links to are in one of those folders, or nil.
    static func readableFile(_ url: URL?, home: URL) -> URL? {
        let folders = readableFolders(home: home)
        let isReadable = { (url: URL) in
            let path = url.standardizedFileURL.path(percentEncoded: false)
            return folders.contains { path.hasPrefix($0) }
        }
        guard let url, url.isFileURL, isReadable(url) else { return nil }
        let resolved = url.resolvingSymlinksInPath()
        return isReadable(resolved) ? resolved : nil
    }

    /// The picture decoded small, no more than pixels on its longer side.
    static func thumbnail(of url: URL, pixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), options as CFDictionary)
    }

    /// The stage is at most a settings page wide, so this is sharp at twice its size.
    private static let pixels = 1600

    /// The desktop picture of the display, decoded away from the main thread, or nil where it can't be read.
    @MainActor
    static func load(for displayID: CGDirectDisplayID?) async -> CGImage? {
        guard let screen = displayID.flatMap(NSScreen.screen(for:)),
              let url = readableFile(NSWorkspace.shared.desktopImageURL(for: screen), home: URL(filePath: NSHomeDirectory()))
        else { return nil }
        return await Task.detached(priority: .utility) { thumbnail(of: url, pixels: pixels) }.value
    }
}

/// Behind the stage: the desktop picture of the display the menu bar is on, softened, or, where it can't be read, a
/// gradient in the colors sampled from that desktop, or in the accent color.
struct ProfileStageBackdrop: View {
    @Environment(AppState.self) private var appState
    let displayID: CGDirectDisplayID?
    @State private var picture: CGImage?

    var body: some View {
        LinearGradient(colors: gradientColors, startPoint: .top, endPoint: .bottomTrailing)
            .overlay {
                if let picture {
                    Image(decorative: picture, scale: 1)
                        .resizable()
                        .scaledToFill()
                        // The bar is drawn over the top of the desktop, so that is the part that shows.
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .clipped()
                        .blur(radius: 3, opaque: true)
                        .transition(.opacity)
                }
            }
            .accessibilityHidden(true)
            .task(id: displayID) {
                let loaded = await DesktopPicture.load(for: displayID)
                guard !Task.isCancelled else { return }
                withThawAnimation(ThawMotion.settle, reduced: .fade) {
                    picture = loaded
                }
            }
    }

    private var gradientColors: [Color] {
        let menuBar = appState.menuBarManager
        if let palette = displayID.flatMap({ menuBar.wallpaperPalettes[$0] }),
           let first = palette.primary, let second = palette.secondary
        {
            return [first, second].map { Color(.displayP3, red: $0.red, green: $0.green, blue: $0.blue) }
        }
        if let sample = menuBar.averageColorInfo?.color {
            return [Color(cgColor: sample), Color(cgColor: sample).opacity(0.5)]
        }
        return [Color.accentColor.opacity(0.25), Color.accentColor.opacity(0.08)]
    }
}
