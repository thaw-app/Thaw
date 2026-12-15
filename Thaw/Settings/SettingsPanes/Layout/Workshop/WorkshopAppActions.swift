//
//  WorkshopAppActions.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// What VoiceOver and a right click offer for an app wherever it is drawn: each section it can go to, and for one app
/// the item menu the Layout bars open.
struct WorkshopAppActions: ViewModifier {
    @Environment(AppState.self) private var appState
    let model: WorkshopModel
    let app: IconPaneApp
    /// The apps shown around it, in order, which a context menu's selection comes from.
    let apps: [IconPaneApp]

    func body(content: Content) -> some View {
        content
            .accessibilityActions {
                ForEach(MenuBarSectionName.allCases.filter(app.canGo), id: \.self) { section in
                    Button(Self.title(of: section)) { model.send([app], to: section) }
                }
            }
            .contextMenu {
                let subject = model.selection.subject(for: app, in: apps)
                ForEach(WorkshopLibrary.targets(for: subject), id: \.self) { section in
                    Button(Self.title(of: section)) { model.send(subject.filter { $0.canGo(to: section) }, to: section) }
                }
                if subject.count == 1 {
                    Divider()
                    Button("All Actions…") { WorkshopItemMenu.show(for: app, model: model, appState: appState) }
                }
            }
    }

    /// What moving apps to section is called, in a menu, a VoiceOver action and the Pocket's toolbar.
    static func title(of section: MenuBarSectionName) -> LocalizedStringResource {
        switch section {
        case .visible: "Show"
        case .hidden: "Hide"
        case .alwaysHidden:
            LocalizedStringResource(
                "Move to Always Hidden",
                comment: "Button in the toolbar under the Layout bars: moves the selected items to Always Hidden."
            )
        }
    }
}

/// Finder's keys over a run of apps: arrows choose, Command-A takes every app shown, Escape lets go and Delete hides.
/// In the Sections model, Space or Return moves to the strip's choice.
struct WorkshopKeys: ViewModifier {
    let model: WorkshopModel
    /// The apps shown, in order.
    let order: [String]
    /// How many apps a row holds, which Up and Down step over.
    let columns: Int
    var focus: FocusState<WorkshopFocus?>.Binding
    /// Where Up and Down go from an app, for rows that hold different numbers of apps, in place of columns.
    var vertical: ((String, WorkshopSelection.Step) -> String?)?

    func body(content: Content) -> some View {
        content
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                let step = Self.step(for: press.key)
                let extending = press.modifiers.contains(.shift)
                if let vertical {
                    model.selection.step(step, extending: extending, in: order, vertical: vertical)
                } else {
                    model.selection.step(step, columns: columns, extending: extending, in: order)
                }
                return .handled
            }
            .onKeyPress(keys: [.space, .return]) { _ in
                guard model.style == .sections, model.strip.choice != nil else { return .ignored }
                focus.wrappedValue = .strip
                return .handled
            }
            .onKeyPress(keys: [.delete, .deleteForward]) { _ in
                model.hideChosen()
                return .handled
            }
            .onKeyPress(phases: .down) { press in
                guard press.modifiers.intersection([.command, .option, .control, .shift]) == .command,
                      press.characters.lowercased() == "a"
                else { return .ignored }
                model.selection.selectAll(order)
                return .handled
            }
            .onKeyPress(.escape) {
                guard !model.selection.isEmpty else { return .ignored }
                model.selection.clear()
                return .handled
            }
    }

    private static func step(for key: KeyEquivalent) -> WorkshopSelection.Step {
        switch key {
        case .leftArrow: .left
        case .rightArrow: .right
        case .upArrow: .up
        default: .down
        }
    }
}

/// Chooses the app under a right click before its menu opens, which SwiftUI's context menu can't.
struct WorkshopRightClicks: ViewModifier {
    let model: WorkshopModel
    @State private var monitor: EventMonitor?

    func body(content: Content) -> some View {
        content
            .onAppear {
                let monitor = EventMonitor.local(for: .rightMouseDown) { [model] event in
                    model.secondaryClick()
                    return event
                }
                monitor.start()
                self.monitor = monitor
            }
            .onDisappear {
                monitor?.stop()
                monitor = nil
            }
    }
}
