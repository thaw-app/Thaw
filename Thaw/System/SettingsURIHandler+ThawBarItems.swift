//
//  SettingsURIHandler+ThawBarItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import CryptoKit
import MenuBarModel

/// What get-items, get-item-image and open-item reach: the sources the Thaw Bar draws from.
struct PartnerItemsEnvironment {
    /// The sections the Thaw Bar shows, so the only ones a partner can read or open.
    static let sections: [MenuBarSection.Name] = [.hidden, .alwaysHidden]

    var source: (MenuBarSection.Name) -> any ThawBarSource
    /// The display a UUID names, or for nil the one the Thaw Bar opens on; nil when it isn't connected.
    var display: (String?) -> CGDirectDisplayID?
    /// The app to open a callback with, nil unless the requesting app itself handles it.
    var callbackApp: (URL, SettingsURISender) -> URL?
    /// Told of each get-items an approved app sends, with its section and whether it said it presents the items.
    var noteItemsRequest: @MainActor (String, MenuBarSection.Name, Bool) -> Void = { _, _, _ in
        // Callers that do not track partner requests ignore this notification.
    }
}

extension PartnerItemsEnvironment {
    init(appState: AppState) {
        self.init(
            source: { ThawBarItemSource(appState: appState, section: $0) },
            display: { uuid in
                guard let uuid else {
                    return NSScreen.activeMenuBarScreenOrMain?.displayID
                }
                return NSScreen.screens.first {
                    Bridging.getDisplayUUIDString(for: $0.displayID)?.caseInsensitiveCompare(uuid) == .orderedSame
                }?.displayID
            },
            callbackApp: { CallbackRecipient.application(for: $0, sender: $1) },
            noteItemsRequest: { ThawBarHandOff.shared.noteItemsRequest(from: $0, for: $1, presents: $2) }
        )
    }
}

extension LauncherURIPayload {
    struct ThawBarItems: Codable, Equatable, Sendable {
        var version = LauncherURIPayload.version
        /// False until Thaw has read the menu bar, so an empty list means "not yet" rather than "none".
        let hasFoundItems: Bool
        let items: [Item]
    }

    struct ItemImage: Codable, Equatable, Sendable {
        var version = LauncherURIPayload.version
        let id: String
        /// The picture the Thaw Bar draws, as base64 PNG.
        let png: String
        /// Points; the PNG is this times scale in pixels.
        let width: Double
        let height: Double
        let scale: Double
        /// A template is a shape to draw in the receiver's own ink.
        let isTemplate: Bool
        /// The pictureId get-items lists for this picture.
        let pictureId: String?
    }

    struct ItemOpening: Codable, Equatable, Sendable {
        var version = LauncherURIPayload.version
        let id: String
        /// "opened", "notOpened" or "itemUnavailable".
        let outcome: String
    }
}

extension SettingsURIHandler {
    /// Answers get-items, get-item-image and open-item from the Thaw Bar's own sources.
    /// Returns nil when the request gets no answer at all: get-items without a response mechanism,
    /// or a picture whose callback the requesting app doesn't handle itself.
    static func thawBarResponse(
        to request: LauncherURIRequest,
        sender: SettingsURISender?,
        environment: PartnerItemsEnvironment,
        requestId: String
    ) async -> [String: Any]? {
        let operation = request.operation
        let query = request.thawBar ?? SettingsURIThawBarQuery(section: nil, displayUUID: nil, button: nil)
        if operation == .getItems, !request.hasResponseMechanism {
            diagLog.warning("Launcher URI get-items: provide callback=<url> or broadcast=true")
            return nil
        }
        // Pictures come from screen recordings, so like dump-items they go only to the requester's own app.
        if operation == .getItemImage {
            guard let sender, ItemEnumerationDump.deliverableCallback(request.callback, senderApp: { environment.callbackApp($0, sender) }) != nil else {
                diagLog.warning("Launcher URI get-item-image: refusing a callback the requesting app does not handle")
                return nil
            }
        }
        guard let display = environment.display(query.displayUUID) else {
            return thawBarFailure("displayUnavailable", details: "No connected display has this UUID", operation: operation, requestId: requestId)
        }
        if operation == .getItems {
            return itemsResponse(to: query, sender: sender, display: display, environment: environment, requestId: requestId)
        }
        guard let id = request.identifier else {
            return thawBarFailure(LauncherURIResponse.invalidRequest, details: "Provide id=<item id>", operation: operation, requestId: requestId)
        }
        guard case let (source, entry)? = locate(id, on: display, environment: environment) else {
            return thawBarFailure("itemUnavailable", details: "The Thaw Bar has no item with this id", payload: opening(id, "itemUnavailable", operation), operation: operation, requestId: requestId)
        }
        if operation == .getItemImage {
            return imageResponse(for: entry, from: source, requestId: requestId)
        }
        return await openResponse(entry, from: source, button: query.button, display: display, requestId: requestId)
    }

