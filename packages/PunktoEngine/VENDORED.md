# Vendored from Thaw

Trimmed verbatim copy of Thaw's menu bar order engine, so Punkto can behave like Thaw for hiding,
revealing and reordering. Re-sync by copying the files below again and re-checking `Seams/`.

- Upstream: the files under `Thaw/` in this repository. The table at the end says which copies still
  match them; re-sync the ones that differ before changing their logic here.
- Layout: `Sources/PunktoEngine/Vendored/` mirrors `Thaw/`. `Seams/` is Punkto's own code. `PunktoEngine.swift` is the only public API.

## Edits to vendored files

None made for Punkto. Fixes go into `Thaw/` and the copy together, so a copy differs from Thaw's only
where one of them changed since it was copied, or where the copy is trimmed. Vendored code saves through
`MenuBarEngineDefaults.store`, which `SeamDefaults.swift` keeps on Punkto's engine suite, as Thaw's
`Defaults` keeps it on Thaw's. `PunktoEngineState.swift` also declares `UserDefaults.standard` inside this
module, so that store never starts on the app's own domain. The item manager reaches Punkto through
`MenuBarItemManager.Host`, which `App/AppState+ItemManager.swift` builds from Punkto's state, as Thaw's
builds it from Thaw's. Everything else lives in `Seams/` (declarations with the same names, so call sites
stay verbatim) and in the package manifest (default MainActor isolation, `NonisolatedNonsendingByDefault`,
`InferIsolatedConformances`, as the app target).

## Facade (`PunktoEngine.swift`, Punkto's own code)

`start` installs the item manager's host, starts the engine and the observers that report screen wakes,
display changes and revealed-section changes to the bar's settling, in the order Thaw's bootstrap does.
Beyond it, `prepareReveal`, `restoreRevealedOrder` and `reconcileBoundaries`, it exposes
`loadSavedSectionOrder`, `mirrorSectionOrder`, `setSectionOrder(_:for:)` (the Layout editor's drop: record with
the kit, `scheduleSectionOrderApply`, apply at once when the section is revealed) and `stop()` (cancels queued
work, then takes the repair lane for good). `stop` exists because the manager has no teardown and its observers
are private; taking the lane is what keeps it from writing after Punkto shows every app on quit.
`userDragBegan()` and `userDragEnded()` report the user's ⌘-drags, which Thaw learns from its event tap.
`onRequestMenuBarAgentPositionRefresh` takes the nudge that makes MenuBarAgent read each write of the order
table; Punkto answers it with its own status item, as Thaw does with its Visible icon. `noteRestrictionChange`,
`noteRevealHideTransition(active:)` and `refreshLayoutAfterReveal` take what the kit tells Punkto's section
context, as Thaw's `RuntimeSectionContextAdapter` passes it to Thaw's engine. Only the restriction change is
passed on so far.

`PunktoRunningApps`, in the same file, hands Punkto's hider the vendored `RunningApplicationsWatch`, so it
hears apps without a Dock icon start and quit the way Thaw does. It needs no engine and runs with it off.

## Seams (not copied; written here)

