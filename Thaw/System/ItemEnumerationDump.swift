//
//  ItemEnumerationDump.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import ThawAXCore
import ThawAXProvider

/// Diagnose stable item keys by recording raw AXExtrasMenuBar identity attributes in local JSON; no network upload.
/// thaw://dump-items?callback=<url> writes to ~/Library/Logs/Thaw/ and returns only a path and per-app summary
/// to a callback the approved sender itself handles.
enum ItemEnumerationDump {
    private static let diagLog = DiagLog(category: "ItemEnumerationDump")

    /// Include first-level children because some apps publish identity on an inner button, not the container.
    struct DumpedItem: Codable {
        let index: Int
        let occurrence: Int
        let role: String?
        let title: String?
        let identifier: String?
        let description: String?
        let help: String?
        let valueDescription: String?
        let stringValue: String?
        let frameX: Double
        let frameY: Double
        let frameWidth: Double
        let frameHeight: Double
        let childCount: Int
        /// Child identity attributes for containers that publish none.
        let innerAttributes: [Inner]?
        /// The AXPosition and AXSize frame the AX helper keeps for an item without AXFrame, which the
        /// in-process walk skips. Nil when both walks read the same frame.
        var helperFrame: HelperFrame?
    }

    struct DumpedApp: Codable {
        let bundleIdentifier: String
        let processIdentifier: Int
        let items: [DumpedItem]
    }

    struct Report: Codable {
        let timestamp: String
        let apps: [DumpedApp]
        let discovery: [DiscoveryResult]?
        /// Where MenuBarAgent draws the items, one entry per bar. Nil when it could not be read,
        /// and in reports written before this was recorded.
        let drawnBars: [DrawnBar]?
    }

    struct DiscoveryResult: Codable {
        let bundleIdentifier: String
        let processIdentifier: Int
        let result: String
    }

    @discardableResult
    static func run() -> URL? {
        var dumpedApps: [DumpedApp] = []
        var discovery: [DiscoveryResult] = []

        for runningApp in NSWorkspace.shared.runningApplications {
            var result = "application wrapper unavailable; terminated=\(runningApp.isTerminated)"
            defer {
                discovery.append(DiscoveryResult(
                    bundleIdentifier: runningApp.bundleIdentifier ?? "(unknown)",
                    processIdentifier: Int(runningApp.processIdentifier),
                    result: result
                ))
            }
            guard let app = AXHelpers.application(for: runningApp) else {
                continue
            }
            result = "extras menu bar absent or unreadable"
            guard let bar = AXHelpers.extrasMenuBar(for: app) else { continue }
            guard let children = AXHelpers.childrenIfAvailable(for: bar) else {
                result = "extras menu bar children unreadable"
                continue
            }
            result = "extras menu bar children=\(children.count)"
            guard !children.isEmpty else {
                continue
            }

            let items = dumpedItems(of: children)

            dumpedApps.append(
                DumpedApp(
                    bundleIdentifier: runningApp.bundleIdentifier ?? "(pid \(runningApp.processIdentifier))",
                    processIdentifier: Int(runningApp.processIdentifier),
                    items: items
                )
            )
        }

        let report = Report(timestamp: ISO8601DateFormatter().string(from: Date()), apps: dumpedApps, discovery: discovery, drawnBars: readDrawnBars())

        guard let fileURL = write(report) else {
            return nil
        }

        diagLog.info("dump: \(dumpedApps.reduce(0) { $0 + $1.items.count }) item(s) across \(dumpedApps.count) app(s), \(helperFramedCount(dumpedApps)) framed only by the AX helper → \(fileURL.path)")
        return fileURL
    }

    private static func dumpedItems(of children: [AXElement]) -> [DumpedItem] {
        // Match production's per-app screen-x occurrence order; read each frame only once.
        let frames = children.map { AXHelpers.frame(for: $0) }
        let xOrder = children.indices.sorted { lhs, rhs in
            (frames[lhs]?.minX ?? .infinity) < (frames[rhs]?.minX ?? .infinity)
        }

        var items: [DumpedItem] = []
        for (occurrence, childIndex) in xOrder.enumerated() {
            let child = children[childIndex]
            let frame = frames[childIndex] ?? .zero
            let innerChildren = AXHelpers.children(for: child)
            let inner = innerChildren.map(innerAttributes(of:))

            items.append(
                DumpedItem(
                    index: childIndex,
                    occurrence: occurrence,
                    role: AXHelpers.roleString(for: child),
                    title: AXHelpers.title(for: child)?.trimmed,
                    identifier: AXHelpers.identifier(for: child)?.trimmed,
                    description: AXHelpers.description(for: child)?.trimmed,
                    help: AXHelpers.help(for: child)?.trimmed,
                    valueDescription: AXHelpers.valueDescription(for: child)?.trimmed,
                    stringValue: AXHelpers.stringValue(for: child)?.trimmed,
                    frameX: frame.minX,
                    frameY: frame.minY,
                    frameWidth: frame.width,
                    frameHeight: frame.height,
                    childCount: innerChildren.count,
                    innerAttributes: inner.isEmpty ? nil : inner,
                    helperFrame: helperFrame(of: child, appFrame: frames[childIndex])
                )
            )
        }
        return items
    }

    private static func write(_ report: Report) -> URL? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(report) else {
            diagLog.error("dump: failed to encode report")
            return nil
        }

        let directory = logsDirectory()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            diagLog.error("dump: cannot create \(directory.path): \(error.localizedDescription)")
            return nil
        }

        let fileURL = directory.appendingPathComponent("item-dump-\(Int(Date().timeIntervalSince1970)).json")
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            diagLog.error("dump: write failed: \(error.localizedDescription)")
            return nil
        }
        pruneDumps(in: directory)
        return fileURL
    }

    private static func innerAttributes(of element: AXElement) -> DumpedItem.Inner {
        let attributes = AXHelpers.descendantAttributes(for: element)
        return DumpedItem.Inner(
            role: attributes.role,
            title: attributes.title?.trimmed,
            identifier: attributes.identifier?.trimmed,
            description: attributes.accessibilityDescription?.trimmed,
            help: AXHelpers.help(for: element)?.trimmed
        )
    }

    /// Sends the dump's path and summary to a callback that deliverableCallback accepted, with the app it confirmed.
    static func respond(fileURL: URL, callback: URLComponents, app: URL) {
        guard let url = callbackURL(callback, fileURL: fileURL, apps: readApps(from: fileURL)) else {
            diagLog.warning("dump: failed to compose callback URL")
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: CallbackRecipient.responseConfiguration)
    }

    private static func readApps(from fileURL: URL) -> [DumpedApp] {
        guard let data = try? Data(contentsOf: fileURL) else {
            return []
        }
        return (try? JSONDecoder().decode(Report.self, from: data))?.apps ?? []
    }

    private static func logsDirectory() -> URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        return library
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("Thaw", isDirectory: true)
    }
}

private extension String {
    /// Cap long live metric strings for readable dumps and short callback URLs.
    var trimmed: String {
        String(prefix(200))
    }
}

extension ItemEnumerationDump.DumpedItem {
    struct Inner: Codable {
        let role: String?
        let title: String?
        let identifier: String?
        let description: String?
        let help: String?
    }
}
