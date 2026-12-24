//
//  ProfileMenuBarStage.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// A profile's menu bar as applying it would draw it now, on the desktop picture: the items on the bar at their real
/// widths in the profile's order, with their sections named under them. Items not on the bar now aren't drawn.
struct ProfileMenuBarStage: View {
    /// Between the bar and the section names under it.
    private static let labelGap: CGFloat = 3
    /// The desktop left showing under the section names.
    private static let desktopBelow: CGFloat = 12

    @Environment(AppState.self) private var appState
    let sections: [ProfilePreviewModel.Section]
    let liveImages: [String: MenuBarItemDisplayImage]
    /// The display whose bar and desktop are drawn, or nil for the one with the active menu bar.
    var display: WorkshopDisplay?
    @State private var activeDisplay = WorkshopDisplay.current
    @State private var stageWidth: CGFloat = 0

    var body: some View {
        let display = display ?? activeDisplay
        let sections = Self.resolvingAppIDs(sections, in: liveImages)
        let bar = Self.bar(for: sections, liveImages: liveImages, barHeight: display.barHeight, stageWidth: stageWidth)
        let titles = Dictionary(sections.flatMap(\.items).map { ($0.id, $0.title) }) { first, _ in first }
        let shape = RoundedRectangle(cornerRadius: ThawRadius.card, style: .continuous)
        ZStack(alignment: .top) {
            WorkshopBackdrop(displayID: display.id)
            WorkshopBarMaterial(height: display.barHeight, fadeWidth: bar.fadeWidth)
            if bar.entries.isEmpty {
                WorkshopStageNote(text: Text("No items"))
                    .frame(maxHeight: .infinity)
            } else {
                barScroller(bar, titles: titles, display: display)
            }
        }
        .frame(height: display.barHeight + Self.labelGap + WorkshopRunLabelsRow.height + Self.desktopBelow)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { stageWidth = $0 }
        .onReceive(Self.activeDisplayMoves) { activeDisplay = .current }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.separator.opacity(0.5), lineWidth: 0.5) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Menu Bar"))
    }

    /// When the active menu bar can move to another display: a Space or app switch, or displays changing.
    private static let activeDisplayMoves = DisplayEnvironment.spaceOrDisplayChanges(
        merging: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification))
            .map { _ in () }
    )

    private func barScroller(_ bar: WorkshopBar, titles: [String: String], display: WorkshopDisplay) -> some View {
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: Self.labelGap) {
                ZStack(alignment: .topLeading) {
                    WorkshopSectionWashes(bar: bar, barHeight: display.barHeight)
                    ForEach(bar.entries) { entry in
                        if let image = Self.image(for: entry.id, in: liveImages) {
                            ProfileStageItem(
                                title: titles[entry.id] ?? entry.id,
                                image: image,
                                size: CGSize(width: entry.width, height: display.barHeight)
                            )
                            .opacity(WorkshopBar.veil(of: entry.section))
                            .offset(x: entry.minX)
                        }
                    }
                }
                .frame(width: bar.contentWidth, height: display.barHeight, alignment: .topLeading)
                WorkshopRunLabelsRow(bar: bar)
            }
            .frame(width: bar.contentWidth, alignment: .topLeading)
        }
        .scrollDisabled(!bar.scrolls)
        // A picture of a bar, which a scroller would cover.
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.trailing)
        .defaultScrollAnchor(.trailing, for: .sizeChanges)
        // In the bar's own ink, as the real bar draws its items.
        .environment(\.colorScheme, MenuBarStyleTint.colorScheme(for: appState))
    }

    /// The bar drawn: the profile's items that are on the bar now, each as wide as its picture there, in Visible and
    /// in each hidden section that holds any.
    static func bar(
        for sections: [ProfilePreviewModel.Section],
        liveImages: [String: MenuBarItemDisplayImage],
        barHeight: CGFloat,
        stageWidth: CGFloat
    ) -> WorkshopBar {
        var widths = [String: CGFloat]()
        let rows = sections.compactMap { section -> WorkshopRow? in
            let ids = section.items.map(\.id).filter { id in
                guard let image = image(for: id, in: liveImages) else { return false }
                widths[id] = drawnSize(of: image, barHeight: barHeight).width
                return true
            }
            guard let name = MenuBarSectionName(rawValue: section.key), name == .visible || !ids.isEmpty else { return nil }
            return WorkshopRow(section: name, ids: ids)
        }
        return WorkshopBar(rows: rows, widths: widths, reveal: .showing(Set(rows.map(\.section))), stageWidth: stageWidth)
    }

    /// The sections with each bare bundle ID, which profiles saved before per-item order hold, standing for that
    /// app's items on the bar now. An item the profile lists by itself stays where it's listed, and each item
    /// stands in once.
    static func resolvingAppIDs(
        _ sections: [ProfilePreviewModel.Section],
        in liveImages: [String: MenuBarItemDisplayImage]
    ) -> [ProfilePreviewModel.Section] {
        var placed = Set(sections.flatMap(\.items).map(\.id).filter { MenuBarItemTag.persistentIdentifierParts($0) != nil }
            .map(MenuBarItemTag.canonicalPersistentIdentifier))
        let liveByApp = Dictionary(grouping: liveImages.keys.sorted()) { MenuBarItemTag.persistentIdentifierParts($0)?.namespace }
        return sections.map { section in
            let items = section.items.flatMap { item -> [ProfilePreviewModel.Item] in
                guard MenuBarItemTag.persistentIdentifierParts(item.id) == nil else { return [item] }
                let standIns = (liveByApp[item.id] ?? []).filter { !placed.contains($0) }
                placed.formUnion(standIns)
                return standIns.map { ProfilePreviewModel.Item(id: $0, bundleID: item.bundleID, title: item.title) }
            }
            return ProfilePreviewModel.Section(key: section.key, items: items)
        }
    }

    static func image(for identifier: String, in liveImages: [String: MenuBarItemDisplayImage]) -> MenuBarItemDisplayImage? {
        liveImages[MenuBarItemTag.canonicalPersistentIdentifier(identifier)]
    }

    static func drawnSize(of image: MenuBarItemDisplayImage, barHeight: CGFloat) -> CGSize {
        MenuBarItemRowImage.drawnSize(of: image, height: barHeight, limit: WorkshopBar.widestItem)
    }
}

/// An item on a profile's bar, in its picture from the bar now.
private struct ProfileStageItem: View {
    let title: String
    let image: MenuBarItemDisplayImage
    let size: CGSize

    var body: some View {
        MenuBarItemGlyph(
            image: image,
            fittingHeight: size.height,
            reinksCaptures: true,
            drawnSize: ProfileMenuBarStage.drawnSize(of: image, barHeight: size.height)
        )
        .foregroundStyle(.primary)
        .frame(width: size.width, height: size.height)
        .help(Text(verbatim: title))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
    }
}

#if DEBUG
    #Preview("Profile's menu bar") {
        SettingsPagePreview { _ in
            ProfileMenuBarStage(
                sections: ProfilePreviewModel.sections(for: ProfilePreviewSamples.profile().menuBarLayout),
                liveImages: ProfilePreviewSamples.liveImages
            )
            .padding()
        }
    }
#endif
