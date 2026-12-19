//
//  WorkshopStage.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// The top of the desktop with the one menu bar across it, its apps at their real size and in their real order.
/// The desktop under the bar says what is happening: the sections' names while revealed, what letting go of a
/// handle does, and where a dragged app is hidden. In the Pocket the tray hangs from the bar, and the stage grows to
/// hold it.
struct WorkshopStage: View {
    /// The least the stage is, and all it is outside the Pocket's tray.
    nonisolated static let height: CGFloat = 140
    /// Between the bar and the section names under it.
    static let labelGap: CGFloat = 3

    @Environment(AppState.self) private var appState
    let model: WorkshopModel
    var focus: FocusState<WorkshopFocus?>.Binding
    @State private var display = WorkshopDisplay.current
    @State private var scroll = ScrollPosition()
    /// How far the bar is scrolled from its trailing end, which it keeps as it grows or shrinks.
    @State private var fromTrailing: CGFloat = 0

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ThawRadius.card, style: .continuous)
    }

    var body: some View {
        let bar = model.bar
        let velocity = autoscrollVelocity(bar)
        ZStack(alignment: .top) {
            WorkshopBackdrop(displayID: display.id)
            WorkshopBarMaterial(height: model.barHeight, fadeWidth: bar.fadeWidth)
            Group {
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: Self.labelGap) {
                        WorkshopBarContent(model: model, bar: bar, focus: focus)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(WorkshopSpace.name)).minX } action: { model.barMinX = $0 }
                        if bar.sections.count > 1 {
                            WorkshopRunLabelsRow(bar: bar)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: bar.contentWidth, alignment: .topLeading)
                }
                .scrollDisabled(!bar.scrolls)
                .scrollPosition($scroll)
                .defaultScrollAnchor(.trailing)
                .defaultScrollAnchor(.trailing, for: .sizeChanges)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentSize.width - geometry.containerSize.width - geometry.contentOffset.x
                } action: { _, distance in
                    fromTrailing = distance
                }
                .frame(height: model.barHeight + Self.labelGap + WorkshopRunLabelsRow.height, alignment: .top)
                feedback
            }
            // In the bar's own ink, as the real bar draws its items, which also reads on the desktop under it.
            .environment(\.colorScheme, MenuBarStyleTint.colorScheme(for: appState))
            if model.showsTray {
                WorkshopTrayView(model: model, ink: MenuBarStyleTint.colorScheme(for: appState), focus: focus)
                    .padding(.top, model.barHeight)
                    .padding(.trailing, WorkshopTray.margin)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity)
            }
        }
        .frame(height: model.stageHeight)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.separator.opacity(0.5), lineWidth: 0.5) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WorkshopSpace.name)) } action: { model.stageFrame = $0 }
        .onAppear { model.barHeight = display.barHeight }
        .onChange(of: model.selection.lead) { bringLeadIntoView() }
        .onChange(of: model.reveal) { bringLeadIntoView() }
        .task(id: velocity) { await scrollSteadily(at: velocity) }
        .thawAnimation(ThawMotion.quick, value: model.hiding?.isTargeted)
        .thawAnimation(ThawMotion.quick, value: model.handleMessage == nil)
        // A search opens or folds Always Hidden as it is typed, which the tray and the stage grow and shrink for.
        .thawAnimation(ThawMotion.settle, value: model.isAlwaysHiddenOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Menu Bar"))
    }

    /// Where a dragged app is hidden, and what letting go of a handle does.
    @ViewBuilder private var feedback: some View {
        if let hiding = model.hiding {
            WorkshopHideArea(name: hiding.name, isTargeted: hiding.isTargeted)
                .padding(.top, model.barHeight + WorkshopDrag.reach)
                .transition(.opacity)
        }
        if let message = model.handleMessage {
            WorkshopStageNote(text: Text(verbatim: message.text))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, ThawSpacing.row)
                .transition(.opacity)
        }
    }

    private func autoscrollVelocity(_ bar: WorkshopBar) -> CGFloat {
        guard let pointer = model.dragPointer else { return 0 }
        return WorkshopAutoscroll.velocity(
            at: pointer,
            stage: model.stageFrame,
            barHeight: model.barHeight,
            offset: bar.offset(fromTrailing: fromTrailing),
            maxOffset: bar.maxOffset
        )
    }

    /// Moves the bar at velocity until the drag leaves the end or the bar goes no further, either of which changes
    /// the velocity and so ends this task.
    private func scrollSteadily(at velocity: CGFloat) async {
        guard velocity != 0 else { return }
        let clock = ContinuousClock()
        var x = model.bar.offset(fromTrailing: fromTrailing)
        var last = clock.now
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
            let now = clock.now
            x = min(max(0, x + velocity * ((now - last) / .seconds(1))), model.bar.maxOffset)
            last = now
            scroll.scrollTo(x: x)
        }
    }

    /// Scrolls the app last chosen into view when the bar runs past the stage. The offset is worked out from the
    /// trailing end, which the bar keeps while a reveal widens it.
    private func bringLeadIntoView() {
        let bar = model.bar
        guard let lead = model.selection.lead,
              let x = bar.offset(bringing: lead, intoViewFrom: bar.offset(fromTrailing: fromTrailing))
        else { return }
        withThawAnimation(ThawMotion.settle) {
            scroll.scrollTo(x: x)
        }
    }
}

