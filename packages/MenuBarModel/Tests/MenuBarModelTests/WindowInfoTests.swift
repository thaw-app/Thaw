//
//  WindowInfoTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
@testable import MenuBarModel
import Testing

@Suite("Window info rules")
struct WindowInfoTests {
    /// No process runs under this ID, so owningApplication is nil and the rules fall back to the owner name.
    private static let unusedPID: pid_t = 999_999

    private static func window(
        _ id: CGWindowID = 1,
        bounds: CGRect = CGRect(x: 0, y: 0, width: 100, height: 100),
        layer: Int = 0,
        title: String? = nil,
        ownerName: String? = nil,
        isOnScreen: Bool = true
    ) -> WindowInfo {
        WindowInfo(
            windowID: id,
            ownerPID: unusedPID,
            bounds: bounds,
            layer: layer,
            title: title,
            ownerName: ownerName,
            isOnScreen: isOnScreen
        )
    }

    private static func layer(_ key: CGWindowLevelKey, offset: Int = 0) -> Int {
        Int(CGWindowLevelForKey(key)) + offset
    }

    @Test("Only a window the Window Server owns counts as one of its windows")
    func windowServerWindow() {
        #expect(Self.window(ownerName: "Window Server").isWindowServerWindow)
        #expect(!Self.window(ownerName: "Dock").isWindowServerWindow)
        #expect(!Self.window(ownerName: nil).isWindowServerWindow)
    }

    @Test("A wallpaper title from the Dock or WindowManager marks the desktop picture, found by owner name when the app is unknown")
    func wallpaperWindow() {
        #expect(Self.window(title: "Wallpaper-Display-1", ownerName: "Dock").isWallpaperWindow)
        #expect(Self.window(title: "Wallpaper", ownerName: "WindowManager").isWallpaperWindow)
        #expect(!Self.window(title: "Wallpaper-Display-1", ownerName: "Finder").isWallpaperWindow, "another owner's window is not the wallpaper")
        #expect(!Self.window(title: "Desktop", ownerName: "Dock").isWallpaperWindow, "the Dock's other windows are not the wallpaper")
        #expect(!Self.window(title: nil, ownerName: "Dock").isWallpaperWindow)
    }

    @Test("Menu, status and main menu levels are menu related, and so is anything the Window Server owns")
    func menuRelated() {
        #expect(Self.window(layer: Self.layer(.popUpMenuWindow)).isMenuRelated)
        #expect(Self.window(layer: Self.layer(.popUpMenuWindow, offset: -1)).isMenuRelated, "some menus sit one level below")
        #expect(Self.window(layer: Self.layer(.statusWindow)).isMenuRelated)
        #expect(Self.window(layer: Self.layer(.mainMenuWindow)).isMenuRelated)
        #expect(Self.window(layer: 0, ownerName: "Window Server").isMenuRelated)
        #expect(!Self.window(layer: 0, ownerName: "Finder").isMenuRelated)
        #expect(!Self.window(layer: Self.layer(.popUpMenuWindow, offset: -2)).isMenuRelated)
    }

    @Test("A window survives being encoded and decoded, and equal windows hash alike")
    func codableRoundTrip() throws {
        let original = Self.window(7, bounds: CGRect(x: 10.5, y: 0, width: 24, height: 22), layer: 25, title: "Item", ownerName: "App", isOnScreen: false)
        let decoded = try JSONDecoder().decode(WindowInfo.self, from: JSONEncoder().encode(original))

        #expect(decoded == original)
        #expect(Set([original, decoded]).count == 1)
        #expect(decoded.title == "Item")
        #expect(!decoded.isOnScreen)
        #expect(Self.window(7, title: "Other") != original)
    }

    @Test("A window the window server has no description for reads as gone")
    func missingWindow() {
        let missing: CGWindowID = .max
        #expect(WindowInfo(windowID: missing) == nil)
        #expect(WindowInfo.createWindows(from: [missing]).isEmpty)
        #expect(Self.window(missing).currentBounds() == nil)
    }

