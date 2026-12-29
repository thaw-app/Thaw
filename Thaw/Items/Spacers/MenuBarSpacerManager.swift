//
//  MenuBarSpacerManager.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import Combine
import MenuBarModel
import ThawUI

/// User-positioned gap status items support command-drag and layout-editor moves.
/// macOS 27 requires both NSStatusItem visibility defaults and a real button image for compositing.
@MainActor
@Observable
final class MenuBarSpacerManager {
    /// Avoid "Thaw.ControlItem.", which marks immovable, section-excluded anchors with special right-click handling.
    static nonisolated let autosavePrefix = "Thaw.Spacer."

    /// Migrate this prefix because it identifies spacers as immovable controls.
    private static nonisolated let legacyAutosavePrefix = "Thaw.ControlItem.Spacer."

    /// Whether a cached item tag belongs to one of Thaw's spacers, so
    /// capture consumers (layout editor, search) can identify them.
    static nonisolated func isSpacerTag(_ tag: MenuBarItemTag) -> Bool {
        tag.title.hasPrefix(autosavePrefix)
    }

    /// Match by window while delayed button-window titles leave cached tags as generic "Item-0".
    func ownsWindowID(_ windowID: CGWindowID) -> Bool {
        statusItems.values.contains { $0.button?.window?.windowServerID == windowID }
    }

    private let diagLog = DiagLog(category: "MenuBarSpacerManager")
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    /// Set in the settings process, where the app saves the spacers and has them in the menu bar.
    @ObservationIgnored var remote: LayoutRemote?

    /// Persisted in creation order; AppKit autosave owns user-arranged on-screen order.
    /// loadInitialState() is an ordinary method, so launch restore fires didSet and harmlessly rewrites loaded data.
    private(set) var spacers: [MenuBarSpacer] = [] {
        didSet {
            guard oldValue != spacers, remote == nil else { return }
            do {
                let data = try encoder.encode(spacers)
                Defaults.set(data, forKey: .menuBarSpacers)
                lastPersistenceFailure = nil
            } catch {
                diagLog.error("Error encoding spacers: \(error)")
                lastPersistenceFailure = error.localizedDescription
            }
        }
    }

    /// Exposes didSet write failures to the Layout pane because didSet cannot throw.
    /// Otherwise a visible but unsaved spacer would silently disappear on relaunch; nil means storage is current.
    private(set) var lastPersistenceFailure: String?

    /// The width drag or typing that already has an undo step, and when it last changed something.
    /// The undo manager is kept by identity only, so this does not keep it alive.
    @ObservationIgnored private var pendingUndo: (edit: RunningEdit, undoManager: ObjectIdentifier, at: Date)?

    private enum RunningEdit: Equatable {
        case width(UUID)
        case text(UUID)
    }

    private var statusItems: [UUID: NSStatusItem] = [:]
    /// The spacer state and spacing padding each live status item was last configured with.
    private var applied: [UUID: (spacer: MenuBarSpacer, padding: CGFloat)] = [:]
    @ObservationIgnored private weak var appState: AppState?

    func performSetup(with appState: AppState) {
        self.appState = appState
        loadInitialState()
        reconcileStatusItems()
    }

    private func loadInitialState() {
        guard let data = Defaults.data(forKey: .menuBarSpacers) else {
            return
        }
        do {
            spacers = try decoder.decode([MenuBarSpacer].self, from: data)
        } catch {
            diagLog.error("Error decoding spacers: \(error)")
        }
    }

    // MARK: Mutations

    func addSpacer() {
        spacers.append(MenuBarSpacer())
        reconcileStatusItems()
    }

    func removeSpacer(id: UUID) {
        spacers.removeAll { $0.id == id }
        reconcileStatusItems()
        rereadBar()
    }

