//
//  TextInputExtra.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Carbon

/// The Input menu stand-in: shows the selected input source's icon, or a
/// keyboard when it has none, and lists the enabled sources in its menu so one
/// can be picked without the original.
@MainActor
final class TextInputExtra: NSObject {
    private let button: NSStatusBarButton
    private var observer: NSObjectProtocol?

    init(button: NSStatusBarButton) {
        self.button = button
        super.init()
    }

    func start() {
        refresh()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stop() {
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        observer = nil
    }

    func populate(_ menu: NSMenu) {
        let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let currentID = current.flatMap { Self.string($0, kTISPropertyInputSourceID) }
        for source in Self.selectableSources() {
            guard let name = Self.string(source, kTISPropertyLocalizedName) else { continue }
            let item = NSMenuItem(title: name, action: #selector(select(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = source
            item.image = Self.image(for: source)
            item.state = Self.string(source, kTISPropertyInputSourceID) == currentID ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let emoji = NSMenuItem(
            title: String(localized: "Show Emoji & Symbols"),
            action: #selector(showCharacterPalette),
            keyEquivalent: ""
        )
        emoji.target = self
        menu.addItem(emoji)
        let settings = NSMenuItem(
            title: String(localized: "Open Keyboard Settings…"),
            action: #selector(openKeyboardSettings),
            keyEquivalent: ""
        )
        settings.target = self
        menu.addItem(settings)
    }

    private func refresh() {
        let label = String(localized: "Input Menu")
        let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let image = current.flatMap(Self.image(for:))
            ?? NSImage(systemSymbolName: "keyboard", accessibilityDescription: label)
        button.image = image
        button.toolTip = current.flatMap { Self.string($0, kTISPropertyLocalizedName) } ?? label
        button.setAccessibilityLabel(button.toolTip)
    }

    @objc private func select(_ sender: NSMenuItem) {
        guard let object = sender.representedObject else { return }
        // swiftlint:disable:next force_cast
        TISSelectInputSource((object as! TISInputSource))
    }

    /// macOS opens no Character Viewer for a background app, even one brought forward,
    /// so Thaw presses ⌃⌘Space in the app being typed in.
    @objc private func showCharacterPalette() {
        guard let parent = ExtraRole.parentBundleIdentifier(of: Bundle.main.bundleIdentifier ?? "") else { return }
        DistributedNotificationCenter.default().postNotificationName(
            CharacterViewerChannel.notification(parent: parent),
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    @objc private func openKeyboardSettings() {
        SystemSettings.open("com.apple.Keyboard-Settings.extension")
    }

    // MARK: Input sources

    /// The sources the user has enabled and can switch to, as the original
    /// lists them: keyboard layouts and input methods, not palettes.
    private static func selectableSources() -> [TISInputSource] {
        let filter = [
            kTISPropertyInputSourceIsSelectCapable as String: true,
            kTISPropertyInputSourceIsEnabled as String: true,
        ] as CFDictionary
        let sources = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] ?? []
        return sources.filter { source in
            let category = string(source, kTISPropertyInputSourceCategory)
            return category == (kTISCategoryKeyboardInputSource as String)
        }
    }

    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }

    /// The source's icon file, else the short label macOS draws in its place, such as "TR".
    private static func image(for source: TISInputSource) -> NSImage? {
        icon(for: source) ?? badgeText(for: source).map(InputSourceBadge.image(for:))
    }

    /// Apple's own layouts have no icon file on macOS 27, only short labels under this key.
    private static let iconLabelsKey = "TISPropertyInputSourceIconLabels" as CFString

    private static func iconLabels(for source: TISInputSource) -> [String: String] {
        guard let pointer = TISGetInputSourceProperty(source, iconLabelsKey) else { return [:] }
        return Unmanaged<CFDictionary>.fromOpaque(pointer).takeUnretainedValue() as? [String: String] ?? [:]
    }

    private static func badgeText(for source: TISInputSource) -> String? {
        let labels = iconLabels(for: source)
        return InputSourceBadge.text(
            primary: labels["Primary"],
            secondary: labels["Secondary"],
            enabledPrimaries: selectableSources().compactMap { iconLabels(for: $0)["Primary"] }
        )
    }

    /// The source's own icon at menu bar size. Layouts ship an icon file;
    /// input methods may only have an IconRef, which is left to the fallback.
    private static func icon(for source: TISInputSource) -> NSImage? {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyIconImageURL) else { return nil }
        let url = Unmanaged<CFURL>.fromOpaque(pointer).takeUnretainedValue() as URL
        guard let image = NSImage(contentsOf: url) else { return nil }
        let height: CGFloat = 16
        if image.size.height > 0 {
            image.size = NSSize(width: image.size.width * height / image.size.height, height: height)
        }
        return image
    }
}

/// The badge macOS draws for a layout without an icon: its short label in a rounded outline.
enum InputSourceBadge {
    /// The primary label, with the secondary added only when another enabled layout shares the
    /// primary, as Turkish Q and Turkish F both read "TR".
    static func text(primary: String?, secondary: String?, enabledPrimaries: [String]) -> String? {
        guard let primary, !primary.isEmpty else { return nil }
        guard let secondary, !secondary.isEmpty, enabledPrimaries.count(where: { $0 == primary }) > 1 else {
            return primary
        }
        return primary + secondary
    }

    static func image(for text: String) -> NSImage {
        let font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        let textSize = (text as NSString).size(withAttributes: [.font: font])
        let size = NSSize(width: max(ceil(textSize.width) + 8, 18), height: 15)
        let image = NSImage(size: size, flipped: false) { rect in
            let outline = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 4, yRadius: 4)
            outline.lineWidth = 1.5
            NSColor.black.setStroke()
            outline.stroke()
            let origin = NSPoint(x: (rect.width - textSize.width) / 2, y: (rect.height - textSize.height) / 2)
            (text as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: NSColor.black])
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = text
        return image
    }
}
