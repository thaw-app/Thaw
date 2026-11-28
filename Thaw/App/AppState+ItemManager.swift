//
//  AppState+ItemManager.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension AppState {
    /// What the item manager asks of the rest of the app.
    func makeItemManagerHost() -> MenuBarItemManager.Host {
        MenuBarItemManager.Host(
            sectionController: { [weak self] in self?.menuBarManager.sectionController },
            isUserDraggingItem: { [weak self] in self?.isDraggingMenuBarItem ?? false },
            ownsWindow: { [weak self] windowID in
                guard let self else { return false }
                return spacerManager.ownsWindowID(windowID) || groupFolders.ownsWindowID(windowID)
            },
            noteManualSectionChange: { [weak self] in
                self?.layoutFeedback.post(LayoutBarFeedbackCenter.manualSectionChange())
            },
            restartApp: { [weak self] in self?.restartSelf() }
        )
    }

    /// Apart from setup, so the connection can be made without starting the manager.
    func installItemManagerHost() {
        itemManager.host = makeItemManagerHost()
    }

    func setUpItemManager() async {
        installItemManagerHost()
        await itemManager.performSetup(with: self)
    }
}