    @Test("A hit test far from every window of this process is safe on and off the main thread")
    func hitTestAwayFromOwnWindows() async {
        let far = CGPoint(x: -1e7, y: -1e7)
        #expect(!WindowInfo.isUnsafeAccessibilityHitTest(at: far))
        let offMain = await Task.detached { WindowInfo.isUnsafeAccessibilityHitTest(at: far) }.value
        #expect(!offMain)
    }
}

@Suite("Window info lookups on a display", .enabled(if: !CGDisplayBounds(CGMainDisplayID()).isEmpty))
struct WindowInfoDisplayLookupTests {
    private static let display = CGMainDisplayID()
    private static let frame = CGDisplayBounds(CGMainDisplayID())

    private static func window(
        _ id: CGWindowID,
        bounds: CGRect,
        layer: Int = 0,
        title: String? = nil,
        ownerName: String? = nil,
        isOnScreen: Bool = true
    ) -> WindowInfo {
        WindowInfo(windowID: id, ownerPID: 999_999, bounds: bounds, layer: layer, title: title, ownerName: ownerName, isOnScreen: isOnScreen)
    }

    /// A window the Window Server draws as a display's menu bar backdrop.
    private static func backdrop(
        _ id: CGWindowID = 1,
        bounds: CGRect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: 24),
        layer: Int = Int(kCGMainMenuWindowLevel),
        title: String? = "Menubar",
        ownerName: String? = "Window Server",
        isOnScreen: Bool = true
    ) -> WindowInfo {
        window(id, bounds: bounds, layer: layer, title: title, ownerName: ownerName, isOnScreen: isOnScreen)
    }

    @Test("The wallpaper window of a display is the first wallpaper inside its frame")
    func wallpaperOnDisplay() {
        let beside = Self.window(1, bounds: Self.frame.offsetBy(dx: Self.frame.width, dy: 0), title: "Wallpaper-Display-2", ownerName: "Dock")
        let notWallpaper = Self.window(2, bounds: Self.frame, title: "Desktop", ownerName: "Dock")
        let wanted = Self.window(3, bounds: Self.frame, title: "Wallpaper-Display-1", ownerName: "Dock")
        let later = Self.window(4, bounds: Self.frame, title: "Wallpaper-Display-1", ownerName: "WindowManager")

        #expect(WindowInfo.wallpaperWindow(from: [beside, notWallpaper, wanted, later], for: Self.display)?.windowID == 3)
        #expect(WindowInfo.wallpaperWindow(from: [beside, notWallpaper], for: Self.display) == nil)
        #expect(WindowInfo.wallpaperWindow(from: [], for: Self.display) == nil)
    }

    @Test("The menu bar window of a display is the Window Server's on-screen backdrop at the main menu level")
    func menuBarBackdrop() {
        #expect(WindowInfo.menuBarWindow(from: [Self.backdrop(5)], for: Self.display)?.windowID == 5)
        #expect(WindowInfo.menuBarWindow(from: [], for: Self.display) == nil)
    }

    @Test("A window missing any one part of the backdrop is not the menu bar window")
    func menuBarBackdropNeedsEveryPart() {
        let notBackdrops = [
            Self.backdrop(ownerName: "Finder"),
            Self.backdrop(isOnScreen: false),
            Self.backdrop(layer: 0),
            Self.backdrop(title: "Menu"),
            Self.backdrop(title: nil),
            Self.backdrop(bounds: Self.frame.offsetBy(dx: Self.frame.width, dy: 0)),
        ]
        for window in notBackdrops {
            #expect(WindowInfo.menuBarWindow(from: [window], for: Self.display) == nil)
        }
        #expect(WindowInfo.menuBarWindow(from: notBackdrops + [Self.backdrop(9)], for: Self.display)?.windowID == 9)
    }
}
