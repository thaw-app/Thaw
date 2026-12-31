//
//  SettingsURIHandler+Launcher.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import ThawUI

// MARK: - Launcher Operations

extension SettingsURIHandler {
    /// What the launcher operations read and do, narrowed so they run without an AppState.
    struct LauncherEnvironment {
        var hasAccessibilityPermission: () -> Bool
        var items: () -> [LauncherURIPayload.Item]
        var appearance: () -> SharedAppearance
        /// The look's beam, which get-appearance adds to the shared appearance.
        var beam: () -> SearchFieldBeam = { .off }
        var profiles: () -> [ProfileMetadata]
        var activeProfileID: () -> UUID?
        /// Whether the Profiles module is on; off, no profile is applied.
        var profilesOn: () -> Bool
        var activateItem: (String) async -> MenuBarItemActivationOutcome
        /// Applies a saved profile and reports whether its layout half ran.
        var applyProfile: (UUID) async throws -> Bool
        /// Moves items as a drop in the Layout pane would; see LayoutBatchMoveExecutor.
        var moveItems: (LayoutBatchMove) async -> LayoutBatchMoveOutcome
        /// The Thaw Bar's items as get-items, get-item-image and open-item reach them.
        var thawBar: PartnerItemsEnvironment
    }

    /// Handles the launcher operations; the caller has already passed the whitelist gate.
    /// Lists need a response mechanism. The two actions run without one, as other thaw:// actions do.
    static func handleLauncherRequest(
        _ request: LauncherURIRequest,
        sender: SettingsURISender?,
        appState: AppState
    ) async {
        await handleLauncherRequest(request, sender: sender, environment: LauncherEnvironment(appState: appState))
    }

    static func handleLauncherRequest(
        _ request: LauncherURIRequest,
        sender: SettingsURISender?,
        environment: LauncherEnvironment
    ) async {
        let requestId = request.requestId ?? UUID().uuidString
        let operation = request.operation
        diagLog.debug("Launcher URI: \(operation.rawValue) from \(sender?.bundleIdentifier ?? "unknown")")

        let response: [String: Any]
        switch operation {
        case .listItems, .listProfiles, .getAppearance:
            guard request.hasResponseMechanism else {
                diagLog.warning("Launcher URI \(operation.rawValue): provide callback=<url> or broadcast=true")
                return
            }
            response = queryResponse(for: operation, environment: environment, requestId: requestId)
        case .activateItem, .applyProfile:
            if let identifier = request.identifier {
                response = operation == .activateItem
                    ? await activateItemResponse(identifier: identifier, environment: environment, requestId: requestId)
                    : await applyProfileResponse(identifier: identifier, environment: environment, requestId: requestId)
            } else {
                let parameter = operation.identifierParameter ?? "identifier"
                diagLog.warning("Launcher URI \(operation.rawValue): missing \(parameter)")
                response = LauncherURIResponse.failure(
                    LauncherURIResponse.invalidRequest,
                    details: "Provide \(parameter)=<id>",
                    operation: operation,
                    requestId: requestId
                )
            }
        case .moveItem:
            response = await moveItemResponse(request.move, environment: environment, requestId: requestId)
        case .getItems, .getItemImage, .openItem:
            guard let thawBarResponse = await thawBarResponse(to: request, sender: sender, environment: environment.thawBar, requestId: requestId) else {
                return
            }
            response = thawBarResponse
        }

        deliverLauncherResponse(response, for: request, requestId: requestId, recipient: sender)
    }

    /// The answer to an operation that only reads state.
    private static func queryResponse(
        for operation: LauncherURIOperation,
        environment: LauncherEnvironment,
        requestId: String
    ) -> [String: Any] {
        switch operation {
        case .listItems:
            listItemsResponse(environment: environment, requestId: requestId)
        case .getAppearance:
            LauncherURIResponse.success(
                SharedAppearanceReply(appearance: environment.appearance(), beam: environment.beam()),
                operation: .getAppearance,
                requestId: requestId
            )
        case .listProfiles, .activateItem, .applyProfile, .moveItem, .getItems, .getItemImage, .openItem:
            listProfilesResponse(environment: environment, requestId: requestId)
        }
    }

    private static func listItemsResponse(environment: LauncherEnvironment, requestId: String) -> [String: Any] {
        // An empty list would read as an empty menu bar, so say why instead.
        guard environment.hasAccessibilityPermission() else {
            return LauncherURIResponse.failure(
                LauncherURIResponse.permissionMissing,
                details: "Accessibility permission is not granted",
                operation: .listItems,
                requestId: requestId
            )
        }
        return LauncherURIResponse.success(
            LauncherURIPayload.ItemList(items: environment.items()),
            operation: .listItems,
            requestId: requestId
        )
    }

    /// The same filter the Shortcuts item picker uses, so every listed
    /// identifier is one activate-item resolves.
    static func launcherItems(
        from items: [MenuBarItem],
        section: (MenuBarItem) -> MenuBarSection.Name
    ) -> [LauncherURIPayload.Item] {
        items
            .filter(\.isUserActionable)
            .map { launcherItem($0, in: section($0)) }
    }

