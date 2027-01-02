# Vendored from Thaw

Thaw's menu bar order engine, built into Punkto so it behaves like Thaw for hiding, revealing and
reordering. Each file under `Sources/PunktoEngine/Vendored/` is a relative symlink to the same path
under `Thaw/`, so Punkto compiles Thaw's own source and can't fall behind it.

- Upstream: the files under `Thaw/` in this repository.
- Layout: `Sources/PunktoEngine/Vendored/` mirrors `Thaw/`. `Seams/` is Punkto's own code. `PunktoEngine.swift`, `PunktoClockBridge.swift`, which lets the Clock open Notification Center under Full as Thaw's input code does, `PunktoHiddenAppBadges.swift`, which reads hidden apps' Dock badges as Thaw does, `PunktoItemOwner.swift`, which picks the copy of an app that owns its menu bar item, `PunktoPressReaction.swift`, which tells whether an app reacted to a press, and `PunktoOverrideIndicator.swift`, which keeps the System & App Protection Override indicator a plain icon, are the only public API.
- One real file: `Vendored/App/AppState+ItemManager+Live.swift` is a trimmed copy of Thaw's. It leaves out
  `setUpItemManager`, which starts `PartnerItemsNotifier`, and `partlyHiddenBundleIDs`, since Punkto has no
  widgets of its own that hide one by one, and adds nothing. Bring a change to Thaw's file
  into it by copying the changed lines.

## Working with the links

- A change to a linked file under `Thaw/` changes Punkto too. After one, run Punkto's tests and build its
  app project as well as Thaw's; [Development](../../docs/DEVELOPMENT.md#tests) has the commands. CI does
  both for a pull request that changes a linked file, since `scripts/affected-packages.sh` follows the links.
- When a linked file stops compiling in Punkto, adapt `Seams/` and leave the link. Replace a link with a
  trimmed copy only when a seam can't stand in for what the file needs, and list the copy above.
- When the engine needs another file from `Thaw/`, link it at the mirrored path, with a relative target:

  ```sh
  cd packages/PunktoEngine/Sources/PunktoEngine/Vendored/Items/Support
  ln -s ../../../../../../../Thaw/Items/Support/NewFile.swift .
  ```

- To list the links, or the real files, of which there should be one:

  ```sh
  find packages/PunktoEngine/Sources/PunktoEngine/Vendored -type l
  find packages/PunktoEngine/Sources/PunktoEngine/Vendored -type f
  ```

SwiftFormat skips links, and SwiftLint covers only this package's own source files (`Seams/`,
`PunktoEngine.swift`, `PunktoClockBridge.swift`, `PunktoEngineState.swift`, `PunktoItemOwner.swift`, `PunktoPressReaction.swift`, `PunktoOverrideIndicator.swift` and the trimmed copy), so the
linked files are formatted and linted once, as Thaw's.

## Edits to vendored files

None: the links are Thaw's files. Vendored code saves through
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
Before Punkto shows hidden apps on quit, `prepareForQuit()` ignores further drag callbacks and cancels
the pending membership read, post-drag cache pass and structural normalization task. The cancelled
membership handle and any active drag hold keep structural writes blocked until `stop()` takes the
repair lane. A last drag that is still settling may go unsaved.
`onRequestMenuBarAgentPositionRefresh` takes the nudge that makes MenuBarAgent read each write of the order
table; Punkto answers it with its own status item, as Thaw does with its Visible icon. `noteRestrictionChange`,
`noteRevealHideTransition(active:)` and `refreshLayoutAfterReveal` forward the kit's callbacks from
Punkto's section context to its order engine, as Thaw's `RuntimeSectionContextAdapter` does for Thaw.

`PunktoRunningApps`, in the same file, hands Punkto's hider the vendored `RunningApplicationsWatch`, so it
hears apps without a Dock icon start and quit the way Thaw does. It needs no engine and runs with it off.

## Seams (not copied; written here)

