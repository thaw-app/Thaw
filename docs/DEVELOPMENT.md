# Developing Thaw

Contribution requirements, review expectations, and security reporting are in the shared [Thaw/Floe policies](https://github.com/thaw-app/.github).

## Requirements

- macOS 27.
- Xcode 27 or later. CI tests with Xcode 27.1.

This branch is Thaw 3, for macOS 27. Thaw 2, for macOS 15 and 26, is on `legacy/thaw-2`.

## Setup

```sh
brew install actionlint
sh scripts/install-swiftlint.sh    # pinned versions, in ~/.local/bin
sh scripts/install-swiftformat.sh
```

The Xcode build runs SwiftLint, so its version must match `.swiftlint-version`. CI checks formatting with the SwiftFormat version in `.swiftformat-version`; other versions format differently, so `scripts/format.sh` refuses to run them.

Outside the Thaw team, `devrun.sh` retries with a local signature when team signing fails. We've confirmed that build compiles, but not how the running app behaves, including its permissions.

## Build

```sh
./scripts/devrun.sh           # Release, installed as /Applications/Thaw Debug.app
./scripts/devrun.sh --debug   # Debug, for the debugger
./scripts/devrun.sh --ad-hoc  # Sign locally without trying the team first
./scripts/devrun.sh --clean-name  # Call itself Thaw on screen, for screenshots
```

Thaw Debug has its own bundle identifier (`com.stonerl.Thaw.debug`), so it runs next to a released Thaw with separate settings and permissions. Run it from /Applications: macOS 27 only treats a status item as Thaw's when the app is there, so a build run straight from Xcode's build folder loses its own icon when it hides items. `open Thaw.xcodeproj` is still the way to edit and debug the code.

`./scripts/devrun.sh --app punkto` builds Punkto instead and installs it as `/Applications/Punkto Debug.app` (`org.thaw.punkto.debug`). Like Thaw Debug, it stops a running copy and launches the new one, and it changes your real menu bar, so an agent asks before running it, as the [agent workflow](../AGENTS.md#build-and-run) says for Thaw.

### Punkto's order engine

Punkto can keep the menu bar order with Thaw's order engine (`packages/PunktoEngine`) instead of its own `PunktoOrderKeeper`. Settings has no switch for it: a hidden `UseOrderEngine` key turns it on, and Punkto reads it once at launch.

```sh
defaults write org.thaw.punkto.debug UseOrderEngine -bool true   # Punkto Debug; org.thaw.punkto for a release
defaults delete org.thaw.punkto.debug UseOrderEngine             # Back to PunktoOrderKeeper
```

Then quit Punkto and open it again. With the key on, Punkto adds the Hidden divider the engine needs and runs it. The engine places items around a reveal, as Thaw does, and applies the order chosen in the panel. Punkto's hider still decides which apps are hidden. The engine doesn't start while Punkto's status says Thaw is running, since both write the same order table. Punkto only reports that status when it can hide apps, so with hiding unavailable (for example Native hiding without access to the app list) the engine can start next to a running Thaw. With the key off, `PunktoOrderKeeper` and `PunktoOrder` remember and restore the order instead. They are to be removed.

## Xcode previews

Open `Thaw.xcodeproj`, select the Thaw scheme with the Debug configuration, and open a file containing `#Preview`. Show Xcode's Canvas and resume the preview. Use the canvas appearance controls to check both light and dark mode. A preview builds the view without installing or launching Thaw Debug through `devrun.sh`.

Similarly, to preview Punkto, open `packages/Punkto/Package.swift`, select the Punkto scheme, and open a file containing `#Preview`.

### Views to start with

The rows in [Visibility](../Thaw/Settings/SettingsPanes/Visibility) can render without a live menu bar:

- `VisibilityTimingRows.swift`: hover delay, name delay, timed rehide delay and the swap-on-click switch.
- `RecordingAlertRows.swift`: recording-alert controls. Its screen picker reads the connected display names, but does not start recording detection or display an alert.

These previews use their own `VisibilitySettings` model and the `com.stonerl.Thaw.visibility-previews` preferences suite, which is cleared when a new preview model is created. Sliders and toggles can be tried without changing the app's saved settings. The model is not set up to receive app events, and no menu bar managers are started.

### Adding a preview

Keep the preview and its helpers inside `#if DEBUG`. Preview macros participate in compilation; the guard keeps preview code and fixtures out of Release builds.

A fresh settings model is not enough to isolate a preview: its property setters still write through `Defaults`. Redirect that store to a dedicated preview suite before creating or editing the model. If the view uses `@AppStorage`, also supply that suite with `.defaultAppStorage(store)`.

For example, a standalone preview for the hover-delay row is:

```swift
#if DEBUG
    #Preview("Hover delay") {
        let domain = "com.stonerl.Thaw.hover-preview"
        guard let store = UserDefaults(suiteName: domain) else {
            preconditionFailure("Could not create the preview preferences")
        }
        store.removePersistentDomain(forName: domain)
        Defaults.store = store
        let settings = VisibilitySettings()
        settings.showOnHover = true
        return ThawForm {
            ThawSection {
                HoverDelayRow(settings: settings)
            }
        }
        .defaultAppStorage(store)
        .frame(width: 680, height: 300)
    }
#endif
```

`Defaults.store` is process-wide. Change it only in a preview host or an isolated test, never as part of the running app's UI. The Visibility previews share the setup in their folder rather than repeating it for each row.

### Views that need more isolation

[AppDelegate](../Thaw/App/AppDelegate.swift) skips normal setup when Xcode sets `XCODE_RUNNING_FOR_PREVIEWS` or `XCODE_RUNNING_FOR_PLAYGROUNDS`. That protects the app startup path; a view's own tasks, managers and button actions can still have side effects.

A view that reads `@Environment(AppState.self)` needs that environment supplied explicitly. For example, `GeneralSettingsPane` includes login and icon rows that read it; constructing `GeneralSettings` alone does not supply it. Keep any preview AppState unstarted and inspect the view's tasks and actions before enabling interaction. Do not call `launch`, manager `performSetup` methods, real layout writes or `thaw://` actions merely to make a preview work. Use sample data and disabled or substituted actions for those dependencies.

[SettingsPagePreview](../Thaw/Settings/SettingsPanes/SettingsPagePreview.swift) supplies such an AppState for a whole settings page, as the Displays and Thaw Bar previews do. It keeps settings in a throwaway suite, profiles in a temporary folder and menu bar spacing nowhere, and gives the page a settings link that leads nowhere. Settings changed on the page stay in that suite. What the page hands to the app goes over the link, as it does from the settings process, and gets no answer. Color samples and opening the Thaw Bar do nothing. A change saved to profiles, such as Apply on spacing, Use Template or applying the template to all displays, shows "Couldn't save display settings" after 30 seconds and puts the old value back. The Spaces tab shows its unsupported notice, because only the app can say whether the menu bar agent takes requests. A page's other actions still run. On these two pages, Identify flashes each display's name, Reapply Spacing first shows its confirmation alert, and a color well opens the Colors panel. Read a page's actions before previewing it this way.

The Profiles previews use the same AppState with made-up profiles from [ProfilesSettingsPreview](../Thaw/Settings/SettingsPanes/Profiles/ProfilesSettingsPreview.swift). The whole page asks a stand-in for the app, which answers with sample changes, saves a profile's switches in the preview's own list and refuses everything else, so nothing is applied to the menu bar. Open Focus Settings still opens System Settings.

Layout preloads captures from the live bar, so its page needs more isolation than a settings model and an environment value. Use the existing [offscreen settings tests](../ThawTests/Settings/SettingsPanes/SettingsPaneRenderTests.swift) as a guide to which pages can be rendered without starting the app. Live opening, hiding and item moves still need manual validation under the [agent workflow](../AGENTS.md#build-and-run).

## Code style

[Coding standards](CODING_STANDARDS.md) covers how code is written here. Configuration lives in [`.swiftlint.yml`](../.swiftlint.yml) and [`.swiftformat`](../.swiftformat).

```sh
sh scripts/format.sh
sh scripts/lint.sh --strict
```

## Tests

Use Swift Testing (`@Test` and `#expect`), not XCTest. Tests live in `ThawTests` and package test targets.

```sh
xcodebuild test -project Thaw.xcodeproj -scheme Thaw -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO
```

The app's tests are in five areas by folder: `items`, `settings`, `menubar`, `panels` and `rest`, which holds every folder the others don't name. CI runs only the areas a pull request's files need, which `git diff --name-only --no-renames origin/development...HEAD | node scripts/test-areas.ts affected` prints. A change to shared code, such as `Thaw/System`, `Thaw/UI` or `packages/MenuBarModel`, runs them all. So does a merge to `development`, unless an earlier run already ran them all on the same code. A package needs the areas of the files that import it. [test-areas.ts](../scripts/test-areas.ts) lists the folders in each area.

To build and run only some areas, add this to the command above. It needs Node.js 24 or later:

```sh
"EXCLUDED_SOURCE_FILE_NAMES=$(node scripts/test-areas.ts excluded items panels)"
```

An area also builds the helpers and the few test files its own tests use.

The app tests don't run a package's own test targets. To test a package you changed, name its folder:

```sh
sh scripts/test-packages.sh ThawConcurrency
```

For most packages that runs `swift test --package-path packages/<name>`, which also works on its own. A package that links PlatformRuntimeKit (`prk-bin` in its `Package.swift`, such as `Punkto` and `ThawAXProvider`) can't load it under `swift test`, so the script tests that one with `xcodebuild` and the package's scheme.

Punkto compiles some of Thaw's engine files through links in `packages/PunktoEngine`; [VENDORED.md](../packages/PunktoEngine/VENDORED.md) says how to list them. It compiles the panel pieces in `Thaw/UI/MenuBarPanel` and `Thaw/MenuBar/ControlItem/BadgeDot.swift` through links in `packages/Punkto/Sources/PunktoApp/Shared`. After changing one of those files under `Thaw/`, also run `sh scripts/test-packages.sh PunktoEngine Punkto` and build `packages/Punkto/App/Punkto.xcodeproj` with the command in the `packages` job of [ci.yml](../.github/workflows/ci.yml). CI does both for a pull request that changes a linked file.

To run every package's tests, use `sh scripts/test-packages.sh`. Name packages to run only those: `sh scripts/test-packages.sh ThawLayout ThawCapture`. CI runs the packages a change can break, which `git diff --name-only origin/development...HEAD | sh scripts/affected-packages.sh` lists, and builds the Punkto app when Punkto is among them.

## Resident memory benchmark

`scripts/bench-resident.sh` measures how much memory the installed Thaw Debug holds through a short scripted life. Install Thaw Debug with `./scripts/devrun.sh`, quit it, then run:

```sh
./scripts/bench-resident.sh
```

The script opens Thaw Debug with `--bench-resident`. Thaw reads its physical footprint, the memory figure Activity Monitor shows, at seven stages:

1. Just after it starts.
2. After its first scan of the menu bar settles.
3. After the Thaw Bar is shown and closed three times.
4. After search is shown and closed three times.
5. After Settings opens on the Layout page in the app and closes.
6. After the image cache's idle trim and a relief sweep.
7. The highest of twelve samples over the next minute.

Thaw then quits the normal way, and the script prints a table. It exits 1 when a stage is over its budget or the run doesn't finish. A run takes about three minutes.

It uses the live menu bar and your real settings. The Thaw Bar, search and Settings open on screen as they do when you open them. It moves no items and changes no settings. Settings remembers the page it last showed, so the benchmark puts your page back after showing Layout. Thaw needs its usual permissions: without Accessibility the first scan never starts and the run fails.

The budgets are in [ResidentBench.swift](../Thaw/App/ResidentBench.swift). They are first guesses from one Mac and need calibrating. The benchmark is not part of CI. `scripts/check-memory-budget.sh` is a separate check that draws Settings and search off screen without starting the app.

## Latency benchmark

`scripts/bench-latency.sh` measures how fast the installed Thaw Debug answers. Install Thaw Debug with `./scripts/devrun.sh`, quit it, then run:

```sh
./scripts/bench-latency.sh
```

The script opens Thaw Debug with `--bench-latency`. After the first scan of the menu bar settles, Thaw opens and closes the Thaw Bar, search and the icon pane, and shows and hides the hidden section, seven times each. It times each one from the request until the frame that answers it is committed, which is when the window server has it:

- `thaw-bar-open`, `search-open`, `icon-pane-open`, `section-show` and `section-hide`: Thaw's own work.
- `agent-show` and `agent-hide`: MenuBarAgent's part, from PlatformRuntimeKit reporting that it started showing or hiding the items until it reports that it finished. This is macOS's time, so it has no budget.

The first of the seven runs starts cold and is printed apart. The median and the worst of the other six are checked against the budgets. Thaw then quits the normal way, and the script prints a table. It exits 1 when a row misses its budget or the run doesn't finish. A run takes about two minutes.

It uses the live menu bar and your real settings. The Thaw Bar, search, the icon pane and the hidden section's items appear on screen as they do when you open them, and the hidden section is shown in the menu bar even if you use the Thaw Bar. It moves no items and changes no settings. When Always show hidden items is on for the display, the hidden section is already shown, so its rows aren't timed and the run fails. Thaw needs its usual permissions: without Accessibility the first scan never starts and the run fails.

Each interval is also a signpost under Points of Interest in Instruments, named as its row, except that both agent rows are `agent-transition`. A trace then shows them next to the work they contain. The budgets are in [LatencyBench.swift](../Thaw/App/LatencyBench.swift): one frame at 120 Hz for the median and two for the worst run. They come from the goal, not from runs, and need calibrating. The benchmark is not part of CI.

## Project documentation

- [Architecture](ARCHITECTURE.md).
- [Coding standards](CODING_STANDARDS.md).
- [Assurance case](ASSURANCE_CASE.md).
- [Release verification](VERIFYING_RELEASES.md).
- [URI schemes](URI_SCHEMES.md).
- [Frequent issues](../FREQUENT_ISSUES.md).