/// The bar's apps, veils over the hidden ones, and the handles between sections while they show. In the Pocket the
/// bar is the only place its Visible apps are, so it takes the keyboard, and a search marks the apps it finds.
private struct WorkshopBarContent: View {
    let model: WorkshopModel
    let bar: WorkshopBar
    var focus: FocusState<WorkshopFocus?>.Binding

    var body: some View {
        let apps = Dictionary(model.content.apps.map { ($0.id, $0) }) { first, _ in first }
        let isPocket = model.style == .pocket
        let finds = model.finds
        // Thaw's own icon is only shown in the Pocket, so the keys and a Shift-click pass over it.
        let order = bar.entries.map(\.id).filter { !isPocket || apps[$0]?.item.isControlItem != true }
        let shown = isPocket ? model.pocketOrder : []
        ZStack(alignment: .topLeading) {
            WorkshopSectionWashes(bar: bar, barHeight: model.barHeight)
            ForEach(bar.entries) { entry in
                if let app = apps[entry.id] {
                    WorkshopBarApp(
                        model: model,
                        app: app,
                        entry: entry,
                        order: order,
                        shown: shown,
                        isLead: focus.wrappedValue == .bar && model.selection.lead == app.id,
                        isFound: finds.map { $0.contains(app.id) },
                        focus: focus
                    )
                }
            }
            ForEach(bar.boundaries) { boundary in
                WorkshopHandleView(model: model, boundary: boundary)
            }
        }
        .frame(width: bar.contentWidth, height: model.barHeight, alignment: .topLeading)
        .background {
            // With Thaw's icon turned off there is none to click, so the bar itself reveals the hidden apps.
            if !isPocket, !bar.entries.contains(where: { apps[$0.id]?.item.isControlItem == true }) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.clickIcon(modifierFlags: NSEvent.modifierFlags) }
            }
        }
        .modifier(WorkshopPocketBarKeys(model: model, order: order, focus: focus))
    }
}

/// The Pocket's bar takes the keyboard as the tray does, stepping along it.
private struct WorkshopPocketBarKeys: ViewModifier {
    let model: WorkshopModel
    let order: [String]
    var focus: FocusState<WorkshopFocus?>.Binding

    func body(content: Content) -> some View {
        if model.style == .pocket {
            content
                .focusable(interactions: .edit)
                .focusEffectDisabled()
                .focused(focus, equals: .bar)
                .modifier(WorkshopKeys(model: model, order: order, columns: max(1, order.count), focus: focus))
        } else {
            content
        }
    }
}

/// An app on the stage's bar: its items' pictures side by side, veiled while it is hidden. Thaw's own icon reveals
/// and folds the hidden apps as the real one does.
private struct WorkshopBarApp: View {
    let model: WorkshopModel
    let app: IconPaneApp
    let entry: WorkshopBar.Entry
    /// The bar's apps left to right, which a Shift-click runs along.
    let order: [String]
    /// Every app the Pocket shows, which a context menu's selection comes from; none in the Sections model.
    let shown: [IconPaneApp]
    let isLead: Bool
    /// Whether the search finds it, or nil with no search.
    let isFound: Bool?
    var focus: FocusState<WorkshopFocus?>.Binding

