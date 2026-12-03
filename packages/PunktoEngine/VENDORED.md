# Vendored from Thaw

Trimmed verbatim copy of Thaw's menu bar order engine, so Punkto can behave like Thaw for hiding,
revealing and reordering. Re-sync by copying the files below again and re-checking `Seams/`.

- Upstream: the files under `Thaw/` in this repository. The table at the end says which copies still
  match them; re-sync the ones that differ before changing their logic here.
- Layout: `Sources/PunktoEngine/Vendored/` mirrors `Thaw/`. `Seams/` is Punkto's own code. `PunktoEngine.swift` is the only public API.

## Edits to vendored files

None made for Punkto. Fixes go into `Thaw/` and the copy together, so a copy differs from Thaw's only
where one of them changed since it was copied, or where the copy is trimmed. Vendored code that writes
`UserDefaults.standard` reaches Punkto's engine suite instead: `PunktoEngineState.swift` declares
`UserDefaults.standard` inside this module, shadowing Foundation's. Everything else lives in `Seams/`
(declarations with the same names, so call sites stay verbatim) and in the package manifest (default
MainActor isolation, `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`, as the app target).

## Facade (`PunktoEngine.swift`, Punkto's own code)

Beyond `start`, `prepareReveal`, `restoreRevealedOrder` and `reconcileBoundaries`, it exposes
`loadSavedSectionOrder`, `mirrorSectionOrder`, `setSectionOrder(_:for:)` (the Layout editor's drop: record with
the kit, `scheduleSectionOrderApply`, apply at once when the section is revealed) and `stop()` (cancels queued
work, then takes the repair lane for good). `stop` exists because the manager has no teardown and its observers
are private; taking the lane is what keeps it from writing after Punkto shows every app on quit.
`userDragBegan()` and `userDragEnded()` report the user's ⌘-drags, which Thaw learns from its event tap.

## Seams (not copied; written here)

