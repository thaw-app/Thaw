//
//  IconPane+Sidebar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

extension IconPane {
    /// The commands that change how the pane shows its apps, which leave it open.
    func arrange(_ command: IconPaneCommand) {
        switch command {
        case let .chooseLayout(layout):
            state.chooseAppListLayout(layout)
        case let .fold(card):
            window?.settle(for: PanelMetrics.foldSettle)
            withThawAnimation(ThawMotion.settle) {
                state.toggleFold(card)
            }
        case let .dragStarted(ids):
            beginDrag(ids)
        case let .holdOpen(card):
            withThawAnimation(ThawMotion.settle) {
                state.holdOpenForDrag(card)
            }
        case .more:
            popUp(IconPaneMoreMenu.menu(for: state.shown, run: runFromMenu), under: \.moreAnchor)
        case .profilesMenu:
            popUp(IconPaneProfilesMenu.menu(for: state.shown, run: runFromMenu), under: \.profilesAnchor)
        default:
            break
        }
    }

    /// A drag of apps began, unless the button is already up: a drop asks for the dragged apps again as it lands.
    /// The drag ends when the button comes up, unless the drop it makes ends it first.
    private func beginDrag(_ ids: [String]) {
        guard !state.isDragging, dragWatch.isButtonDown() else { return }
        withThawAnimation(ThawMotion.settle) {
            state.beginDrag(ids)
        }
        dragWatch.start { [weak self] in
            self?.endDrag(landedIn: nil)
        }
    }

    /// The drag ended, dropping its apps in card or nowhere. The cards it opened shrink once they have settled.
    func endDrag(landedIn card: IconPaneCard?) {
        dragWatch.stop()
        guard state.isDragging else { return }
        window?.settle(for: PanelMetrics.foldSettle)
        withThawAnimation(ThawMotion.settle) {
            state.endDrag(landedIn: card)
        }
    }

    /// A sidebar menu, under the button or row at anchor. It opens once the click or key that asked for it has been
    /// handled, since a menu holds the main thread while it's open.
    private func popUp(_ menu: NSMenu, under anchor: KeyPath<IconPaneState, NSView?>) {
        Task { [weak self] in
            guard let anchor = self?.state[keyPath: anchor], anchor.window != nil else { return }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.maxY + ThawSpacing.tight), in: anchor)
        }
    }

    private var runFromMenu: (IconPaneCommand) -> Void {
        { [weak self] command in
            self?.run(command)
        }
    }
}

/// Waits for the mouse button that drags apps to come up. Tests hold the button down themselves.
final class IconPaneDragWatch {
    var isButtonDown: () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 }
    private var task: Task<Void, Never>?

    /// Calls ended a moment after the button comes up: a drop runs its move just after, and ends the drag in its
    /// card first.
    func start(ended: @escaping () -> Void) {
        task?.cancel()
        task = Task { [weak self] in
            // A cancelled sleep throws at once, so the loop ends with it rather than spinning on the main thread.
            do {
                while self?.isButtonDown() == true {
                    try await Task.sleep(for: .milliseconds(50))
                }
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            ended()
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