| Seam file | Replaces / stands in for | Why |
|---|---|---|
| `SeamAppState.swift` | `typealias AppState = PunktoEngineState` (Punkto's own state, `PunktoEngineState.swift`), `MenuBarManager` (its agent nudge keeps Thaw's hold check; `setRevealHideTransitionActive` and `revealedSectionChanges` verbatim, less the Thaw Bar), `ControlItem`, `HIDEventManager`, `ImageCache`, `MenuBarSpacerManager`, `GroupFolders`, `MenuBarItemGroupManager`, `AppNavigationState`, `ProfileManager`, `NativeAppHidingExperiment`, `LayoutBarArrangedView`, `LayoutBarFeedbackCenter`, `OverflowFallbackIcon`, `SingleInstanceRule`, `ProfileSettleReapply`, `MenuBarItemImageCache` (3 members, 2 verbatim), `AXCropRules` (1 function, verbatim), `Duration.milliseconds` (verbatim), the `MenuBarGroupMoveRefusal` init (verbatim from MenuBarManager.swift) | The item manager reaches these through `appState`; the stub keeps its 100+ call sites unedited. `SingleInstanceRule` answers that every launch is the restart already taken, so the engine never asks Punkto to restart when apps refuse its Accessibility reads: Punkto can't mark a launch it started, so a restart could repeat. |
| `SeamMenuBarEngineConfiguration.swift` | `Thaw/MenuBar/MenuBarEngineConfiguration.swift` | Upstream protocol has 29 settings and extends `AppSettings`; only 7 are read. `PunktoEngineSettings`: no Always Hidden, Automatic, overflow experiments off. Hiding Apple's items is on when native hiding is off, as Thaw derives it. |
| `SeamMenuBarArrangementMode.swift` | `Settings/Models/MenuBarArrangementMode.swift` | Upstream pulls SwiftUI strings. |
| `SeamOverrideIndicator.swift` | `SettingsProcessApp.isRequested` and `PickedFileAccess.overrideIndicatorSwitches` | Default arguments of `OverrideIndicatorQuieter` and `OverrideIndicatorQuiet` name them. Punkto has no settings process and passes its own grant. |
| `SeamHidingMethod.swift` | `Settings/Models/HidingMethod.swift` | Same. |
| `SeamDefaults.swift` | `System/Defaults.swift` | Upstream needs SwiftUI/ThawUI; same call shape and key raw values, 11 keys. Registers Thaw's default where an unset read differs from it (`inputPauseThresholdMs` 50) and `NewItemsSection` as Visible, so a stored value still wins. Keeps `MenuBarEngineDefaults.store` on the same suite, as Thaw's does. |
| `SeamConstants.swift` | `Utilities/Constants.swift` lines 66-135 (`MenuBarTuning`), verbatim | Rest of file needs ThawUI and Info.plist. |
| `SeamMenuBarItem.swift` | `Items/Model/MenuBarItem.swift` lines 13 and 74-end, verbatim | `displayName`, `isUserActionable`, `customName` need spacers/folders/Defaults. |
| `SeamMenuBarSection.swift` | `MenuBarSection` (UI class): only the `Name` alias, plus `typealias Constants` | |
| `SeamEventHelpers.swift` | `MenuBarItemManager+EventHelpers.swift` lines 21-154 (`EventError`), 217-234 (`waitForMoveOperationBuffer`), 249-294 (`getCurrentBounds`, `currentBounds`, `nearestSameOwnerMatch`), verbatim; plus stubs for `waitForUserToPauseInput`, `groupPolicySet`, `rebalanceOverflowIfNeeded`, `applySavedLayout`, `recordVisibleControlObservation`, and a `MenuBarItem.displayName` | Synthetic-event posting, taps and `MouseHelpers` are unused by store-write moves. The stubs answer "nothing to do". |
| `SeamDiagnosticLines.swift` | `Utilities/DiagnosticLines.swift` lines 19-30, 50-64, verbatim | `boundaryRepair` only. |
| `SeamNewItemsPlacement.swift` | `Items/Layout/ThawLayoutExports.swift` | Default read from a constant instead of `Defaults.DefaultValue`. New items go to Visible, not Thaw's Hidden, since Punkto's Hidden holds only the apps the user chose. Setup replaces this default with the registered `NewItemsSection`, which `SeamDefaults.swift` also sets to Visible. |
| `SeamAXProviderExports.swift` | `Items/Interaction/AXProviderConfiguration+Thaw.swift`: its `@_exported import ThawAXProvider` | The rest sets Thaw's walk settings; Punkto installs its own. |
| `SeamMenuBarAllowState.swift` | `System/Permissions/MenuBarAllowState.swift` | Reads Control Center's per-app list through a granted file; stub says "cannot be told". |

## Cut (not copied)

`RuntimeSectionContextAdapter` (29 AppState uses, a template for Punkto's own context), `+Clicking`, `+ConcealedClick`,
`+LayoutReset` (892 lines: group policy, overflow rebalance, `applySavedLayout`, stubbed in `SeamEventHelpers.swift`),
`+AlphabeticalOrder`, `+ExternalActivation`, `+OpenMethods`, `+VisibleControlDiagnostics`, `SystemExtraStandIns`,
`NativeAppHidingExperiment`, `MenuBarItemGroupManager`, Capture/image cache, Spacers, Spacing, `EventTap`, `MouseHelpers`,
`HiddenAppsRestoreOffer`, `UserSwitchedOffApps`, `PartnerItemsNotifier` (so `App/AppState+ItemManager+Live.swift`
leaves out `setUpItemManager`; `start` does the rest of it), `MenuBarDisplayChangeEffects` and the display change
settle it starts, `MenuBarManager`'s watch for macOS hiding the bar, profiles, settings UI, Thaw Bar, Search.
