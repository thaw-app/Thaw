//
//  LayoutBarsSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

struct LayoutBarsSection: View {
    @Environment(AppState.self) private var appState
    let itemManager: MenuBarItemManager
    /// The Layout window's selection, shared with its item list.
    var selection: LayoutSelectionModel?
    /// In the Layout window: a one-line hint, without the controls its toolbar already has.
    var isInLayoutWindow = false
    /// Told the bars' height as it changes, so the Layout window can fit its pane to them.
    var onBarsHeightChange: ((CGFloat) -> Void)?
    /// macOS is leaving items off the bar, as the page's warning has settled it.
    var isOutOfRoom = false
    /// Under Native hiding only while editing.
    var isEditable = true
    /// The edit under Native hiding, whose button and next step share the row above the bars.
    var nativeEdit: NativeLayoutEdit?
    /// False for a host with a Done of its own.
    var ownsDefaultAction = true
    /// The items selected across the bars in Settings, which the toolbar above them acts on.
    @State private var ownSelection = LayoutSelectionModel(onMultiSelect: { FeatureTips.shared.noteMultiSelect() })
    /// One surface in Settings; the three bars as cards in the Layout window, the Pop Out Editor.
    var arrangement: FoldedMenuBar.Arrangement {
        isInLayoutWindow ? .spaced : .folded
    }

    var body: some View {
        // A header avoids row clipping 20pt below the card's top edge; no rows means no card obscuring the first bar.
        Section { /* No rows: the bars are the header. */ } header: {
            VStack(alignment: .leading, spacing: ThawSpacing.base) {
                if !isInLayoutWindow {
                    toolRow
                }
                // Wrapped, so every item and every section shows without scrolling sideways during a drag.
                FoldedMenuBar(itemManager: itemManager, arrangement: arrangement, sharedSelection: selection ?? ownSelection, wrapsRows: true, isOutOfRoom: isOutOfRoom, isEditable: isEditable)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { onBarsHeightChange?($0) }
                    .textCase(nil)
                    .font(ThawType.body)
                    .foregroundStyle(.primary)
                    // Grouped Form rows stop growing at a fixed width; match the cards in Settings and fill the Layout window, but never set the Form's minimum.
                    .containerRelativeFrame(.horizontal) { width, _ in FormCardWidth.inColumn(width, capped: !isInLayoutWindow) }.frame(minWidth: 0, maxWidth: .infinity)
            }
        } footer: {
            if isInLayoutWindow {
                // The window's toolbar has Capture and the notice; one line keeps the bars close to the list.
                Text("Drag to move items. ⌘- or ⇧-click selects several.")
                    .font(ThawType.footnote)
                    .foregroundStyle(ThawInk.supporting)
                    .help(Text(Self.dragHint))
                    // Keeps its line while locked, so Edit doesn't move the bars.
                    .opacity(isEditable ? 1 : 0)
                    .accessibilityHidden(!isEditable)
                    // The same width as the bars, which the form would otherwise centre at its row width.
                    .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in FormCardWidth.inColumn(width, capped: !isInLayoutWindow) }
            }
        }
        // A selection made while editing would keep its toolbar's moves after Done.
        .onChange(of: isEditable) { _, editable in
            if !editable {
                ownSelection.clear()
                selection?.clear()
            }
        }

        if !isInLayoutWindow {
            LayoutRefusalNotice()
        }
    }

    /// The hint and the page's actions above the bars, which several selected items swap for their own.
    private var toolRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.base) {
            HiddenItemCaptureFooter(more: Self.dragHint, searchAnchor: "layout.captureHiddenItems") {
                if let nativeEdit {
                    NativeLayoutEditStatus(edit: nativeEdit, itemManager: itemManager, ownsDefaultAction: ownsDefaultAction)
                } else if isEditable {
                    Text("Drag items between sections.")
                }
            } leading: {
                LayoutUndoButtons(history: appState.layoutHistory)
            } trailing: {
                LayoutPopOutButton()
                    .labelStyle(.iconOnly)
            }
            // The Layout window's item editor acts on its selection, so only Settings gets the toolbar.
            .layoutSelectionToolbar(selection ?? ownSelection, isEnabled: isEditable)
            // Outside the swap: selecting several items mustn't take Done away.
            if let nativeEdit {
                NativeLayoutEditButton(edit: nativeEdit, itemManager: itemManager, ownsDefaultAction: ownsDefaultAction)
                    .foregroundStyle(.primary)
            }
        }
        .textCase(nil)
        .containerRelativeFrame(.horizontal) { width, _ in FormCardWidth.inColumn(width) }
        .frame(minWidth: 0, maxWidth: .infinity)
    }

    private static let dragHint: LocalizedStringResource = "Drag items between sections, or ⌥-arrows to move the selected one. ⌘- or ⇧-click selects several. Hold ⌘ Command to drag in the menu bar."
}

/// Undo and Redo for the layout, as the Layout window's toolbar has them.
struct LayoutUndoButtons: View {
    let history: LayoutUndoState
    @Environment(\.layoutEditPhase) private var editPhase

    var body: some View {
        HStack(spacing: ThawSpacing.compact) {
            Button("Undo", systemImage: "arrow.uturn.backward") { history.undo() }
                .help(history.undoTitle)
                .disabled(!editPhase.allowsArranging || !history.canUndo)
            Button("Redo", systemImage: "arrow.uturn.forward") { history.redo() }
                .help(history.redoTitle)
                .disabled(!editPhase.allowsArranging || !history.canRedo)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.settingsGlass)
    }
}

/// Opens the Layout window, beside Capture at the page's editor. Not inside the pop-out itself.
struct LayoutPopOutButton: View {
    /// What the window is opened for: the Layout editor itself, or the groups, spacers and modules that the
    /// one-bar editor leaves to it.
    enum Purpose {
        case editor
        case arrangement
    }

    @Environment(AppState.self) private var appState
    var purpose = Purpose.editor

    var body: some View {
        if !(appState.mirroredLayout?.conditions.isLayoutWindowOpen ?? appState.navigationState.isLayoutEditorPresented) {
            Button {
                if let remote = appState.layoutRemote {
                    LayoutRemote.yieldActivation()
                    return remote.send(.page(.openLayoutWindow))
                }
                guard let screen = MenuBarLayoutEditorPanel.defaultScreen else { return }
                appState.menuBarManager.layoutEditorPanel.showWindow(on: screen)
            } label: {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: "arrow.up.forward.square")
                }
            }
            .buttonStyle(.settingsGlass)
            .help(Text(help))
        }
    }

    private var title: LocalizedStringResource {
        switch purpose {
        case .editor: "Pop Out Editor"
        case .arrangement: "Groups, Spacers and Modules"
        }
    }

    private var help: LocalizedStringResource {
        switch purpose {
        case .editor: "Opens Layout in a window that stays on this menu bar while you work."
        case .arrangement: "Opens the menu bar editor in a window, where you arrange groups, spacers and modules."
        }
    }
}
