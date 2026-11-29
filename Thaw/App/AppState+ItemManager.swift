//
//  AppState+ItemManager.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension AppState {
    func makeItemManagerHost() -> MenuBarItemManager.Host {
        MenuBarItemManager.Host(
            sectionController: { [weak self] in self?.menuBarManager.sectionController }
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
