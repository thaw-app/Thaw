//
//  MenuBarLook.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Whether the menu bar is drawn dark, which follows the wallpaper and not the system's light or dark. Reads the
/// same SkyLight value as Bridging.isMenuBarDark, looked up here because the helper links no other package.
enum MenuBarLook {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias CurrentSpace = @convention(c) (Int32, CFString) -> UInt64
    private typealias ThemeOnSpace = @convention(c) (UInt64) -> Int32

    /// The look of Control Center's own panels on a screen, and dark where macOS doesn't say, as there.
    static func appearance(on screen: NSScreen) -> NSAppearance? {
        appearance(menuBarIsDark: isDark(on: screen))
    }

    static func appearance(menuBarIsDark: Bool?) -> NSAppearance? {
        NSAppearance(named: menuBarIsDark == false ? .aqua : .darkAqua)
    }

    private static func isDark(on screen: NSScreen) -> Bool? {
        guard let connection = symbol("CGSMainConnectionID", as: MainConnection.self),
              let currentSpace = symbol("CGSManagedDisplayGetCurrentSpace", as: CurrentSpace.self),
              let theme = symbol("SLSGetMenuAppearanceThemeOnSpace", as: ThemeOnSpace.self),
              let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue(),
              let name = CFUUIDCreateString(nil, uuid)
        else { return nil }
        let space = currentSpace(connection(), name)
        return space == 0 ? nil : theme(space) != 0
    }

    private static func symbol<Function>(_ name: String, as _: Function.Type) -> Function? {
        // -2 is RTLD_DEFAULT, which Swift doesn't import.
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: Function.self) }
    }
}
