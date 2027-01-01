//
//  CustomItemActionResolver.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Turns an action into what NSWorkspace opens, with the lookups replaceable for tests.
struct CustomItemActionResolver {
    enum Target: Equatable {
        case application(URL)
        case url(URL)
        case shortcut([String])
    }

    var applicationURL: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    var fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }

    /// Nil when the app or file is gone, or the link or name can't be opened.
    func target(for action: CustomItemAction) -> Target? {
        let target = action.target.trimmingCharacters(in: .whitespacesAndNewlines)
        switch action.kind {
        case .app:
            if !target.isEmpty, let url = applicationURL(target) {
                return .application(url)
            }
            guard let path = action.path, !path.isEmpty, fileExists(path) else { return nil }
            return .application(URL(filePath: path))
        case .file:
            guard !target.isEmpty, fileExists(target) else { return nil }
            return .url(URL(filePath: target))
        case .link:
            return Self.link(from: target).map(Target.url)
        case .shortcut:
            return Self.shortcutArguments(named: target).map(Target.shortcut)
        case .panel:
            // Thaw shows it, so there is nothing for the system to open.
            return nil
        }
    }

    /// Any link with a scheme, so apps' own links work as well as web pages.
    nonisolated static func link(from text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), let scheme = url.scheme, !scheme.isEmpty else { return nil }
        return url
    }

    /// Runs a shortcut without bringing the Shortcuts app forward, as its link would.
    nonisolated static let shortcutsTool = URL(filePath: "/usr/bin/shortcuts")

    /// The name comes after "--", so one that starts with a hyphen isn't read as an option.
    nonisolated static func shortcutArguments(named name: String) -> [String]? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : ["run", "--", name]
    }

    /// Where the app an action opens is, for its name and icon.
    func application(for action: CustomItemAction) -> URL? {
        guard action.kind == .app, case let .application(url)? = target(for: action) else { return nil }
        return url
    }
}

struct CustomItemActionRunner {
    var resolver = CustomItemActionResolver()
    var openApplication: (URL) -> Void = { url in
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    var open: (URL) -> Void = { url in
        NSWorkspace.shared.open(url)
    }

    /// False when the tool couldn't start. A shortcut that fails while it runs is logged.
    var runShortcut: ([String]) -> Bool = { arguments in
        let process = Process()
        process.executableURL = CustomItemActionResolver.shortcutsTool
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { process in
            guard process.terminationStatus != 0 else { return }
            DiagLog(category: "CustomMenuBarItems").error("Shortcut ended with status \(process.terminationStatus)")
        }
        do {
            try process.run()
            return true
        } catch {
            return false
        }
    }

    /// False when the target can't be found, so the caller can log it.
    @discardableResult
    func run(_ action: CustomItemAction) -> Bool {
        switch resolver.target(for: action) {
        case let .application(url):
            openApplication(url)
        case let .url(url):
            open(url)
        case let .shortcut(arguments):
            return runShortcut(arguments)
        case nil:
            return false
        }
        return true
    }
}
