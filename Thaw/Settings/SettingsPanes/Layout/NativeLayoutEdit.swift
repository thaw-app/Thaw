//
//  NativeLayoutEdit.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Observation
import SwiftUI

/// The hold is one counter for all of Thaw: a surface that never gives its share back freezes overflow until Thaw quits.
@MainActor
@Observable
final class NativeLayoutEdit {
    private(set) var isEditing = false
    private var isCapturing = false
    /// The app's layout, in the settings process, where the app holds overflow and takes the pictures.
    @ObservationIgnored private weak var page: MirroredSectionController?
    @ObservationIgnored private var share: OverflowHoldShare?

    var isCapturingPictures: Bool {
        isCapturing || page?.isCapturingPictures == true
    }

    /// Has the app hold overflow still until the edit ends.
    func begin(on page: MirroredSectionController) {
        self.page = page
        let remote = page.remote
        begin(acquire: { remote.send(.page(.arrange(true))) }, release: { remote.send(.page(.arrange(false))) })
    }

    /// Items with no picture are photographed first, in the one run every Layout surface shares.
    func begin(itemManager: MenuBarItemManager) {
        begin(acquire: itemManager.holdOverflowWhileArranging, release: itemManager.releaseOverflowAfterArranging)
        guard isEditing, let cache = itemManager.host.imageCache(), cache.editNeedsPictures else { return }
        isCapturing = true
        Task { @MainActor [weak self] in
            await itemManager.editPictureRun.join { await cache.captureMissingPicturesForEditing() }
            self?.isCapturing = false
        }
    }

    /// For a test that watches the hold itself.
    func begin(hold: OverflowArrangingHold) {
        begin(acquire: hold.acquire, release: hold.relinquish)
    }

    private func begin(acquire: () -> Void, release: @escaping @MainActor () -> Void) {
        guard !isEditing else { return }
        acquire()
        share = OverflowHoldShare(release: release)
        isEditing = true
    }

    /// Safe to call any number of times.
    func end() {
        isEditing = false
        share?.relinquish()
        share = nil
    }
}

/// Given back at the latest when deallocated, so an edit lost with its view cannot freeze overflow.
@MainActor
final class OverflowHoldShare {
    private var release: (@MainActor () -> Void)?

    init(release: @escaping @MainActor () -> Void) {
        self.release = release
    }

    func relinquish() {
        let pending = release
        release = nil
        pending?()
    }

    isolated deinit {
        relinquish()
    }
}

enum LayoutEditPhase: Equatable {
    /// Standard hiding.
    case free
    /// Native hiding, not editing.
    case locked
    /// Native hiding, editing.
    case editing

    init(usesNativeHiding: Bool, isEditing: Bool) {
        if usesNativeHiding {
            self = isEditing ? .editing : .locked
        } else {
            self = .free
        }
    }

    var allowsArranging: Bool {
        self != .locked
    }

    /// While editing the heading never says the bar is full.
    func shownRoom(_ room: LayoutRoom?) -> LayoutRoom? {
        guard self == .editing, room == .full || room == .overflowing else { return room }
        return nil
    }
}

extension EnvironmentValues {
    @Entry var layoutEditPhase = LayoutEditPhase.free
}

/// The Edit button beside the line that says what it does, in a row of their own.
struct NativeLayoutEditRow: View {
    let edit: NativeLayoutEdit
    let itemManager: MenuBarItemManager
    var ownsDefaultAction = true

    var body: some View {
        HStack {
            NativeLayoutEditStatus(edit: edit, itemManager: itemManager, ownsDefaultAction: ownsDefaultAction)
                .foregroundStyle(.secondary)
            Spacer()
            NativeLayoutEditButton(edit: edit, itemManager: itemManager, ownsDefaultAction: ownsDefaultAction)
        }
    }
}

/// The next step of an edit under Native hiding.
struct NativeLayoutEditStatus: View {
    @Environment(AppState.self) private var appState: AppState?
    let edit: NativeLayoutEdit
    let itemManager: MenuBarItemManager
    var ownsDefaultAction = true

    /// An edit ended while this row showed, so the line says how to see what was hidden.
    @State private var hasFinishedEdit = false

    private var isEditing: Bool {
        edit.isEditing
    }

    /// VoiceOver reads it as it changes, since focus stays on the button.
    private var status: String {
        if edit.isCapturingPictures {
            return String(localized: "Capturing pictures of icons that have none. The menu bar may change for a moment.")
        }
        return Self.hint(
            isEditing: isEditing,
            isNothingHidden: itemManager.inventory.isNothingHidden,
            finish: NativeLayoutEditButton.finishTitle(ownsDefaultAction: ownsDefaultAction),
            wayBack: hasFinishedEdit ? appState.map { SimpleModeHowItWorks.show(settings: $0.settings) } : nil
        )
    }

    /// The next step: Edit, then a first drag, then how to see the hidden items again once an edit has ended.
    nonisolated static func hint(isEditing: Bool, isNothingHidden: Bool, finish: String, wayBack: String?) -> String {
        switch (isEditing, isNothingHidden) {
        case (true, true):
            return String(localized: "Drag an item to Hidden, then choose \(finish).")
        case (true, false):
            return String(localized: "Arrange freely; nothing is hidden until you finish.")
        case (false, false):
            guard let wayBack else { break }
            return String(localized: "Items in Hidden stay off the menu bar.") + " " + wayBack
        case (false, true):
            break
        }
        return String(localized: "Choose Edit to move items between sections.")
    }

    var body: some View {
        HStack {
            if edit.isCapturingPictures {
                ProgressView().controlSize(.small)
                    .accessibilityHidden(true)
            }
            Text(status)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: status) { AccessibilityAnnouncements.post(status) }
                .onChange(of: isEditing) { _, isEditing in hasFinishedEdit = !isEditing }
        }
    }
}

/// Starts an edit under Native hiding, and ends it.
struct NativeLayoutEditButton: View {
    @Environment(AppState.self) private var appState: AppState?
    let edit: NativeLayoutEdit
    let itemManager: MenuBarItemManager
    /// False for a host with a Done of its own, which then has Return and closes; this button ends the edit under another name.
    var ownsDefaultAction = true

    private var isEditing: Bool {
        edit.isEditing
    }

    static func finishTitle(ownsDefaultAction: Bool) -> String {
        ownsDefaultAction ? String(localized: "Done") : String(localized: "Stop Editing")
    }

    var body: some View {
        Button {
            if isEditing {
                edit.end()
            } else if let page = appState?.mirroredLayout {
                edit.begin(on: page)
            } else {
                edit.begin(itemManager: itemManager)
            }
        } label: {
            if isEditing {
                Label(Self.finishTitle(ownsDefaultAction: ownsDefaultAction), systemImage: "checkmark")
            } else {
                Label("Edit", systemImage: "pencil")
            }
        }
        .buttonStyle(.settingsGlass)
        .disabled(edit.isCapturingPictures)
        .keyboardShortcut(isEditing && ownsDefaultAction ? .defaultAction : .none)
    }
}