    /// An item as list-items and get-items name it.
    static func launcherItem(_ item: MenuBarItem, in section: MenuBarSection.Name) -> LauncherURIPayload.Item {
        LauncherURIPayload.Item(
            id: item.uniqueIdentifier,
            name: MenuBarItemDisplayName.displayName(for: item),
            section: section.rawValue,
            bundleId: (item.sourceApplication ?? item.owningApplication)?.bundleIdentifier
        )
    }

    private static func listProfilesResponse(environment: LauncherEnvironment, requestId: String) -> [String: Any] {
        LauncherURIResponse.success(
            LauncherURIPayload.ProfileList(
                profiles: environment.profiles(),
                activeProfileID: environment.activeProfileID()
            ),
            operation: .listProfiles,
            requestId: requestId
        )
    }

    private static func activateItemResponse(
        identifier: String,
        environment: LauncherEnvironment,
        requestId: String
    ) async -> [String: Any] {
        let outcome = await environment.activateItem(identifier)
        diagLog.info("Launcher URI activate-item: \(identifier) -> \(outcome)")
        return LauncherURIResponse.activation(itemId: identifier, outcome: outcome, requestId: requestId)
    }

    private static func applyProfileResponse(
        identifier: String,
        environment: LauncherEnvironment,
        requestId: String
    ) async -> [String: Any] {
        let outcome: LauncherProfileApplyOutcome
        if !environment.profilesOn() {
            outcome = .profilesOff
        } else if let profileID = UUID(uuidString: identifier), environment.profiles().contains(where: { $0.id == profileID }) {
            do {
                outcome = try await environment.applyProfile(profileID) ? .applied : .appliedWithoutLayout
            } catch {
                diagLog.error("Launcher URI apply-profile: \(identifier) failed to load: \(error)")
                outcome = .applyFailed
            }
        } else {
            outcome = .profileUnavailable
        }
        diagLog.info("Launcher URI apply-profile: \(identifier) -> \(outcome.rawValue)")
        return LauncherURIResponse.profileApplication(profileId: identifier, outcome: outcome, requestId: requestId)
    }

    private static func moveItemResponse(
        _ move: Result<LayoutBatchMove, LayoutBatchMoveError>?,
        environment: LauncherEnvironment,
        requestId: String
    ) async -> [String: Any] {
        let command = try? move?.get()
        let outcome: LayoutBatchMoveOutcome = switch move {
        case let .success(command)?: await environment.moveItems(command)
        case let .failure(error)?: .refused(error)
        case nil: .refused(.missingItem)
        }
        if case let .refused(error) = outcome {
            diagLog.warning("Launcher URI move-item: refused, \(error.details)")
        } else if case .notApplied = outcome {
            diagLog.warning("Launcher URI move-item: order saved but the bar did not follow")
        } else {
            diagLog.info("Launcher URI move-item: \(command?.itemIDs ?? []) -> \(command?.section.rawValue ?? "?"): \(outcome)")
        }
        return LauncherURIResponse.itemMove(outcome, command: command, requestId: requestId)
    }

    /// Same split as thaw://get: the full response goes only to the callback;
    /// a broadcast, which any process can hear, gets an acknowledgement.
    private static func deliverLauncherResponse(
        _ response: [String: Any],
        for request: LauncherURIRequest,
        requestId: String,
        recipient: SettingsURISender?
    ) {
        if let callback = request.callback {
            _ = sendCallbackResponse(response: response, callback: callback, recipient: recipient)
        } else if request.broadcast {
            _ = sendBroadcastResponse(response: [
                "requestId": requestId,
                "operation": request.operation.rawValue,
                "status": "ack",
                "message": "Use callback URL to receive the full response",
            ])
        }
    }
}

// MARK: - Live Environment

extension SettingsURIHandler.LauncherEnvironment {
    init(appState: AppState) {
        self.init(
            hasAccessibilityPermission: { appState.permissions.accessibility.hasPermission },
            items: {
                let controller = appState.menuBarManager.sectionController
                return SettingsURIHandler.launcherItems(from: appState.itemInventory.managedItems) {
                    controller.section(for: $0)
                }
            },
            appearance: {
                let configuration = appState.appearanceManager.effectiveConfiguration
                return SharedAppearance(
                    configuration: configuration.current,
                    shapeKind: configuration.shapeKind,
                    hasRoundedShape: configuration.hasRoundedShape,
                    isDark: SystemAppearance.current == .dark
                )
            },
            beam: { appState.appearanceManager.effectiveConfiguration.current.beam },
            profiles: { appState.profileManager.profiles },
            activeProfileID: { appState.profileManager.activeProfileID },
            profilesOn: { ProfilesFeature.isOnInDefaults },
            activateItem: { await appState.itemManager.activateItem(withIdentifier: $0) },
            applyProfile: { profileID in
                try await !appState.profileManager.applyProfileAwaitingLayout(id: profileID, to: appState).layoutDidNotRun
            },
            moveItems: { await LayoutBatchMoveExecutor(appState: appState, verifiesBar: true).run($0) },
            thawBar: PartnerItemsEnvironment(appState: appState)
        )
    }
}