| Seam file | Replaces / stands in for | Why |
|---|---|---|
| `SeamAppState.swift` | `typealias AppState = PunktoEngineState` (Punkto's own state, `PunktoEngineState.swift`), `MenuBarManager` (its agent nudge keeps Thaw's hold check; `setRevealHideTransitionActive` and `revealedSectionChanges` verbatim, less the Thaw Bar), `ControlItem`, `HIDEventManager`, `ImageCache`, `MenuBarSpacerManager`, `GroupFolders`, `MenuBarItemGroupManager`, `AppNavigationState`, `ProfileManager`, `NativeAppHidingExperiment`, `LayoutBarArrangedView`, `LayoutBarFeedbackCenter`, `OverflowFallbackIcon`, `SingleInstanceRule`, `ProfileSettleReapply`, `MenuBarItemImageCache` (3 members, 2 verbatim), `AXCropRules` (1 function, verbatim), `Duration.milliseconds` (verbatim), the `MenuBarGroupMoveRefusal` init (verbatim from MenuBarManager.swift) | The item manager reaches these through `appState`; the stub keeps its 100+ call sites unedited. `SingleInstanceRule` answers that every launch is the restart already taken, so the engine never asks Punkto to restart when apps refuse its Accessibility reads: Punkto can't mark a launch it started, so a restart could repeat. |
| `SeamMenuBarEngineConfiguration.swift` | `Thaw/MenuBar/MenuBarEngineConfiguration.swift` | Upstream protocol has 30 settings and extends `AppSettings`; only 7 are read. `PunktoEngineSettings`: no Always Hidden, Automatic, overflow experiments off. Hiding Apple's items is on when native hiding is off, as Thaw derives it. |
| `SeamMenuBarArrangementMode.swift` | `Settings/Models/MenuBarArrangementMode.swift` | Upstream pulls SwiftUI strings. |
| `SeamHidingMethod.swift` | `Settings/Models/HidingMethod.swift` | Same. |
| `SeamDefaults.swift` | `System/Defaults.swift` | Upstream needs SwiftUI/ThawUI; same call shape and key raw values, 11 keys. Registers Thaw's default where an unset read differs from it (`inputPauseThresholdMs` 50) and `NewItemsSection` as Visible, so a stored value still wins. Keeps `MenuBarEngineDefaults.store` on the same suite, as Thaw's does. |
| `SeamConstants.swift` | `Utilities/Constants.swift` lines 66-142 (`MenuBarTuning`), verbatim | Rest of file needs ThawUI and Info.plist. |
| `SeamMenuBarItem.swift` | `Items/Model/MenuBarItem.swift` lines 12 and 73-end, verbatim (minus `ListOption`, already in MenuBarModel) | `displayName`, `isUserActionable`, `customName` need spacers/folders/Defaults. |
| `SeamMenuBarSection.swift` | `MenuBarSection` (UI class): only the `Name` alias, plus `typealias Constants` | |
| `SeamEventHelpers.swift` | `MenuBarItemManager+EventHelpers.swift` lines 21-154 (`EventError`), 217-234 (`waitForMoveOperationBuffer`), 249-294 (`getCurrentBounds`, `currentBounds`, `nearestSameOwnerMatch`), verbatim; plus stubs for `waitForUserToPauseInput`, `groupPolicySet`, `rebalanceOverflowIfNeeded`, `applySavedLayout`, `restoreBlockedItemsToVisible` (Thaw's answers 0 too), `recordVisibleControlObservation`, and a `MenuBarItem.displayName` | Synthetic-event posting, taps and `MouseHelpers` are unused by store-write moves. The stubs answer "nothing to do". |
| `SeamDiagnosticLines.swift` | `Utilities/DiagnosticLines.swift` lines 19-30, 50-64, verbatim | `boundaryRepair` only. |
| `SeamNewItemsPlacement.swift` | `Items/Layout/ThawLayoutExports.swift` | Default read from a constant instead of `Defaults.DefaultValue`. New items go to Visible, not Thaw's Hidden, since Punkto's Hidden holds only the apps the user chose. Setup replaces this default with the registered `NewItemsSection`, which `SeamDefaults.swift` also sets to Visible. |
| `SeamAXProviderExports.swift` | `Items/Interaction/AXProviderConfiguration+Thaw.swift`: its `@_exported import ThawAXProvider` | The rest sets Thaw's walk settings; Punkto installs its own. |
| `SeamMenuBarAllowState.swift` | `System/Permissions/MenuBarAllowState.swift` | Reads Control Center's per-app list through a granted file; stub says "cannot be told". |

## Cut (not copied)

`RuntimeSectionContextAdapter` (29 AppState uses, a template for Punkto's own context), `+Clicking`, `+ConcealedClick`,
`+LayoutReset` (913 lines: group policy, overflow rebalance, `applySavedLayout`, stubbed in `SeamEventHelpers.swift`),
`+AlphabeticalOrder`, `+ExternalActivation`, `+OpenMethods`, `+VisibleControlDiagnostics`, `SystemExtraStandIns`,
`NativeAppHidingExperiment`, `MenuBarItemGroupManager`, Capture/image cache, Spacers, Spacing, `EventTap`, `MouseHelpers`,
`HiddenAppsRestoreOffer`, `ItemOwnerLookup`, `UserSwitchedOffApps`, `PartnerItemsNotifier` (so `App/AppState+ItemManager+Live.swift`
leaves out `setUpItemManager`; `start` does the rest of it), `MenuBarDisplayChangeEffects` and the display change
settle it starts, `MenuBarManager`'s watch for macOS hiding the bar, profiles, settings UI, Thaw Bar, Search.

## Kept files (138 files)

State compares each copy with `Thaw/` now: identical, trimmed (lines left out, none added), or differs
(lines the copy has and Thaw's doesn't, counted).

| Upstream path | Lines | State |
|---|---|---|
| `Thaw/App/AppState+ItemManager+Live.swift` | 57 | trimmed |
| `Thaw/App/AppState+ItemManager.swift` | 40 | identical |
| `Thaw/Environment/IdleGate.swift` | 185 | identical |
| `Thaw/Items/Layout/DragGeometrySource.swift` | 25 | identical |
| `Thaw/Items/Manager/BoundaryRepairPass.swift` | 53 | identical |
| `Thaw/Items/Manager/ConvergenceBudget.swift` | 51 | identical |
| `Thaw/Items/Manager/ExplicitLayoutEdit.swift` | 45 | identical |
| `Thaw/Items/Manager/ItemMoveOptions.swift` | 31 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+AbsentAppSiblings.swift` | 41 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+AppLaunch.swift` | 98 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+ArrangementMode.swift` | 23 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+Cache.swift` | 921 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+CacheGate.swift` | 34 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+CachePublication.swift` | 53 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+ControlItemOrder.swift` | 496 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+DrawnStoreMovePeers.swift` | 27 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+LayoutMoveSequence.swift` | 35 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+Lifecycle.swift` | 14 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+ManualMembership.swift` | 236 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+Moving.swift` | 2242 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+NotShownOnBar.swift` | 36 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+OrderConfirmation.swift` | 35 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+OwnerLiveness.swift` | 111 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+Persistence.swift` | 222 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+PositionWriteTrace.swift` | 69 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+PreferredPositionTrust.swift` | 92 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+RestrictionRepair.swift` | 371 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+RevealRepair.swift` | 81 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+StartupSettling.swift` | 114 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+VolatileTitles.swift` | 92 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+WriteHoldSituation.swift` | 57 | identical |
| `Thaw/Items/Manager/MenuBarItemManager.swift` | 1493 | identical |
| `Thaw/Items/Manager/MenuBarItemManagerHost.swift` | 83 | identical |
| `Thaw/Items/Manager/MoveCircuitBreaker.swift` | 126 | identical |
| `Thaw/Items/Manager/MovePipelineMonitor.swift` | 86 | identical |
| `Thaw/Items/Manager/MoveRefusalGate.swift` | 117 | identical |
| `Thaw/Items/Manager/PostRestrictionReading.swift` | 33 | identical |
| `Thaw/Items/Manager/RepairCauseTraits.swift` | 53 | identical |
| `Thaw/Items/Manager/RepairLane.swift` | 245 | identical |
| `Thaw/Items/Manager/RepairLedger.swift` | 143 | identical |
| `Thaw/Items/Manager/RepairOrchestrator.swift` | 328 | identical |
| `Thaw/Items/Manager/RepairTurn.swift` | 124 | identical |
| `Thaw/Items/Manager/RunningApplicationsWatch.swift` | 66 | identical |
| `Thaw/Items/Manager/SectionOrderApplyGate.swift` | 102 | identical |
| `Thaw/Items/Manager/StrandRepairPass.swift` | 380 | identical |
| `Thaw/Items/Model/MenuBarItem+Ordering.swift` | 53 | identical |
| `Thaw/Items/Model/MenuBarItemCache+Liveness.swift` | 136 | identical |
| `Thaw/Items/Model/MenuBarItemTag.swift` | 11 | identical |
| `Thaw/Items/Model/RunningApplicationSnapshot.swift` | 41 | identical |
| `Thaw/Items/Persistence/MenuBarEngineDefaults.swift` | 21 | identical |
| `Thaw/Items/Persistence/MenuBarItemFailureLedger.swift` | 266 | identical |
| `Thaw/Items/Persistence/PositionStoreHygiene.swift` | 132 | identical |
| `Thaw/Items/Support/AbsentAppSiblings.swift` | 57 | identical |
| `Thaw/Items/Support/AccessRefusalRestart.swift` | 63 | identical |
| `Thaw/Items/Support/AppSiblingSections.swift` | 158 | identical |
| `Thaw/Items/Support/AuthoredLayout.swift` | 162 | identical |
| `Thaw/Items/Support/AuthoredOrder.swift` | 78 | identical |
| `Thaw/Items/Support/AutomaticPassInterruption.swift` | 72 | identical |
| `Thaw/Items/Support/AutomaticWriteBudget.swift` | 41 | identical |
| `Thaw/Items/Support/BarReadRecord.swift` | 43 | identical |
| `Thaw/Items/Support/BoundaryRepairBreaker.swift` | 94 | identical |
| `Thaw/Items/Support/BoundaryRepairMemory.swift` | 128 | identical |
| `Thaw/Items/Support/CacheBaselines.swift` | 52 | identical |
| `Thaw/Items/Support/CacheDividers.swift` | 67 | identical |
| `Thaw/Items/Support/ClickTimeoutEstimator.swift` | 44 | identical |
| `Thaw/Items/Support/ConcealedOrderGuard.swift` | 28 | identical |
| `Thaw/Items/Support/ControlOrderRules.swift` | 278 | identical |
| `Thaw/Items/Support/ControlResortHold.swift` | 100 | identical |
| `Thaw/Items/Support/DeferredLayoutReconcileSchedule.swift` | 77 | identical |
| `Thaw/Items/Support/DividerSeat.swift` | 104 | identical |
| `Thaw/Items/Support/DragMembershipBaseline.swift` | 44 | identical |
| `Thaw/Items/Support/GroupInterleaving.swift` | 43 | identical |
| `Thaw/Items/Support/IgnoredPreferredWrites.swift` | 40 | identical |
| `Thaw/Items/Support/KnownIdentitySeeding.swift` | 28 | identical |
| `Thaw/Items/Support/LateLoginArrivals.swift` | 73 | identical |
| `Thaw/Items/Support/LayoutWaitGeometry.swift` | 55 | identical |
| `Thaw/Items/Support/LeftOutMemberWatch.swift` | 222 | identical |
| `Thaw/Items/Support/MenuBarAgentLayoutWait.swift` | 191 | identical |
| `Thaw/Items/Support/MoveFailureMemory.swift` | 119 | identical |
| `Thaw/Items/Support/MoveJudgement.swift` | 74 | identical |
| `Thaw/Items/Support/MoveTargeting.swift` | 137 | identical |
| `Thaw/Items/Support/NewItemRoute.swift` | 22 | identical |
| `Thaw/Items/Support/NotShownOnBar.swift` | 36 | identical |
| `Thaw/Items/Support/NotificationCenterLayoutHold.swift` | 59 | identical |
| `Thaw/Items/Support/ObservedMembership.swift` | 284 | identical |
| `Thaw/Items/Support/OrderRecording.swift` | 87 | identical |
| `Thaw/Items/Support/OverflowDeficits.swift` | 164 | identical |
| `Thaw/Items/Support/OverflowRebalanceRequest.swift` | 23 | identical |
| `Thaw/Items/Support/ParkedItems.swift` | 42 | identical |
| `Thaw/Items/Support/PendingPassTeardown.swift` | 66 | identical |
| `Thaw/Items/Support/PostRestrictionRepairItemID.swift` | 23 | identical |
| `Thaw/Items/Support/PostRestrictionRepairSchedule.swift` | 73 | identical |
| `Thaw/Items/Support/PostRestrictionUnpark.swift` | 116 | identical |
| `Thaw/Items/Support/ProfileOrderHold.swift` | 51 | identical |
| `Thaw/Items/Support/RepublishAbsenceMemo.swift` | 172 | identical |
| `Thaw/Items/Support/RevealRepairDecision.swift` | 13 | identical |
| `Thaw/Items/Support/RevealRepairScope.swift` | 81 | identical |
| `Thaw/Items/Support/SavedOrderMirrorGate.swift` | 72 | identical |
| `Thaw/Items/Support/ScheduledPass.swift` | 95 | identical |
| `Thaw/Items/Support/SectionDragSkip.swift` | 67 | identical |
| `Thaw/Items/Support/SectionMovePlanning.swift` | 149 | identical |
| `Thaw/Items/Support/SectionOrderPassScope.swift` | 48 | identical |
| `Thaw/Items/Support/SectionTransitionDestination.swift` | 42 | identical |
| `Thaw/Items/Support/SettledSectionOrder.swift` | 50 | identical |
| `Thaw/Items/Support/SettlingSourcePIDs.swift` | 17 | identical |
| `Thaw/Items/Support/SignatureStabilityGate.swift` | 51 | identical |
| `Thaw/Items/Support/StoreMovePeers.swift` | 54 | identical |
| `Thaw/Items/Support/StoredWeights.swift` | 92 | identical |
| `Thaw/Items/Support/StrandRepairEnvironment.swift` | 179 | identical |
| `Thaw/Items/Support/StrandSelection.swift` | 191 | identical |
| `Thaw/Items/Support/StrandedAlwaysHiddenDivider.swift` | 94 | identical |
| `Thaw/Items/Support/TimestampWindow.swift` | 58 | identical |
| `Thaw/Items/Support/VisibleOrderCompletion.swift` | 46 | identical |
| `Thaw/Items/Support/WriteHold.swift` | 113 | identical |
| `Thaw/MenuBar/Backends/MenuBarBackendProvider.swift` | 19 | identical |
| `Thaw/MenuBar/Backends/MenuBarItemPresserProvider.swift` | 14 | identical |
| `Thaw/MenuBar/Backends/MenuBarLayoutPlannerProvider.swift` | 18 | identical |
| `Thaw/MenuBar/Backends/MenuBarModuleDirectoryProvider.swift` | 14 | identical |
| `Thaw/MenuBar/Backends/MenuBarPositionStoreProvider.swift` | 60 | identical |
| `Thaw/MenuBar/Backends/MenuBarPresentationProvider+ItemSession.swift` | 14 | identical |
| `Thaw/MenuBar/Backends/MenuBarPresentationProvider.swift` | 33 | identical |
| `Thaw/MenuBar/Backends/PermittedPositionStore.swift` | 225 | identical |
| `Thaw/MenuBar/Backends/ReadOnlyPositionStore.swift` | 215 | identical |
| `Thaw/MenuBar/Backends/StoreWritePermit.swift` | 117 | identical |
| `Thaw/MenuBar/InertSectionController.swift` | 150 | identical |
| `Thaw/MenuBar/MenuBarCapacitySnapshot.swift` | 196 | identical |
| `Thaw/MenuBar/RevealAttribution.swift` | 82 | identical |
| `Thaw/MenuBar/RevealTurns.swift` | 52 | identical |
| `Thaw/MenuBar/Settling/BarSettling+Holds.swift` | 87 | identical |
| `Thaw/MenuBar/Settling/BarSettling+Values.swift` | 215 | identical |
| `Thaw/MenuBar/Settling/BarSettling.swift` | 310 | identical |
| `Thaw/MenuBar/Settling/BarSettlingObservers.swift` | 41 | identical |
| `Thaw/Panels/LayoutEditor/LayoutEditorOrder.swift` | 143 | identical |
| `Thaw/Utilities/MenuBarDisplayCache.swift` | 47 | identical |
| `Thaw/Utilities/NSScreen+MenuBar.swift` | 312 | identical |
| `Thaw/Utilities/NotificationCenter+EventsTask.swift` | 43 | identical |
| `Thaw/Utilities/ScreenLock.swift` | 37 | identical |
| `Thaw/Utilities/SettlingWait.swift` | 69 | identical |
