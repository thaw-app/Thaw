//
//  PunktoModel+Access.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// The grants the panel lists, and how far each goes.
extension PunktoModel {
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
}
