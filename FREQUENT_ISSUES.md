# Frequent Issues <!-- omit in toc -->

Check here before [filing a bug](https://github.com/thaw-app/Thaw/issues/new/choose). Your problem may already be known, and many have a workaround.

Thaw 3.0 runs on macOS 27, and Thaw 2.x runs on macOS 26 and, from 2.2, on macOS 15. macOS 27 changed how menu bar items work, so the two have separate sections. Start with the one for your macOS version. [Versions and update channels](docs/VERSIONS.md) says which Thaw you have.

- [macOS 27 (Thaw 3.0)](#macos-27-thaw-30)
  - [Known macOS 27 limitations](#known-macos-27-limitations)
    - [Several items from one app](#several-items-from-one-app)
    - [Apple's own items](#apples-own-items)
    - [Clock and Control Center](#clock-and-control-center)
    - [Items pinned from Control Center](#items-pinned-from-control-center)
    - [Game Mode](#game-mode)
    - [Wi-Fi, Bluetooth and Sound with the Native hiding method](#wi-fi-bluetooth-and-sound-with-the-native-hiding-method)
    - [Zoom and the Native hiding method](#zoom-and-the-native-hiding-method)
    - [A Menu Bar switch linked to another program](#a-menu-bar-switch-linked-to-another-program)
    - [Tray icons listed as `explorer.exe`](#tray-icons-listed-as-explorerexe)
    - [Recording and microphone indicators](#recording-and-microphone-indicators)
    - [Full screen](#full-screen)
    - [Very many apps running](#very-many-apps-running)
    - [Siri and voice](#siri-and-voice)
    - [Shortcuts and Focus](#shortcuts-and-focus)
    - [Live Activities](#live-activities)
    - [Apps that need their own update](#apps-that-need-their-own-update)
    - [Apps running outside `/Applications`](#apps-running-outside-applications)
    - [Items that show changing text](#items-that-show-changing-text)
    - [Uneven spacing](#uneven-spacing)
    - [App icons instead of previews](#app-icons-instead-of-previews)
    - [iStat Menus](#istat-menus)
  - [Little Snitch on macOS 27](#little-snitch-on-macos-27)
  - [Thaw's own icon is missing on macOS 27](#thaws-own-icon-is-missing-on-macos-27)
- [macOS 15 and 26 (Thaw 2.x)](#macos-15-and-26-thaw-2x)
  - [`brew` says thaw@beta does not run on this macOS](#brew-says-thawbeta-does-not-run-on-this-macos)
  - [Items end up in the wrong section](#items-end-up-in-the-wrong-section)
  - [Thaw removed an item](#thaw-removed-an-item)
  - [Thaw's own icon is missing: how to open Settings](#thaws-own-icon-is-missing-how-to-open-settings)
  - [Layout changes on its own](#layout-changes-on-its-own)
  - [How do I solve the `Thaw cannot arrange menu bar items in automatically hidden menu bars` error?](#how-do-i-solve-the-thaw-cannot-arrange-menu-bar-items-in-automatically-hidden-menu-bars-error)
  - [An item is visible in the menu bar but missing from Layout settings](#an-item-is-visible-in-the-menu-bar-but-missing-from-layout-settings)
  - [Little Snitch](#little-snitch)
  - [CodexBar](#codexbar)
  - [Multi-monitor / plugging in a display](#multi-monitor--plugging-in-a-display)
  - [Menu bar spacing (beta) hides or clips items](#menu-bar-spacing-beta-hides-or-clips-items)
  - [What Thaw will and won't quit](#what-thaw-will-and-wont-quit)
  - [Screen Recording and permission prompts](#screen-recording-and-permission-prompts)
  - [Hidden items still visible when the Thaw bar is off](#hidden-items-still-visible-when-the-thaw-bar-is-off)
  - [Flickering, refreshing, or "dancing" icons](#flickering-refreshing-or-dancing-icons)
  - [Live Activities and iPhone mirroring](#live-activities-and-iphone-mirroring)
  - [High CPU or memory usage](#high-cpu-or-memory-usage)
- [Before you file a bug](#before-you-file-a-bug)

## macOS 27 (Thaw 3.0)

macOS 27 changed how menu bar items are hidden and arranged. In Thaw 3, open **Settings → Layout → Options** to check your **Hiding method** (Native or Full) and see **Known macOS 27 limitations**. If you're in the separate Layout window, open Settings to find Options.

### Known macOS 27 limitations

These are known. You don't need to report them.

#### Several items from one app

Some apps' menu bar items cannot be hidden independently with the current macOS 27 mechanism. An item in Hidden can stay visible when another item from the same app is in Visible. To hide them, put all of that app's items in the same section. [#1125](https://github.com/thaw-app/Thaw/issues/1125)

#### Apple's own items

With the Full hiding method, macOS hides Focus, AirDrop, Now Playing, Fast User Switching, Live Activities and the camera indicator whenever any other item is hidden, and never hides Time Machine or the Input menu. Choose the Native hiding method to keep them on the menu bar, or turn on **Replace Control Center items** in **Settings → Layout → Apple’s Items** to put Thaw icons in their place, which you can move and hide.

#### Clock and Control Center

macOS keeps these at the right end of the menu bar, and Thaw leaves them where macOS puts them. With the Full hiding method you can still hide them by putting them in a hidden section. Siri isn't pinned, so you can move items to its right.

#### Items pinned from Control Center

Home and other items pinned from Control Center leave the menu bar while Hidden is closed if you use the Full hiding method. Layout marks them. Thaw can't keep them on the bar.

#### Game Mode

With the Native hiding method, you can hide its icon like any other item. macOS shows it again for a few seconds each time a game opens, and then Thaw hides it. With the Full hiding method it stays on the menu bar whichever section you put it in.

#### Wi-Fi, Bluetooth and Sound with the Native hiding method

With the Native hiding method, Thaw hides Apple's Wi-Fi, Bluetooth and Sound by turning them off in Control Center's menu bar settings. They stay off while you show hidden items, so opening Hidden doesn't bring them back. To reach them from the menu bar, turn on **Replace Control Center items** in **Settings → Layout → Apple’s Items** and choose Wi-Fi, Bluetooth or Sound. Thaw then shows its own icons for them, which hide and show like any other item. Their menus are Thaw's own; Apple's are still in Control Center. [#1661](https://github.com/thaw-app/Thaw/issues/1661)

#### Zoom and the Native hiding method

With the Native hiding method, Zoom and some other apps stay on the menu bar, because System Settings → Menu Bar has no entry for them.

#### A Menu Bar switch linked to another program

An app can stay visible with Native hiding even when System Settings → Menu Bar lists it. If Thaw can read Control Center's app list, the warning in Layout can show which other programs macOS lists for the app's switch.

Some apps use a separate helper. Leave the record alone if you don't recognise the program or it could be a helper. If you've confirmed the switch points to the wrong program, these steps worked for the person who reported [#2024](https://github.com/thaw-app/Thaw/issues/2024).

1. Quit Thaw and the affected app.
2. Back up the live `trackedApplications` preference through CFPreferences (for example by saving the data returned by `CFPreferencesCopyValue` for `trackedApplications` in `~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter`) alongside a copy of the `.plist` file, because `cfprefsd` can hold changes not yet written to disk.
3. Decode the binary plist data in `trackedApplications` (an array of alternating key and record entries), remove only the affected app's key/record pair, re-encode it as a binary plist, and write it back through `CFPreferencesSetValue` followed by `CFPreferencesSynchronize`. Do not delete the whole `trackedApplications` key, or you will reset every app's Menu Bar switch.
4. Restart `ControlCenter` and `MenuBarAgent`.
5. Open the app, then Thaw.

#### Tray icons listed as `explorer.exe`

These come from Windows apps in CrossOver and Wine. Thaw can't move or hide them, because macOS reports no app identity for them and hiding depends on one. Layout lists them in Visible, but with the Full hiding method macOS may not draw them. [#1310](https://github.com/thaw-app/Thaw/issues/1310)

#### Recording and microphone indicators

On macOS 27.0.1, ⌘-dragging one makes macOS's menu bar process restart about a minute later, with or without Thaw. Afterwards some icons can come back out of order; dragging them into place on the menu bar fixes it. A Control Center control such as Timers can stay missing until you open Edit Controls. macOS 27.2 doesn't have this problem.

#### Full screen

On macOS 27.0.1, videos in a browser can't go full screen, and the menu bar can stay on screen over full-screen apps. This is a macOS bug. Quitting MenuBarAgent in Activity Monitor fixes it until it comes back. [#1404](https://github.com/thaw-app/Thaw/issues/1404)

#### Very many apps running

With about 240 apps, Thaw can't read the whole menu bar in time, so icons can go missing from Layout for a moment or come back in a different order. [#1367](https://github.com/thaw-app/Thaw/issues/1367)

#### Siri and voice

Siri doesn't run Thaw's actions when you ask by voice. The same actions work from Shortcuts and Spotlight.

#### Shortcuts and Focus

macOS 27 can hide the Shortcuts item at launch, and Thaw cannot manage it yet. [#1105](https://github.com/thaw-app/Thaw/issues/1105), [#1154](https://github.com/thaw-app/Thaw/issues/1154)

macOS can keep the Focus icon off the menu bar while items are hidden, whichever Focus is on, Sleep and Do Not Disturb included. Thaw can't bring Apple's icon back, but it can show its own Focus icon instead. If macOS is set to show Focus in the menu bar, open **Settings → Layout → Apple’s Items** and choose **Show Focus** in the **Focus is hidden** notice. You can also choose Focus under **Replace Control Center items** on the same tab. [#1124](https://github.com/thaw-app/Thaw/issues/1124), [#1477](https://github.com/thaw-app/Thaw/issues/1477)

#### Live Activities

macOS 27 hides some Live Activity items and gives Thaw no way to bring them back on demand. [#1095](https://github.com/thaw-app/Thaw/issues/1095)

#### Apps that need their own update

An app built for the older menu bar can sit in the wrong place, refuse to hide, or show no icon. f.lux behaves this way today. The fix has to come from the app's developer, so check for an update to that app.

#### Apps running outside `/Applications`

With **Full**, macOS may leave an icon off the menu bar and the Thaw Bar while other items are hidden, even if you put it in Visible. This can happen when the app or its helper runs from `~/Applications`, a build folder or another folder outside `/Applications`. Layout shows a warning for affected items.

To keep the app where it is, choose **Native** in **Settings → Layout → Options → Hiding method**. Native doesn't have this location restriction. If Thaw asks for **Control Center App List** access, select `group.com.apple.controlcenter.plist` in the file picker. This also works for apps such as Synology Drive that keep their helper in `~/Library/Application Support`.

If the app itself or a helper inside it provides the icon, you can keep **Full** by moving the app to `/Applications` and reopening it. The icon can take a few seconds to a few minutes to appear. Moving the app leaves a separately installed helper in place, so use **Native** in that case. [#1374](https://github.com/thaw-app/Thaw/issues/1374), [#1326](https://github.com/thaw-app/Thaw/issues/1326)

#### Items that show changing text

A temperature, a clock or a transfer rate can land next to where you put it rather than exactly there. macOS places these from memory, not from Thaw's layout.

#### Uneven spacing

Each app adds its own padding around its items, so the same spacing setting can still leave uneven gaps. Applying spacing can also restart menu bar apps so they pick up the new value. [#1126](https://github.com/thaw-app/Thaw/issues/1126)

#### App icons instead of previews

When Thaw has no usable capture of an item, including when Screen Recording is off, it shows the app's icon instead. That is on purpose. If an item disappears completely, report it. [#1119](https://github.com/thaw-app/Thaw/issues/1119)

#### iStat Menus

Thaw and iStat Menus work well together since iStat Menus 7.5.1. If iStat items misbehave, update iStat Menus first.

### Little Snitch on macOS 27

Thaw can't see Little Snitch's menu bar icon until Little Snitch allows GUI scripting. In Little Snitch's settings, under **Security**, turn on **Allow GUI Scripting access to Little Snitch**.

While Little Snitch is running and its icon is missing, **Settings → Menu Bar Layout** shows a reminder with a button that opens Little Snitch.

### Thaw's own icon is missing on macOS 27

macOS 27 has its own switch for each app's menu bar items, separate from Thaw's icon setting. Check both:

1. **System Settings → Menu Bar → Allow in Menu Bar → Thaw**.
2. **General → Show Thaw icon** in Thaw's settings. To open them without the icon, see [Thaw's own icon is missing: how to open Settings](#thaws-own-icon-is-missing-how-to-open-settings).

If both are on, check where Thaw is installed. macOS can leave Thaw's icon off the menu bar while other items are hidden when Thaw runs from outside `/Applications`, including the Applications folder in your home folder (`~/Applications`). Homebrew installs there when its `appdir` is set to it. Quit Thaw, move it to `/Applications` and open it again. Your settings are kept. Thaw's settings say "Thaw runs from outside the Applications folder" when this is the cause.

If Thaw is in `/Applications`, the menu bar may be full. When macOS runs out of room, it shows its own arrow to the left of the items, and a newly installed Thaw gets no place for its icon. Thaw can't hide anything until the icon is there, so Layout stays empty and Thaw's settings say "The menu bar is full".

1. Quit a few menu bar apps until macOS's arrow is gone. The Thaw icon can take a minute to appear.
2. In **Menu Bar Layout**, move the items you don't need to Hidden.
3. Open the apps you quit again.

Related reports: [#1699](https://github.com/thaw-app/Thaw/issues/1699), [#1766](https://github.com/thaw-app/Thaw/issues/1766).

## macOS 15 and 26 (Thaw 2.x)

### `brew` says thaw@beta does not run on this macOS

```text
Error: thaw@beta: This cask does not run on macOS versions older than Golden Gate.
```

The `thaw` and `thaw@beta` casks install Thaw 3, which needs macOS 27. On macOS 26, install Thaw 2 with `brew install thaw-app/tap/thaw@2`. On macOS 15, use `brew install thaw-app/tap/thaw@2-beta`.

Your settings stay when you switch between casks, because they are not stored in the app. See [Versions and update channels](docs/VERSIONS.md).

### Items end up in the wrong section

macOS inserts new status items at the far left, which Thaw treats as the Hidden section (or Always Hidden when enabled). Some apps don't persist their position across relaunch, so Thaw may treat them as new even after you moved them.

Fix:

1. Open **Settings → Menu Bar Layout** and drag the item into the correct section.
2. **⌘ Command + drag** the item in the menu bar.
3. Move the **New Items** badge to your preferred default section (Thaw 2.0 remembers layout through profiles and that badge).
4. Use **Reset layout** only to start over; it can move every item back to Visible.

If an item keeps returning to Hidden or Always Hidden after reboot, the host app likely isn't saving its position. For [Little Snitch](#little-snitch) and [CodexBar](#codexbar), see their sections; both have known upstream causes.

Related: [#607](https://github.com/thaw-app/Thaw/issues/607), [#707](https://github.com/thaw-app/Thaw/issues/707), [#675](https://github.com/thaw-app/Thaw/issues/675), [#605](https://github.com/thaw-app/Thaw/issues/605).

### Thaw removed an item

Thaw cannot delete menu bar items. A vanished item was usually moved into the Hidden or Always Hidden section by macOS or by your layout.

Fix:

1. **Option + click** the Thaw icon to reveal the always-hidden section (or double-click an empty area of the menu bar if you enabled that in **Settings → Advanced**).
2. **⌘ Command + drag** the item into a different section.

### Thaw's own icon is missing: how to open Settings

If Thaw's own menu bar icon is missing, open its Settings directly from Terminal:

```sh
open "thaw://open-settings"
```

This is an existing [action URL](docs/URI_SCHEMES.md#supported-actions); it does not require enabling Settings URI automation or authorizing a caller to change settings.

Once Settings opens:

1. Check **General → Show Thaw icon**.
2. On macOS 27, also see [Thaw's own icon is missing on macOS 27](#thaws-own-icon-is-missing-on-macos-27).
3. If **Show Thaw icon** is on and the icon is still missing, follow [Before you file a bug](#before-you-file-a-bug). Include your Thaw and macOS versions, installation path, and which displays are affected. Note separately whether Settings opens, Layout shows items, and hidden items can be revealed.

Opening Settings restores access to the controls; it does not establish that the menu bar problem is fixed. Related report: [#1135](https://github.com/thaw-app/Thaw/issues/1135).

### Layout changes on its own

Thaw persists item order per profile. Drift usually comes from one of:

- macOS or a host app relaunching its status item with a new identity.
- A display topology change (plugging in a monitor, waking from sleep, Sidecar, KVM switch).
- A spacing change that requires Thaw to relaunch apps with menu bar items.

When spacing must be applied across a transition, Thaw may relaunch affected apps, which can look like icons jumping or duplicating briefly. Enable **Confirm before relaunching apps** in **Settings → Displays** to get a prompt first.

If order keeps changing without any display or app changes, it may be a bug. See [Before you file a bug](#before-you-file-a-bug).

Related: [#702](https://github.com/thaw-app/Thaw/issues/702), [#717](https://github.com/thaw-app/Thaw/issues/717), [#718](https://github.com/thaw-app/Thaw/issues/718).

### How do I solve the `Thaw cannot arrange menu bar items in automatically hidden menu bars` error?

macOS doesn't expose enough of the menu bar for Thaw to rearrange items while **Automatically hide and show the menu bar** is active.

Fix:

1. Open **System Settings → Control Center**.
2. Set **Automatically hide and show the menu bar** to **Never** (below).
3. Update your layout in **Settings → Menu Bar Layout**.
4. Return **Automatically hide and show the menu bar** to your preferred setting.

![Disable Menu Bar Hiding](https://github.com/user-attachments/assets/74c1fde6-d310-4fe3-9f2b-703d8ccb636a)

### An item is visible in the menu bar but missing from Layout settings

Some apps draw icons outside the status-item APIs Thaw enumerates, or host their icon under `com.apple.controlcenter` without a stable identifier. Thaw may show the icon in the bar but not list it by name in **Settings → Menu Bar Layout**.

macOS also prevents certain system items from being repositioned with **⌘ Command + drag**: they follow the cursor during the drag but snap back on release.

For known problematic apps, see [Little Snitch](#little-snitch) and [CodexBar](#codexbar).

### Little Snitch

Little Snitch's agent (`at.obdev.littlesnitch.agent`) often appears at the Accessibility layer as `com.apple.controlcenter:Item-0` without a stable source PID, so Thaw must identify it indirectly (marker-pair resolution) rather than by bundle ID. Symptoms that look like Thaw bugs but stem from how Little Snitch hosts its status item on macOS 26:

| Symptom | Example issues |
|---------|----------------|
| Icon not listed by name in Layout settings | [#709](https://github.com/thaw-app/Thaw/issues/709) |
| Icon moves back to Hidden / Always Hidden after a few minutes | [#651](https://github.com/thaw-app/Thaw/issues/651), [#575](https://github.com/thaw-app/Thaw/issues/575) |
| Icon won't stay where you place it (regression in 2.0.0-beta.13) | [#643](https://github.com/thaw-app/Thaw/issues/643) |
| Dragging in Layout settings has no lasting effect | [#372](https://github.com/thaw-app/Thaw/issues/372), [#709](https://github.com/thaw-app/Thaw/issues/709) |
| Clicking the icon while hidden makes the Thaw icon follow the cursor | [#332](https://github.com/thaw-app/Thaw/issues/332) |
| Duplicate Little Snitch Agent after wake from sleep | [#641](https://github.com/thaw-app/Thaw/issues/641) |

Fix:

1. In Little Snitch's settings, under **Security**, turn on **Allow GUI Scripting access to Little Snitch**. Without it, Little Snitch ignores the events Thaw sends to move its icon.
2. **Update Thaw** to the latest 2.x release. 2.0.0-beta.14+ has improved matching for Control Center-hosted items ([#643](https://github.com/thaw-app/Thaw/issues/643)); the beta 13 "will not stick" regression should not recur.
3. If the icon vanishes when Thaw launches, quit Thaw, **⌘ Command + drag** the Little Snitch icon to the far right of the menu bar, then relaunch Thaw ([#709](https://github.com/thaw-app/Thaw/issues/709)).
4. Clear Thaw's cache and reset Accessibility, then re-grant when prompted ([#643](https://github.com/thaw-app/Thaw/issues/643)):

   ```sh
   rm -rf ~/Library/Caches/com.stonerl.Thaw
   tccutil reset Accessibility com.stonerl.Thaw
   ```

5. If Little Snitch **Network Monitor meters** keep returning to Always Hidden, place them from Little Snitch's own preferences rather than only through Thaw ([#575](https://github.com/thaw-app/Thaw/issues/575)).
6. If layout problems started after installing **CodexBar 0.29.x**, see [CodexBar](#codexbar). Corrupted Control Center state can affect Little Snitch and other Control Center-hosted items.

Still broken: the icon may never appear under the name "Little Snitch" in Layout settings even when visible in the bar ([#709](https://github.com/thaw-app/Thaw/issues/709)), and moving it only inside Thaw's Layout panel may not stick. Menu-bar **⌘ Command + drag** (with Thaw quit, if needed) is more reliable.

If none of this helps, file a bug with diagnostic logs. Search the log for `obdev`, `littlesnitch`, and `marker-pair`. Absence of `at.obdev.littlesnitch.agent` usually means Thaw hasn't identified the item yet.

### CodexBar

CodexBar issues are upstream: certain versions wrote state into macOS Control Center preferences that caused Thaw (and other menu bar managers) to misplace the icon into Hidden or Always Hidden ([#605](https://github.com/thaw-app/Thaw/issues/605)).

Affected versions:

| Version | Status |
|---------|--------|
| 0.27.0 | Reported broken ([#605](https://github.com/thaw-app/Thaw/issues/605) comment) |
| 0.28.0 | Worked in maintainer testing |
| 0.29.0 | Known bad: corrupts Control Center files ([#605](https://github.com/thaw-app/Thaw/issues/605)) |
| 0.29.1 | Fixed for some users |
| 0.30.1+ | Upstream fix shipped ([#605](https://github.com/thaw-app/Thaw/issues/605), [CodexBar v0.30.1](https://github.com/steipete/CodexBar/releases/tag/v0.30.1), [steipete/CodexBar#1122](https://github.com/steipete/CodexBar/pull/1122)) |

Fix:

1. Update CodexBar to **[v0.30.1](https://github.com/steipete/CodexBar/releases/tag/v0.30.1) or newer**.
2. If the menu bar still behaves oddly after upgrading, reset Control Center preferences ([#605](https://github.com/thaw-app/Thaw/issues/605)):

   ```sh
   killall ControlCenter

   rm ~/Library/Preferences/com.apple.controlcenter.plist
   rm ~/Library/Preferences/ByHost/com.apple.controlcenter*.plist
   ```

3. Re-pin CodexBar to the Visible section in **Settings → Menu Bar Layout**.

Corrupted Control Center state from 0.29.x can also cause **Little Snitch**, **Timemator**, and other Control Center-hosted items to drift ([#643](https://github.com/thaw-app/Thaw/issues/643) comments). If multiple apps misbehave at once, fix CodexBar first.

### Multi-monitor / plugging in a display

Connecting, disconnecting, or switching displays can cause brief visual glitches (resolution flicker, extra spacing), often transient.

Thaw may relaunch apps with menu bar items when a display transition requires applying different menu bar spacing. That can produce duplicate icons if the host app also relaunches its agent. The duplicate usually belongs to the app, not Thaw. Thaw does not quit macOS system services during this; see [What Thaw will and won't quit](#what-thaw-will-and-wont-quit).

Fix:

1. Enable **Confirm before relaunching apps** in **Settings → Displays**.
2. Wait a few seconds after a display change before editing layout.
3. After wake from sleep, quit and reopen Thaw if layout looks stale.

Related: [#591](https://github.com/thaw-app/Thaw/issues/591), [#685](https://github.com/thaw-app/Thaw/issues/685), [#641](https://github.com/thaw-app/Thaw/issues/641), [#708](https://github.com/thaw-app/Thaw/issues/708).

### Menu bar spacing (beta) hides or clips items

Spacing is a beta feature. Values far from the default (especially negative spacing) change how many items fit; items can end up under the notch or off-screen while still appearing in Layout settings.

Fix:

1. Return spacing to the default and confirm all items are reachable.
2. Re-apply spacing in small steps.
3. If a system app is missing after a spacing change (for example Spotlight), restart it with `launchctl kickstart -k gui/$(id -u)/com.apple.Spotlight`, or log out and back in.

Related: [#664](https://github.com/thaw-app/Thaw/issues/664).

### What Thaw will and won't quit

Menu bar spacing lives in a single system-wide preference, and a status item only picks up a new value when its owning process starts. To apply spacing right away, Thaw restarts the apps that own menu bar items. It sorts them into three groups first:

- **Apps macOS launches for you** (Spotlight, the input menu, Dock, Time Machine) are restarted through `launchctl kickstart`, so launchd stays their launching parent. Quitting one and relaunching it directly is rejected by macOS at exec, and the item would stay gone until you rebooted ([#720](https://github.com/thaw-app/Thaw/issues/720)).
- **System binaries no LaunchAgent claims** are left alone entirely. Thaw has no way to bring them back, so it never takes them down ([#1070](https://github.com/thaw-app/Thaw/issues/1070)).
- **Your own apps** are asked to quit and launched again. Thaw asks; it never force-quits. An app that declines (a save sheet, a long operation) keeps running and keeps the previous spacing.

The trade-off is that anything Thaw skips keeps its old spacing until it next starts on its own. Spacing changes are rare; a permanently dead Spotlight is not worth an evenly spaced menu bar.

If you would rather Thaw never restart apps, set **When applying spacing** to **Wait until next restart** in **Settings → Displays**. Thaw still writes the new spacing to the system preference, but leaves every app running; the new spacing appears the next time each app starts on its own (after a restart, or when you reopen it). This avoids the restart disruption when plugging in or unplugging monitors, at the cost of spacing not taking effect immediately.

### Screen Recording and permission prompts

Thaw uses **Screen Recording** for live previews and wallpaper-derived tints. Hiding, revealing, and rearranging items don't need it. Without the permission, Thaw draws each item as its owning app's icon in the Thaw Bar, the layout bars, and the search panel (older builds showed an error on those surfaces instead; see [#628](https://github.com/thaw-app/Thaw/issues/628)).

Fix:

1. Grant permissions under **Settings → Advanced → Permissions**.
2. If macOS keeps re-prompting after reboot despite approval ([#683](https://github.com/thaw-app/Thaw/issues/683)), remove Thaw from **System Settings → Privacy & Security → Screen Recording**, then add it again.

[Permissions](docs/PERMISSIONS.md) explains what each permission is for and how to reset one.

### Hidden items still visible when the Thaw bar is off

Disabling **Use Thaw Bar** stops Thaw from actively concealing items. Icons hidden while the bar was enabled may stay visible until Thaw manages the layout again.

Fix: turn **Use Thaw Bar** back on, or open **Settings → Menu Bar Layout** and re-apply your sections.

Related: [#610](https://github.com/thaw-app/Thaw/issues/610).

### Flickering, refreshing, or "dancing" icons

Frequent redraws are often caused by the host app updating its status item (for example Shazam or Amphetamine), not by Thaw. Mission Control and space switches can also trigger full layout storms ([#718](https://github.com/thaw-app/Thaw/issues/718)).

Fix:

1. Update Thaw to the latest release.
2. Check whether the affected app has a menu-bar redraw setting.
3. If flicker started after a Thaw update, file a bug with logs; it may be a regression.

Related: [#678](https://github.com/thaw-app/Thaw/issues/678), [#649](https://github.com/thaw-app/Thaw/issues/649).

### Live Activities and iPhone mirroring

Live Activities mirrored from an iPhone (Screen Continuity) can interfere with layout operations ([#722](https://github.com/thaw-app/Thaw/issues/722), [#556](https://github.com/thaw-app/Thaw/issues/556)). Gaps or empty spaces in the menu bar during mirroring are a known limitation.

Fix: pause iPhone mirroring, or wait until the Live Activity ends before editing layout.

### High CPU or memory usage

Sustained high CPU or RAM after long uptime is not expected ([#680](https://github.com/thaw-app/Thaw/issues/680), [#599](https://github.com/thaw-app/Thaw/issues/599)).

Fix:

1. Quit and reopen Thaw.
2. Disable **Enable diagnostic logging** when you're not actively debugging.
3. If usage stays high, file a bug with logs (see below).

## Before you file a bug

1. Confirm you are on the **latest Thaw release** for your macOS: 2.x on macOS 15 and 26, 3.0 on macOS 27 (see [Versions and update channels](docs/VERSIONS.md)). On macOS 27, check [Known macOS 27 limitations](#known-macos-27-limitations) first.
2. Search [open and closed issues](https://github.com/thaw-app/Thaw/issues?q=is%3Aissue) for duplicates.
3. Note your **display setup** (single vs multiple monitors).
4. Enable **Settings → Advanced → Diagnostics → Enable diagnostic logging**, reproduce the issue, and attach the log from **Reveal Logs in Finder**.
5. Use the [bug report template](https://github.com/thaw-app/Thaw/issues/new/choose). Reports without enough detail to reproduce may be closed until more information is provided.
6. Issues are English only. Machine translation (AI or any other tool) is accepted.
7. Thaw is free and run by a small team with limited time, so reports with clear steps and logs are looked at first. Issues that lack the requested details, or get no reply after two follow-ups from us, are closed. Issues with no activity are marked stale after 14 days and closed after about 21, unless they are labelled `accessibility`, `blocked`, `parked`, `help wanted` or `keep open`. A closed issue can be reopened with the missing details.
8. Accessibility problems, such as something VoiceOver can't read or a control the keyboard can't reach, go in the [accessibility form](https://github.com/thaw-app/Thaw/issues/new?template=4-accessibility.yml) and don't need a log. See [Accessibility](ACCESSIBILITY.md).

If a reset looks like the answer, [Reset or uninstall](docs/RESET_AND_UNINSTALL.md) lists the options from smallest to largest.

**Support policy:** Thaw versions below **1.2.0** on macOS versions below **15.7.7** are no longer supported. macOS 15 and later are actively supported.
