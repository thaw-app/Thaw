//
//  AppState+ItemManager+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

extension AppState {
    /// What the item manager last read. Screens that only need to know which items there are read this.
    var itemInventory: MenuBarItemInventory { itemManager.inventory }

    /// The host's calls into status items, event taps, captures and Native hiding,
    /// which only do something against a live menu bar.
    func addLiveCalls(to host: inout MenuBarItemManager.Host) {
        host.restartApp = { [weak self] in self?.restartSelf() }
        host.pauseInput = { [weak self] in self?.hidEventManager.stopAll() }
        host.resumeInput = { [weak self] in self?.hidEventManager.startAll() }
        host.refreshItemBoundsLookup = { [weak self] in self?.hidEventManager.refreshMenuBarItemBoundsLookup() }
        host.refreshImagesAfterReorder = { [weak self] in await self?.imageCache.refreshAfterReorder() }
        host.recaptureImagesIfWarranted = { [weak self] in
            await self?.imageCache.recaptureIfWarranted(sections: MenuBarSection.Name.allCases)
        }
        host.controlItemWindowNumber = { [weak self] name in
            self?.menuBarManager.controlItem(withName: name)?.window?.windowNumber
        }
        host.markControlItemSeated = { [weak self] name in self?.menuBarManager.controlItem(withName: name)?.markSeated() }
        host.republishControlItemIfUnseated = { [weak self] name in
            guard let controlItem = self?.menuBarManager.controlItem(withName: name),
                  case .republish = controlItem.republishIfUnseated()
            else { return false }
            return true
        }
        host.requestAgentPositionRefresh = { [weak self] in
            self?.menuBarManager.requestMenuBarAgentPositionRefresh() ?? false
        }
        host.noteRevealStarting = { [weak self] alreadyRevealed in
            guard let menuBarManager = self?.menuBarManager else { return }
            menuBarManager.nativeAppHidingExperiment.noteRevealStarting(
                hiddenBundleIDs: menuBarManager.nativeHiddenBundleIDs
                    .union(menuBarManager.nativeAppHidingExperiment.partlyHiddenBundleIDs),
                alreadyRevealed: alreadyRevealed
            )
        }
        addLiveReadings(to: &host)
    }

    /// What the item manager asks about pictures, permissions and Native hiding.
    private func addLiveReadings(to host: inout MenuBarItemManager.Host) {
        host.imageCache = { [weak self] in self?.imageCache }
        host.mayPhotographConcealedItems = { [weak self] in ConcealedPrewarmGate.mayReveal(for: self) }
        host.photographDrawnItems = { [weak self] identifiers in
            guard let self else { return ("", 0) }
            let attempt = await imageCache.photographDrawnTargets(identifiers, appState: self)
            return (attempt.line, attempt.captured)
        }
        host.forgetLayoutHistory = { [weak self] in self?.layoutHistory.removeAllActions() }
        host.clearSwapState = { [weak self] in self?.menuBarManager.swap.clearSwapState() }
        host.itemsShownInLayout = { [weak self] section in
            guard let self else { return [] }
            return LayoutDisplayedItems.items(in: section, appState: self, runningApplications: RunningApplications.shared.applications)
        }
        host.hasAccessibilityPermission = { [weak self] in self?.permissions.accessibility.hasPermission == true }
        host.appsUserSwitchedOff = { [weak self] apps in
            self?.menuBarManager.nativeAppHidingExperiment.userSwitchedOff(among: apps) ?? []
        }
        host.appsNativeHidingLeavesShown = { [weak self] in
            guard let menuBarManager = self?.menuBarManager else { return [] }
            return menuBarManager.nativeUntrackedBundleIDs.union(menuBarManager.nativeLeftAloneBundleIDs)
        }
        host.alwaysShowsHiddenItems = { [weak self] in self?.menuBarManager.shouldAlwaysShowHiddenItems == true }
        host.visibleControlState = { [weak self] in
            self?.menuBarManager.controlItem(withName: .visible)?.diagnosticStateDescription()
        }
        // Only a profile other than the one in place is applied, so drags made since survive. An
        // apply already running waits on the settle's own task, so awaiting that one would deadlock.
        host.settleActiveProfile = { [weak self] reason in
            guard let profiles = self?.profileManager else { return }
            switch ProfileSettleReapply.Record().settle(
                activeProfileID: profiles.activeProfileID,
                pendingApplyProfileID: profiles.pendingApplyProfileID
            ) {
            case .reapply:
                MenuBarItemManager.diagLog.info("\(reason): applying active display profile after settling")
                profiles.reapplyActiveProfile()
                await profiles.layoutTask?.value
            case .leavePendingApply, .keep:
                break
            }
        }
    }

    func setUpItemManager() async {
        installItemManagerHost()
        await itemManager.performSetup(configuration: settings, itemGroupManager: itemGroupManager, navigationState: navigationState)
        itemManager.startOverflowArrowWatch()
        PartnerItemsNotifier.shared.start(watching: self)
    }
}
