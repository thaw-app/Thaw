//
//  OnboardingPermissionsView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The permissions window's list, for first-launch onboarding and for startup recovery when a grant went
/// missing. Onboarding lists what Thaw needs; recovery adds the optional ones.
struct ThawPermissionsView: View {
    enum Mode {
        /// First launch: the required permissions only.
        case onboarding
        /// Startup recovery: every permission, the optional ones in their own group.
        case recovery
    }

    @Environment(AppPermissions.self) private var permissions

    private let mode: Mode
    private let onContinue: () -> Void

    /// - Parameters:
    ///   - mode: Defaults to Mode.recovery.
    ///   - onContinue: Called once the user has finished with the step.
    init(mode: Mode = .recovery, onContinue: @escaping () -> Void) {
        self.mode = mode
        self.onContinue = onContinue
    }

    private var requiredGranted: Bool {
        permissions.permissionsState != .missing
    }

    private var headerMessage: LocalizedStringResource {
        switch mode {
        case .onboarding:
            "\(Constants.displayName) needs these to see and arrange your menu bar items. Permission checks stay on your Mac."
        case .recovery:
            "\(Constants.displayName) needs the required ones to see and arrange your menu bar items. Permission checks stay on your Mac."
        }
    }

    private var optionalPermissions: [Permission] {
        permissions.allPermissions.filter { !$0.isRequired }
    }

    var body: some View {
        OnboardingPage {
            VStack(spacing: ThawSpacing.gutter) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)

                OnboardingHeader(title: Text("Allow access"), message: Text(headerMessage))

                lists
            }
        } footer: {
            footer
        }
        .onAppear {
            // Preflight only: appearing must never raise a Screen Recording
            // prompt. The async probe is for the continue button.
            permissions.refreshPermissionsState()
        }
    }

    @ViewBuilder
    private var lists: some View {
        switch mode {
        case .onboarding:
            PermissionList(permissions: permissions.requiredPermissions, strings: .thaw)
        case .recovery:
            VStack(alignment: .leading, spacing: ThawSpacing.compact) {
                groupTitle("Required")
                PermissionList(permissions: permissions.requiredPermissions, strings: .thaw)
                groupTitle("Optional")
                    .padding(.top, ThawSpacing.base)
                PermissionList(permissions: optionalPermissions, strings: .thaw)
            }
        }
    }

    private func groupTitle(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(ThawType.sublabel.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.leading, ThawSpacing.inset)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var footer: some View {
        // The window has no close button while access is missing.
        OnboardingQuitButton(help: "Quit \(Constants.displayName) without granting access")

        Spacer(minLength: ThawSpacing.base)

        OnboardingContinueButton(title: "Continue", action: finish)
            .disabled(!requiredGranted)
    }

    private func finish() {
        switch mode {
        case .onboarding:
            // Preflight only: the async probe can raise a Screen Recording
            // prompt this page never mentioned.
            permissions.refreshPermissionsState()
            onContinue()
        case .recovery:
            Task {
                await permissions.refreshPermissionsState()
                onContinue()
            }
        }
    }
}

// MARK: - Row copy

extension Permission {
    /// After a declined file panel the request control opens System Settings, so the row keeps the panel too.
    var offersChoosingFileAgain: Bool {
        requestOpensFilePanel && wasDeclined && hasSettingsPane && !hasPermission
    }

    /// A declined prompt sends the person to System Settings, so the row keeps waiting beside Open System Settings.
    /// A dismissed file panel is a plain no, and the row offers the file again instead.
    var waitsAfterDecline: Bool {
        requestState == .declined(waiting: true) && hasSettingsPane && !offersChoosingFileAgain
    }

    /// The line under the row's title: what to change while a grant is too narrow, what to turn on after a decline
    /// or while System Settings is open for it, or the relaunch note for a file granted here.
    func subtitle(grantedWhileShown: Bool) -> String {
        if hasPermission {
            guard grantedWhileShown, requestOpensFilePanel else { return summary }
            return String(localized: "You may need to quit and reopen \(Constants.displayName) before it takes effect.")
        }
        if let pendingHint {
            return pendingHint
        }
        let isInSystemSettings = requestState == .waiting && !requestOpensFilePanel
        return wasDeclined || isInSystemSettings ? declinedHint ?? summary : summary
    }
}

#if DEBUG
    /// The access step and the recovery screen, on sample permissions.
    private struct PermissionsPreview: View {
        let mode: ThawPermissionsView.Mode
        @State var permissions: AppPermissions

        var body: some View {
            ThawPermissionsView(mode: mode, onContinue: { /* Preview only. */ })
                .environment(permissions)
                .onboardingPreviewFrame()
        }
    }

    #Preview("Access") {
        PermissionsPreview(mode: .onboarding, permissions: OnboardingPreview.permissions())
    }

    #Preview("Access, declined") {
        PermissionsPreview(mode: .onboarding, permissions: OnboardingPreview.permissions(answer: .declines))
    }

    #Preview("Access, Accessibility granted") {
        PermissionsPreview(mode: .onboarding, permissions: OnboardingPreview.permissions(granted: [.accessibility]))
    }

    #Preview("Missing permissions") {
        PermissionsPreview(mode: .recovery, permissions: OnboardingPreview.permissions())
    }

    #Preview("Missing permissions, only optional ones") {
        PermissionsPreview(
            mode: .recovery,
            permissions: OnboardingPreview.permissions(granted: [.accessibility, .fullDiskAccess])
        )
    }
#endif
