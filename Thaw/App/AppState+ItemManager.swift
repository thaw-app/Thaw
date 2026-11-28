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
            restartApp: { [weak self] in self?.restartSelf() },
            pauseInput: { [weak self] in self?.hidEventManager.stopAll() },
            resumeInput: { [weak self] in self?.hidEventManager.startAll() },
            refreshItemBoundsLookup: { [weak self] in self?.hidEventManager.refreshMenuBarItemBoundsLookup() },
            itemsRenderingBlank: { [weak self] items, displayID in
                await self?.imageCache.itemsRenderingBlank(among: items, displayID: displayID) ?? []
            },
            refreshImagesAfterReorder: { [weak self] in await self?.imageCache.refreshAfterReorder() },
            recaptureImagesIfWarranted: { [weak self] in
                await self?.imageCache.recaptureIfWarranted(sections: MenuBarSection.Name.allCases)
            },
            setSection: { [weak self] section, items in self?.menuBarManager.setSection(section, items: items) },
            controlItemWindowNumber: { [weak self] name in
                self?.menuBarManager.controlItem(withName: name)?.window?.windowNumber
            },
            markControlItemSeated: { [weak self] name in self?.menuBarManager.controlItem(withName: name)?.markSeated() },
            republishControlItemIfUnseated: { [weak self] name in
                guard let controlItem = self?.menuBarManager.controlItem(withName: name),
                      case .republish = controlItem.republishIfUnseated()
                else { return false }
                return true
            },
            requestAgentPositionRefresh: { [weak self] in
                self?.menuBarManager.requestMenuBarAgentPositionRefresh() ?? false
            },
            isNativeHidingActive: { [weak self] in self?.menuBarManager.nativeAppHidingExperiment.isActive == true },
            nativeHiddenBundleIDs: { [weak self] in self?.menuBarManager.nativeHiddenBundleIDs ?? [] },
            appsSwitchedOnForReveal: { [weak self] in
                self?.menuBarManager.nativeAppHidingExperiment.switchedOnForReveal ?? []
            },
            noteRevealStarting: { [weak self] alreadyRevealed in
                guard let menuBarManager = self?.menuBarManager else { return }
                menuBarManager.nativeAppHidingExperiment.noteRevealStarting(
                    hiddenBundleIDs: menuBarManager.nativeHiddenBundleIDs,
                    alreadyRevealed: alreadyRevealed
                )
            }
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