| Seam file | Replaces / stands in for | Why |
|---|---|---|
| `SeamAppState.swift` | `typealias AppState = PunktoEngineState` (Punkto's own state, `PunktoEngineState.swift`), `MenuBarManager`, `ControlItem`, `HIDEventManager`, `ImageCache`, `MenuBarSpacerManager`, `GroupFolders`, `MenuBarItemGroupManager`, `AppNavigationState`, `ProfileManager`, `NativeAppHidingExperiment`, `LayoutBarArrangedView`, `LayoutBarFeedbackCenter`, `OverflowFallbackIcon`, `SingleInstanceRule`, `ProfileSettleReapply`, `MenuBarItemImageCache` (2 members), `AXCropRules` (1 function, verbatim), `Duration.milliseconds` (verbatim), the `MenuBarGroupMoveRefusal` init (verbatim from MenuBarManager.swift) | The item manager reaches these through `appState`; the stub keeps its 100+ call sites unedited. |
| `SeamMenuBarEngineConfiguration.swift` | `Thaw/MenuBar/MenuBarEngineConfiguration.swift` | Upstream protocol has 30 settings and extends `AppSettings`; only 7 are read. `PunktoEngineSettings`: no Always Hidden, Automatic, experiments off. |
| `SeamMenuBarArrangementMode.swift` | `Settings/Models/MenuBarArrangementMode.swift` | Upstream pulls SwiftUI strings. |
| `SeamHidingMethod.swift` | `Settings/Models/HidingMethod.swift` | Same. |
| `SeamDefaults.swift` | `System/Defaults.swift` | Upstream needs SwiftUI/ThawUI; same call shape and key raw values, 11 keys. |
| `SeamConstants.swift` | `Utilities/Constants.swift` lines 66-142 (`MenuBarTuning`), verbatim | Rest of file needs ThawUI and Info.plist. |
| `SeamMenuBarItem.swift` | `Items/Model/MenuBarItem.swift` lines 12 and 73-end, verbatim (minus `ListOption`, already in MenuBarModel) | `displayName`, `isUserActionable`, `customName` need spacers/folders/Defaults. |
| `SeamMenuBarSection.swift` | `MenuBarSection` (UI class): only the `Name` alias, plus `typealias Constants` | |
| `SeamEventHelpers.swift` | `MenuBarItemManager+EventHelpers.swift` lines 21-154 (`EventError`), 217-234 (`waitForMoveOperationBuffer`), 249-294 (`getCurrentBounds`, `currentBounds`, `nearestSameOwnerMatch`), verbatim; plus stubs for `waitForUserToPauseInput`, `groupPolicySet`, `rebalanceOverflowIfNeeded`, `applySavedLayout`, `recordVisibleControlObservation`, and a `MenuBarItem.displayName` | Synthetic-event posting, taps and `MouseHelpers` are unused by store-write moves. The stubs answer "nothing to do". |
| `SeamDiagnosticLines.swift` | `Utilities/DiagnosticLines.swift` lines 19-30, 50-64, verbatim | `boundaryRepair` only. |
| `SeamNewItemsPlacement.swift` | `Items/Layout/ThawLayoutExports.swift` | Default read from a constant instead of `Defaults.DefaultValue`: Visible, since Punkto's Hidden holds only the apps the user chose. |
| `SeamMenuBarAllowState.swift` | `System/Permissions/MenuBarAllowState.swift` | Reads Control Center's per-app list through a granted file; stub says "cannot be told". |

## Cut (not copied)

`RuntimeSectionContextAdapter` (29 AppState uses, a template for Punkto's own context), `+Clicking`, `+ConcealedClick`,
`+LayoutReset` (913 lines: group policy, overflow rebalance, `applySavedLayout`, stubbed in `SeamEventHelpers.swift`),
`+AlphabeticalOrder`, `+ExternalActivation`, `+OpenMethods`, `+VisibleControlDiagnostics`, `SystemExtraStandIns`,
`NativeAppHidingExperiment`, `MenuBarItemGroupManager`, Capture/image cache, Spacers, Spacing, `EventTap`, `MouseHelpers`,
`HiddenAppsRestoreOffer`, `ItemOwnerLookup`, `UserSwitchedOffApps`, profiles, settings UI, Thaw Bar, Search.

## Kept files (124 files)

State compares each copy with `Thaw/` now: identical, trimmed (lines left out, none added), or differs
(lines the copy has and Thaw's doesn't, counted).

| Upstream path | Lines | State |
|---|---|---|
| `Thaw/Environment/IdleGate.swift` | 185 | identical |
| `Thaw/Items/Layout/DragGeometrySource.swift` | 25 | identical |
| `Thaw/Items/Manager/BoundaryRepairPass.swift` | 53 | identical |
| `Thaw/Items/Manager/ConvergenceBudget.swift` | 51 | identical |
| `Thaw/Items/Manager/ExplicitLayoutEdit.swift` | 45 | identical |
| `Thaw/Items/Manager/ItemMoveOptions.swift` | 31 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+AbsentAppSiblings.swift` | 23 | differs (2 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+AppLaunch.swift` | 25 | differs (1 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+Cache.swift` | 949 | differs (57 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+CacheGate.swift` | 34 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+CachePublication.swift` | 53 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+ControlItemOrder.swift` | 513 | differs (30 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+DrawnStoreMovePeers.swift` | 28 | differs (2 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+LayoutMoveSequence.swift` | 44 | differs (11 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+ManualMembership.swift` | 199 | differs (8 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+Moving.swift` | 2242 | differs (213 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+NotShownOnBar.swift` | 36 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+OrderConfirmation.swift` | 35 | identical |
| `Thaw/Items/Manager/MenuBarItemManager+OwnerLiveness.swift` | 53 | differs (3 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+Persistence.swift` | 222 | differs (8 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+PositionWriteTrace.swift` | 69 | differs (1 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+PreferredPositionTrust.swift` | 92 | differs (2 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+RestrictionRepair.swift` | 423 | differs (110 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+RevealRepair.swift` | 86 | differs (10 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+StartupSettling.swift` | 131 | differs (21 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+VolatileTitles.swift` | 92 | differs (3 lines) |
| `Thaw/Items/Manager/MenuBarItemManager+WriteHoldSituation.swift` | 55 | differs (5 lines) |
| `Thaw/Items/Manager/MenuBarItemManager.swift` | 1579 | differs (98 lines) |
| `Thaw/Items/Manager/MoveCircuitBreaker.swift` | 132 | differs (21 lines) |
| `Thaw/Items/Manager/MovePipelineMonitor.swift` | 86 | identical |
| `Thaw/Items/Manager/MoveRefusalGate.swift` | 117 | identical |
| `Thaw/Items/Manager/PostRestrictionReading.swift` | 33 | identical |
| `Thaw/Items/Manager/RepairCauseTraits.swift` | 53 | identical |
| `Thaw/Items/Manager/RepairLane.swift` | 222 | identical |
| `Thaw/Items/Manager/RepairLedger.swift` | 143 | identical |
| `Thaw/Items/Manager/RepairOrchestrator.swift` | 328 | identical |
| `Thaw/Items/Manager/RepairTurn.swift` | 124 | identical |
| `Thaw/Items/Manager/SectionOrderApplyGate.swift` | 105 | differs (4 lines) |
| `Thaw/Items/Manager/StrandRepairPass.swift` | 380 | identical |
| `Thaw/Items/Model/MenuBarItem+Ordering.swift` | 53 | identical |
| `Thaw/Items/Model/MenuBarItemCache+Liveness.swift` | 70 | differs (10 lines) |
| `Thaw/Items/Model/MenuBarItemTag.swift` | 11 | identical |
| `Thaw/Items/Model/RunningApplicationSnapshot.swift` | 41 | identical |
| `Thaw/Items/Persistence/MenuBarItemFailureLedger.swift` | 266 | identical |
| `Thaw/Items/Persistence/PositionStoreHygiene.swift` | 132 | differs (2 lines) |
| `Thaw/Items/Support/AbsentAppSiblings.swift` | 57 | identical |
| `Thaw/Items/Support/AccessRefusalRestart.swift` | 63 | differs (1 lines) |
| `Thaw/Items/Support/AppSiblingSections.swift` | 158 | identical |
| `Thaw/Items/Support/AuthoredLayout.swift` | 162 | identical |
| `Thaw/Items/Support/AuthoredOrder.swift` | 78 | identical |
| `Thaw/Items/Support/AutomaticPassInterruption.swift` | 72 | identical |
| `Thaw/Items/Support/AutomaticWriteBudget.swift` | 41 | differs (6 lines) |
| `Thaw/Items/Support/BarReadRecord.swift` | 43 | identical |
| `Thaw/Items/Support/BoundaryRepairBreaker.swift` | 94 | identical |
| `Thaw/Items/Support/BoundaryRepairMemory.swift` | 128 | identical |
| `Thaw/Items/Support/CacheDividers.swift` | 67 | identical |
| `Thaw/Items/Support/ClickTimeoutEstimator.swift` | 44 | identical |
| `Thaw/Items/Support/ConcealedOrderGuard.swift` | 28 | identical |
| `Thaw/Items/Support/ControlOrderRules.swift` | 270 | trimmed |
| `Thaw/Items/Support/ControlResortHold.swift` | 100 | identical |
| `Thaw/Items/Support/DeferredLayoutReconcileSchedule.swift` | 77 | identical |
| `Thaw/Items/Support/DividerSeat.swift` | 104 | identical |
| `Thaw/Items/Support/DragMembershipBaseline.swift` | 44 | identical |
| `Thaw/Items/Support/IgnoredPreferredWrites.swift` | 40 | identical |
| `Thaw/Items/Support/KnownIdentitySeeding.swift` | 28 | identical |
| `Thaw/Items/Support/LateLoginArrivals.swift` | 73 | differs (1 lines) |
| `Thaw/Items/Support/LayoutWaitGeometry.swift` | 55 | identical |
| `Thaw/Items/Support/LeftOutMemberWatch.swift` | 219 | differs (1 lines) |
| `Thaw/Items/Support/MenuBarAgentLayoutWait.swift` | 185 | identical |
| `Thaw/Items/Support/MoveFailureMemory.swift` | 115 | identical |
| `Thaw/Items/Support/MoveJudgement.swift` | 74 | identical |
| `Thaw/Items/Support/MoveTargeting.swift` | 137 | identical |
| `Thaw/Items/Support/NewItemRoute.swift` | 22 | identical |
| `Thaw/Items/Support/NotShownOnBar.swift` | 36 | identical |
| `Thaw/Items/Support/NotificationCenterLayoutHold.swift` | 59 | identical |
| `Thaw/Items/Support/ObservedMembership.swift` | 221 | differs (7 lines) |
| `Thaw/Items/Support/OrderRecording.swift` | 87 | identical |
| `Thaw/Items/Support/OverflowDeficits.swift` | 164 | differs (2 lines) |
| `Thaw/Items/Support/OverflowRebalanceRequest.swift` | 23 | identical |
| `Thaw/Items/Support/ParkedItems.swift` | 42 | identical |
| `Thaw/Items/Support/PendingPassTeardown.swift` | 66 | identical |
| `Thaw/Items/Support/PostRestrictionRepairItemID.swift` | 23 | identical |
| `Thaw/Items/Support/PostRestrictionRepairSchedule.swift` | 73 | identical |
| `Thaw/Items/Support/ProfileOrderHold.swift` | 51 | identical |
| `Thaw/Items/Support/RepublishAbsenceMemo.swift` | 166 | differs (1 lines) |
| `Thaw/Items/Support/RevealRepairDecision.swift` | 13 | identical |
| `Thaw/Items/Support/SavedOrderMirrorGate.swift` | 72 | identical |
| `Thaw/Items/Support/ScheduledPass.swift` | 95 | identical |
| `Thaw/Items/Support/SectionDragSkip.swift` | 67 | identical |
| `Thaw/Items/Support/SectionMovePlanning.swift` | 149 | identical |
| `Thaw/Items/Support/SectionTransitionDestination.swift` | 42 | identical |
| `Thaw/Items/Support/SettledSectionOrder.swift` | 50 | identical |
| `Thaw/Items/Support/SettlingSourcePIDs.swift` | 17 | identical |
| `Thaw/Items/Support/SignatureStabilityGate.swift` | 51 | identical |
| `Thaw/Items/Support/StoreMovePeers.swift` | 54 | identical |
| `Thaw/Items/Support/StoredWeights.swift` | 92 | identical |
| `Thaw/Items/Support/StrandRepairEnvironment.swift` | 179 | identical |
| `Thaw/Items/Support/StrandSelection.swift` | 191 | identical |
| `Thaw/Items/Support/StrandedAlwaysHiddenDivider.swift` | 94 | identical |
| `Thaw/Items/Support/VisibleOrderCompletion.swift` | 46 | identical |
| `Thaw/Items/Support/WriteHold.swift` | 104 | trimmed |
| `Thaw/MenuBar/Backends/MenuBarBackendProvider.swift` | 19 | identical |
| `Thaw/MenuBar/Backends/MenuBarItemPresserProvider.swift` | 14 | identical |
| `Thaw/MenuBar/Backends/MenuBarLayoutPlannerProvider.swift` | 18 | identical |
| `Thaw/MenuBar/Backends/MenuBarModuleDirectoryProvider.swift` | 14 | identical |
| `Thaw/MenuBar/Backends/MenuBarPositionStoreProvider.swift` | 60 | identical |
| `Thaw/MenuBar/Backends/MenuBarPresentationProvider+ItemSession.swift` | 14 | identical |
| `Thaw/MenuBar/Backends/MenuBarPresentationProvider.swift` | 33 | identical |
| `Thaw/MenuBar/Backends/PermittedPositionStore.swift` | 215 | identical |
| `Thaw/MenuBar/Backends/ReadOnlyPositionStore.swift` | 215 | identical |
| `Thaw/MenuBar/Backends/StoreWritePermit.swift` | 117 | identical |
| `Thaw/MenuBar/InertSectionController.swift` | 150 | identical |
| `Thaw/MenuBar/MenuBarCapacitySnapshot.swift` | 196 | identical |
| `Thaw/MenuBar/RevealAttribution.swift` | 82 | identical |
| `Thaw/MenuBar/RevealTurns.swift` | 40 | differs (1 lines) |
| `Thaw/MenuBar/Settling/BarSettling+Holds.swift` | 71 | trimmed |
| `Thaw/MenuBar/Settling/BarSettling+Values.swift` | 215 | identical |
| `Thaw/MenuBar/Settling/BarSettling.swift` | 307 | differs (1 lines) |
| `Thaw/Panels/LayoutEditor/LayoutEditorOrder.swift` | 143 | identical |
| `Thaw/Utilities/MenuBarDisplayCache.swift` | 47 | identical |
| `Thaw/Utilities/NSScreen+MenuBar.swift` | 302 | differs (2 lines) |
| `Thaw/Utilities/NotificationCenter+EventsTask.swift` | 38 | differs (1 lines) |
| `Thaw/Utilities/ScreenLock.swift` | 37 | identical |
| `Thaw/Utilities/SettlingWait.swift` | 69 | identical |
