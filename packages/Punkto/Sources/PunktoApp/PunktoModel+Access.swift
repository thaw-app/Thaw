//
//  PunktoModel+Access.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// The grants the panel lists, and how far each goes.
extension PunktoModel {
    enum RefreshReason {
        case forced
        case settings
        case activation
    }

    enum Access: Equatable {
        case granted
        /// Granted with Choose Apps, which isn't enough.
        case limited
        case missing
    }

    var accessibilityAccess: Access {
        hasAccessibility ? .granted : accessibilityIsLimited ? .limited : .missing
    }

    /// Control Center's list also narrows the panel's list, but reordering still needs this file.
    var layoutTableAccess: Access {
        hasLayoutTable ? .granted : .missing
    }

    /// Control Center's app list. Only Native hiding uses it, so nil for the other methods.
    var appListAccess: Access? {
        guard hidingMethod == .native else { return nil }
        return status == .needsAppListAccess ? .missing : .granted
    }

    func grantAccessibility() {
        environment.requestAccessibility()
    }

    func grantAppListAccess() {
        environment.requestAppListAccess()
        refresh()
    }

    func narrowList() async {
        environment.narrowList()
        await refreshPanel()
    }

    var hidingAccess: (accessibility: Bool, layout: Bool) {
        (environment.hasAccessibility(), environment.canReorder())
    }

    /// Hides the chosen apps the other way. What the old method hid comes back first.
    func setHidingMethod(_ method: PunktoHidingMethod) {
        environment.setHidingMethod(method)
        refresh()
    }

    /// Whether the current hide can be kept without restarting late-item checks.
    func canKeepHiding(
        previousStatus: Status,
        previousMethod: PunktoHidingMethod,
        lastHideAccess: (accessibility: Bool, layout: Bool)?,
        applied: Set<String>
    ) -> Bool {
        let access = hidingAccess
        return previousStatus == .ready && status == .ready
            && previousMethod == .full && hidingMethod == .full
            && access.accessibility && lastHideAccess.map { $0 == access } == true
            && !environment.needsAccessibilityReapply()
            && applied == (isShowingHidden ? [] : hidden) && !hidingFailed
    }
}