    private static func itemsResponse(
        to query: SettingsURIThawBarQuery,
        sender: SettingsURISender?,
        display: CGDirectDisplayID,
        environment: PartnerItemsEnvironment,
        requestId: String
    ) -> [String: Any] {
        let section: MenuBarSection.Name? = if let value = query.section { thawBarSection(value) } else { .hidden }
        guard let section else {
            return thawBarFailure(LauncherURIResponse.invalidRequest, details: "section is hidden or alwaysHidden", operation: .getItems, requestId: requestId)
        }
        if let sender {
            environment.noteItemsRequest(sender.bundleIdentifier, section, query.presents)
        }
        let source = environment.source(section)
        let items = source.entries(on: display).map { entry in
            var item = launcherItem(entry.item, in: section)
            item.pictureId = source.picture(for: entry).flatMap(pictureID)
            return item
        }
        return LauncherURIResponse.success(
            LauncherURIPayload.ThawBarItems(hasFoundItems: source.hasFoundItems, items: items),
            operation: .getItems,
            requestId: requestId
        )
    }

    private static func imageResponse(for entry: ThawBarEntry, from source: any ThawBarSource, requestId: String) -> [String: Any] {
        guard let picture = source.picture(for: entry), let image = itemImage(picture, id: entry.id) else {
            return thawBarFailure("pictureUnavailable", details: "The item has no picture yet", operation: .getItemImage, requestId: requestId)
        }
        return LauncherURIResponse.success(image, operation: .getItemImage, requestId: requestId)
    }

    private static func openResponse(
        _ entry: ThawBarEntry,
        from source: any ThawBarSource,
        button value: String?,
        display: CGDirectDisplayID,
        requestId: String
    ) async -> [String: Any] {
        let button: CGMouseButton
        switch value?.lowercased() {
        case nil, "left": button = .left
        case "right": button = .right
        default:
            return thawBarFailure(LauncherURIResponse.invalidRequest, details: "button is left or right", operation: .openItem, requestId: requestId)
        }
        let opened = await source.open(entry, with: button, on: display)
        diagLog.info("Launcher URI open-item: \(entry.id) -> \(opened ? "opened" : "not opened")")
        let payload = opening(entry.id, opened ? "opened" : "notOpened", .openItem)
        guard opened else {
            return thawBarFailure("notOpened", details: "The item did not open", payload: payload, operation: .openItem, requestId: requestId)
        }
        return LauncherURIResponse.success(payload, operation: .openItem, requestId: requestId)
    }

    /// The entry with id among the Thaw Bar's sections, and the source that lists it.
    private static func locate(
        _ id: String,
        on display: CGDirectDisplayID,
        environment: PartnerItemsEnvironment
    ) -> (any ThawBarSource, ThawBarEntry)? {
        for section in PartnerItemsEnvironment.sections {
            let source = environment.source(section)
            if let entry = source.entries(on: display).first(where: { $0.id == id }) {
                return (source, entry)
            }
        }
        return nil
    }

    private static func thawBarSection(_ value: String) -> MenuBarSection.Name? {
        PartnerItemsEnvironment.sections.first { $0.rawValue.caseInsensitiveCompare(value) == .orderedSame }
    }

    /// The picture as PNG with its size in points, or nil when it can't be rendered.
    private static func itemImage(_ picture: MenuBarItemDisplayImage, id: String) -> LauncherURIPayload.ItemImage? {
        let size = picture.pointSize
        guard let cgImage = cgImage(of: picture), size.width > 0,
              let png = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
        else {
            return nil
        }
        return LauncherURIPayload.ItemImage(
            id: id,
            png: png.base64EncodedString(),
            width: size.width,
            height: size.height,
            scale: Double(cgImage.width) / size.width,
            isTemplate: isTemplate(picture),
            pictureId: pictureID(picture)
        )
    }

    /// macOS inks an icon for the wallpaper behind it, so a black one would vanish on a partner's dark background.
    private static func isTemplate(_ picture: MenuBarItemDisplayImage) -> Bool {
        if case let .capture(capture) = picture {
            return capture.isSingleInkGlyph
        }
        return picture.isTemplate
    }

    private static func cgImage(of picture: MenuBarItemDisplayImage) -> CGImage? {
        switch picture {
        case let .capture(capture): capture.cgImage
        case let .icon(image): image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
    }

    /// The same for two pictures that look the same, so a partner can keep the ones it has. Nil when the pixels can't be read.
    private static func pictureID(_ picture: MenuBarItemDisplayImage) -> String? {
        guard let image = cgImage(of: picture), let pixels = image.dataProvider?.data as Data? else { return nil }
        var hash = SHA256()
        hash.update(data: pixels)
        hash.update(data: Data("\(image.width)x\(image.height) \(picture.pointSize) \(isTemplate(picture))".utf8))
        return SettingsURISender.hexString(Data(hash.finalize().prefix(16)))
    }

    /// Only open-item carries its outcome in data; the other operations answer an error with none.
    private static func opening(_ id: String, _ outcome: String, _ operation: LauncherURIOperation) -> LauncherURIPayload.ItemOpening? {
        operation == .openItem ? LauncherURIPayload.ItemOpening(id: id, outcome: outcome) : nil
    }

    private static func thawBarFailure(
        _ error: String,
        details: String,
        payload: LauncherURIPayload.ItemOpening? = nil,
        operation: LauncherURIOperation,
        requestId: String
    ) -> [String: Any] {
        LauncherURIResponse.failure(error, details: details, payload: payload, operation: operation, requestId: requestId)
    }
}