    var body: some View {
        WorkshopAppPicture(
            model: model,
            app: app,
            width: entry.width,
            opacity: WorkshopBar.opacity(width: entry.width, veil: WorkshopBar.veil(of: entry.section), isFound: isFound),
            isLit: model.isLit(app.id, in: .stage) || isFound == true,
            isLead: isLead
        )
        .onHover { inside in
            if inside {
                model.pointerEntered(app.id, in: .stage)
            } else {
                model.pointerLeft(app.id, in: .stage)
            }
        }
        .modifier(WorkshopBarAppActions(model: model, app: app, order: order, shown: shown, focus: focus))
        .offset(x: entry.minX)
    }
}

/// An app as the stage's bar draws it, on the bar or in the Pocket's tray: its items' pictures side by side at the
/// bar's height, chosen in the accent as the library marks it, lit as the real bar marks an item, and ringed where the
/// keyboard is.
struct WorkshopAppPicture: View {
    let model: WorkshopModel
    let app: IconPaneApp
    let width: CGFloat
    let opacity: Double
    let isLit: Bool
    let isLead: Bool

    private var highlight: Color {
        if model.selection.contains(app.id) {
            Color.accentColor.opacity(0.45)
        } else if isLit {
            Color.primary.opacity(0.2)
        } else {
            Color.clear
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ThawRadius.small, style: .continuous)
        HStack(spacing: 0) {
            ForEach(model.items[app.id] ?? [app.item], id: \.uniqueIdentifier) { item in
                let width = WorkshopBar.width(of: [item])
                MenuBarItemRowImage(item: item, columnWidth: width, glyphHeight: model.barHeight)
                    .frame(width: width, height: model.barHeight)
            }
        }
        .frame(width: width, height: model.barHeight, alignment: .leading)
        .clipped()
        .opacity(opacity)
        .background { shape.fill(highlight).padding(.vertical, ThawSpacing.hairline) }
        .overlay {
            shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                .opacity(isLead ? 1 : 0)
        }
        .thawSelectionCue(isSelected: model.selection.contains(app.id), in: shape)
        .contentShape(Rectangle())
    }
}

/// Thaw's icon takes clicks; any other app is chosen by a click, as in the library, and moved by a drag, unless
/// macOS keeps it in place. In the Pocket, Thaw's icon is only shown, and the other apps have the library's menus.
private struct WorkshopBarAppActions: ViewModifier {
    let model: WorkshopModel
    let app: IconPaneApp
    let order: [String]
    let shown: [IconPaneApp]
    var focus: FocusState<WorkshopFocus?>.Binding

    func body(content: Content) -> some View {
        if app.item.isControlItem, model.style == .pocket {
            content
                .help(Text(verbatim: app.name))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: app.name))
        } else if app.item.isControlItem {
            content
                .onTapGesture { model.clickIcon(modifierFlags: NSEvent.modifierFlags) }
                .help(Text(verbatim: revealTitle))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: revealTitle))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { model.clickIcon(modifierFlags: []) }
        } else {
            content
                .onTapGesture {
                    let flags = NSEvent.modifierFlags
                    model.selection.click(app.id, command: flags.contains(.command), shift: flags.contains(.shift), in: order)
                    if model.style == .pocket {
                        focus.wrappedValue = .bar
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .named(WorkshopSpace.name))
                        .onChanged { model.drag(app, from: .stage, to: $0.location) }
                        .onEnded { _ in model.drop() },
                    isEnabled: !app.isLocked
                )
                .help(Text(verbatim: app.lockReason.map { "\(app.name)\n\($0)" } ?? app.name))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: app.name))
                .accessibilityValue(Text(app.section.localized))
                .accessibilityAddTraits(model.selection.contains(app.id) ? .isSelected : [])
                .modifier(WorkshopPocketMenus(model: model, app: app, shown: shown))
        }
    }

    private var revealTitle: String {
        IconPaneContent.sectionToggleTitle(isHidden: model.reveal.shown == .collapsed, name: .hidden)
    }
}

/// The library's menus and VoiceOver actions for an app on the Pocket's bar, where it is the only place the app is.
private struct WorkshopPocketMenus: ViewModifier {
    let model: WorkshopModel
    let app: IconPaneApp
    let shown: [IconPaneApp]

    func body(content: Content) -> some View {
        if model.style == .pocket {
            content.modifier(WorkshopAppActions(model: model, app: app, apps: shown))
        } else {
            content
        }
    }
}