    /// Nothing else rereads the bar when one of Thaw's own items comes or goes.
    private func rereadBar() {
        guard let itemManager = appState?.itemManager else { return }
        Task { await itemManager.cacheItemsRegardless(skipRecentMoveCheck: true) }
    }

    /// Adds a spacer with an undo that removes it, whose own undo puts it back.
    func addSpacer(undoManager: UndoManager?) {
        guard !handsToApp(.add) else { return }
        pendingUndo = nil
        let added = MenuBarSpacer()
        spacers.append(added)
        reconcileStatusItems()
        // Weak, since the undo manager keeps this closure: a strong capture would keep it alive for good.
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] in $0.removeSpacer(id: added.id, undoManager: undoManager) }
        undoManager?.setActionName(Self.addActionName)
    }

    /// Removes the spacer with an undo that puts it back in the same slot, with the same width and colour.
    func removeSpacer(id: UUID, undoManager: UndoManager?) {
        guard !handsToApp(.remove(id)) else { return }
        guard let index = spacers.firstIndex(where: { $0.id == id }) else { return }
        pendingUndo = nil
        let removed = spacers[index]
        // Removal clears the saved slot, so undo writes it back before the spacer returns.
        let name = Self.autosaveName(for: id)
        let position: CGFloat? = ControlItemDefaults[.preferredPosition, name]
        removeSpacer(id: id)
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] manager in
            if let position {
                ControlItemDefaults[.preferredPosition, name] = position
            }
            manager.spacers.insert(removed, at: min(index, manager.spacers.count))
            manager.reconcileStatusItems()
            manager.rereadBar()
            undoManager?.registerUndo(withTarget: manager) { $0.removeSpacer(id: removed.id, undoManager: undoManager) }
            undoManager?.setActionName(Self.removeActionName)
        }
        undoManager?.setActionName(Self.removeActionName)
        LayoutRemovalNotice.mark("Spacer removed", on: undoManager)
    }

    nonisolated static var removeActionName: String {
        String(localized: "Remove Spacer", comment: "Undo menu action name for removing a menu bar spacer")
    }

    nonisolated static var addActionName: String {
        String(localized: "Add Spacer", comment: "Undo menu action name for adding a menu bar spacer")
    }

    nonisolated static var widthActionName: String {
        String(localized: "Change Spacer Width", comment: "Undo menu action name for resizing a menu bar spacer")
    }

    /// Sets the width with one undo step per drag: a slider sends a change per tick,
    /// so steps for the same spacer within a second fold into the first one's undo.
    func setWidth(_ width: CGFloat, for id: UUID, undoManager: UndoManager?) {
        guard let old = spacers.first(where: { $0.id == id })?.width else { return }
        setWidth(width, for: id)
        guard !handsToApp(.setWidth(width, of: id)) else { return }
        guard let undoManager, old != spacers.first(where: { $0.id == id })?.width else { return }
        guard !continues(.width(id), undoManager) else { return }
        registerWidthUndo(restoring: old, for: id, undoManager: undoManager)
    }

    /// Whether the edit belongs to the undo step of the one before it.
    private func continues(_ edit: RunningEdit, _ undoManager: UndoManager) -> Bool {
        let manager = ObjectIdentifier(undoManager)
        let isSame = pendingUndo.map { $0.edit == edit && $0.undoManager == manager && Date.now.timeIntervalSince($0.at) < 1 } ?? false
        pendingUndo = (edit, manager, .now)
        return isSame
    }

    private func registerWidthUndo(restoring width: CGFloat, for id: UUID, undoManager: UndoManager) {
        undoManager.registerUndo(withTarget: self) { [weak undoManager] manager in
            guard let undoManager, let current = manager.spacers.first(where: { $0.id == id })?.width else { return }
            manager.pendingUndo = nil
            manager.setWidth(width, for: id)
            manager.registerWidthUndo(restoring: current, for: id, undoManager: undoManager)
        }
        undoManager.setActionName(Self.widthActionName)
    }

    func setWidth(_ width: CGFloat, for id: UUID) {
        guard let index = spacers.firstIndex(where: { $0.id == id }) else {
            return
        }
        spacers[index].width = width.clamped(to: MenuBarSpacer.minWidth ... MenuBarSpacer.maxWidth)
        reconcileStatusItems()
    }

    /// Sets what the spacer shows, with an undo that puts the previous mark back.
    func setMark(_ mark: MenuBarSpacer.Mark, for id: UUID, undoManager: UndoManager?) {
        guard let index = spacers.firstIndex(where: { $0.id == id }), spacers[index].mark != mark else { return }
        let old = spacers[index].mark
        spacers[index].mark = mark
        reconcileStatusItems()
        guard !handsToApp(.setMark(mark, of: id)) else { return }
        pendingUndo = nil
        undoManager?.registerUndo(withTarget: self) { [weak undoManager] in $0.setMark(old, for: id, undoManager: undoManager) }
        undoManager?.setActionName(Self.markActionName)
    }

    /// Sets the text with one undo step for what is typed without a pause.
    func setText(_ text: String, for id: UUID, undoManager: UndoManager?) {
        guard let index = spacers.firstIndex(where: { $0.id == id }) else { return }
        let line = String(text.split(whereSeparator: \.isNewline).joined(separator: " ").prefix(MenuBarSpacer.maxTextLength))
        let old = spacers[index].text
        guard old != line else { return }
        spacers[index].text = line
        reconcileStatusItems()
        guard !handsToApp(.setText(line, of: id)) else { return }
        guard let undoManager, !continues(.text(id), undoManager) else { return }
        registerTextUndo(restoring: old, for: id, undoManager: undoManager)
    }

    private func registerTextUndo(restoring text: String, for id: UUID, undoManager: UndoManager) {
        undoManager.registerUndo(withTarget: self) { [weak undoManager] manager in
            guard let undoManager, let current = manager.spacers.first(where: { $0.id == id })?.text else { return }
            manager.pendingUndo = nil
            manager.setText(text, for: id, undoManager: nil)
            manager.registerTextUndo(restoring: current, for: id, undoManager: undoManager)
        }
        undoManager.setActionName(Self.textActionName)
    }

    func setColor(_ cgColor: CGColor?, for id: UUID) {
        guard let index = spacers.firstIndex(where: { $0.id == id }) else {
            return
        }
        spacers[index].color = cgColor.map { ThawColor(cgColor: $0) }
        reconcileStatusItems()
        _ = handsToApp(.setColor(spacers[index].color, of: id))
    }

    // MARK: Status Items

    private static func autosaveName(for id: UUID) -> String {
        autosavePrefix + id.uuidString
    }

    private func assertWindowTitle(for id: UUID, attempt: Int) {
        guard let item = statusItems[id] else {
            return
        }
        let name = Self.autosaveName(for: id)
        if let window = item.button?.window {
            window.title = name
        } else if attempt < 20 {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                self?.assertWindowTitle(for: id, attempt: attempt + 1)
            }
        } else {
            diagLog.warning("Spacer \(id) never produced a button window; title not set")
        }
    }

    /// Redraws the image only when the spacer changed, and resizes it when the spacer or the padding did.
    private func refresh(_ item: NSStatusItem, for spacer: MenuBarSpacer, padding: CGFloat) {
        let last = applied[spacer.id]
        if last?.spacer != spacer {
            item.button?.image = spacer.image
        }
        if last?.spacer != spacer || last?.padding != padding {
            item.length = OwnStatusItemSpacing.padded(length: spacer.drawnWidth, by: padding)
        }
        applied[spacer.id] = (spacer, padding)
    }

    private func reconcileStatusItems() {
        guard remote == nil else { return }
        // Drop items whose spacer is gone, and clean up the autosave litter
        // so removed spacers can't influence future layout.
        let wanted = Set(spacers.map(\.id))
        for (id, item) in statusItems where !wanted.contains(id) {
            NSStatusBar.system.removeStatusItem(item)
            statusItems[id] = nil
            applied[id] = nil
            let name = Self.autosaveName(for: id)
            ControlItemDefaults[.preferredPosition, name] = nil
            UserDefaults.standard.removeObject(forKey: "NSStatusItem Visible \(name)")
            UserDefaults.standard.removeObject(forKey: "NSStatusItem VisibleCC \(name)")
            diagLog.info("Removed spacer \(id)")
        }

        // Thaw isn't relaunched when the menu bar spacing changes, so an item can carry an old padding.
        let padding = OwnStatusItemSpacing.padding
        for spacer in spacers {
            if let item = statusItems[spacer.id] {
                refresh(item, for: spacer, padding: padding)
                continue
            }

            let name = Self.autosaveName(for: spacer.id)
            // Migrate any state saved under the legacy control-item prefix.
            let legacyName = Self.legacyAutosavePrefix + spacer.id.uuidString
            if ControlItemDefaults[.preferredPosition, name] == nil,
               let legacyPosition: CGFloat = ControlItemDefaults[.preferredPosition, legacyName]
            {
                ControlItemDefaults[.preferredPosition, name] = legacyPosition
                ControlItemDefaults[.preferredPosition, legacyName] = nil
            }
            UserDefaults.standard.removeObject(forKey: "NSStatusItem Visible \(legacyName)")
            UserDefaults.standard.removeObject(forKey: "NSStatusItem VisibleCC \(legacyName)")

            // Seed right of the Thaw icon to avoid concealed slots; assert both visibility channels before macOS 27 creation.
            if ControlItemDefaults[.preferredPosition, name] == nil {
                let thawIconPosition: CGFloat =
                    ControlItemDefaults[.preferredPosition, ControlItem.Identifier.visible.rawValue] ?? 0
                ControlItemDefaults[.preferredPosition, name] = max(thawIconPosition - 1, 0)
            }
            UserDefaults.standard.set(true, forKey: "NSStatusItem Visible \(name)")
            UserDefaults.standard.set(true, forKey: "NSStatusItem VisibleCC \(name)")

            let item = NSStatusBar.system.statusItem(withLength: OwnStatusItemSpacing.padded(length: spacer.drawnWidth, by: padding))
            item.autosaveName = name
            item.button?.image = spacer.image
            item.button?.imageScaling = .scaleNone
            item.button?.toolTip = String(localized: "\(Constants.displayName) spacer")
            // Set AX identity so preferred-position moves can verify the spacer instead of a generic "Item-0".
            item.button?.setAccessibilityIdentifier(name)
            statusItems[spacer.id] = item
            // Retry delayed button-window creation; its title prevents generic "Item-0" cache identities.
            assertWindowTitle(for: spacer.id, attempt: 0)
            applied[spacer.id] = (spacer, padding)
            diagLog.info("Created spacer \(spacer.id), width=\(Int(spacer.width))pt")
        }
    }
}

extension MenuBarSpacerManager {
    nonisolated static var markActionName: String {
        String(localized: "Change Spacer Mark", comment: "Undo menu action name for changing what a menu bar spacer shows")
    }

    nonisolated static var textActionName: String {
        String(localized: "Change Spacer Text", comment: "Undo menu action name for changing the text a menu bar spacer shows")
    }

    /// In the settings process, has the app make the change. False in the app, which has made it.
    private func handsToApp(_ command: LayoutSpacerCommand) -> Bool {
        remote?.send(.spacers(command)) != nil
    }

    /// In the settings process, shows the spacers as the app has them.
    func mirror(_ shown: [MenuBarSpacer], saveFailure: String?) {
        if spacers != shown {
            spacers = shown
        }
        if lastPersistenceFailure != saveFailure {
            lastPersistenceFailure = saveFailure
        }
    }
}
