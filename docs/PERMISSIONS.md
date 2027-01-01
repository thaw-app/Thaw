# Permissions

## What you can switch off

In Thaw 3, these are the first switches under **Privacy** in Settings.

| Switch | What it does |
|---|---|
| **Automatic updates** | Off, Check only, or Check and download. |
| **What's New notes** | Fetches the release notes when you open What's New. |
| **Show release notes after an update** | Opens What's New the first time Thaw starts after an update. |
| **Let apps change settings** | Lets apps you approve change Thaw with `thaw://` links. See [Apps that control Thaw](#apps-that-control-thaw). |

You can also refuse [Screen Recording](#screen-recording). [What Thaw sends over the network](NETWORK.md) lists every call Thaw makes.

## What Thaw asks for

| Permission | Do you need it? | What Thaw does with it |
|---|---|---|
| Accessibility | Yes | Moves menu bar items. Without it, nothing can be hidden. |
| Menu Bar Layout Access | Only with Thaw 3 on macOS 27 | Reads and updates the one file where macOS 27 keeps the menu bar's order. |
| Screen Recording | No | Draws live previews of items and takes a tint from your wallpaper. |

Thaw asks for the ones it needs the first time it opens. Some optional features ask for more when you switch them on.

## Grant or check a permission

1. Right-click Thaw's icon in the menu bar and choose **Settings…**.
2. In Thaw 2, choose **Advanced**, then **Permissions**. In Thaw 3, choose **Privacy**.
3. Grant the one that is missing.

## Accessibility

Thaw needs it to move items between sections. Hiding, revealing and rearranging all depend on it.

It also reads the badges on the Dock's app icons, so a hidden app's unread count can show on the Thaw icon, in the Thaw Bar and in the right-click pane. Thaw reads them only while an app is hidden and Show notification badges from hidden apps on the Thaw icon is on in General.

### macOS 27.3 and later

From macOS 27.3, the **Accessibility** list in System Settings is only for assistive apps, such as screen readers. Thaw is granted in **Privacy & Security → System & App Protection Override** instead.

When Thaw asks, macOS shows a warning with what any app in that list could do, such as **Read and Monitor Everything**. macOS shows the same warning for every app that asks. Thaw uses the access only for your menu bar: to read its items and the app menus beside them, hide and move items, open the one you click, and check whether the desktop is in front.

1. In the warning, click **OK** on each item, then **Allow System & App Protection Override**. Enter your password if macOS asks.
2. If you closed the warning, open **System Settings → Privacy & Security → System & App Protection Override**, click **+**, choose Thaw, then choose **Override System Protections**.

Don't choose **Choose Apps**. It lets Thaw control only the apps you pick, and Thaw needs every app in the menu bar. If Thaw was added that way, click **ⓘ** next to it and turn on **Control Your Entire Mac and All Apps**. From Thaw 3.0.2, the permissions window tells you when this is needed.

To reset it and be asked again, run this in Terminal:

```sh
tccutil reset Accessibility com.stonerl.Thaw
```

Then open Thaw and grant it when the prompt appears.

## Menu Bar Layout Access

This is for Thaw 3 on macOS 27. Thaw 2 does not ask for it.

macOS 27 keeps the menu bar's order in one protected file. Thaw shows a panel, you pick that file, and Thaw can read and change that file and no other. With it, items move into place without your pointer moving.

If you decline, Thaw offers Full Disk Access as a fallback. It never asks for that first.

## Screen Recording

You can refuse this one. Hiding, revealing and moving items in the menu bar work without it.

With it, when you open a hidden item from the Thaw Bar, Thaw takes a new picture of the item once its menu closes, so macOS shows its screen recording indicator for a moment.

Thaw shows hidden items on the menu bar to take their pictures only when you press **Capture Hidden Items** in Layout, whichever hiding method you use. Until then, an item without a picture shows as its app's icon. If you turn on **Capture hidden items automatically** in Layout, Thaw also does this on its own while you're away from your Mac.

Without it:

- The Thaw Bar, search and Layout draw each item as its app's icon instead of a live preview.
- Tooltips and the wallpaper tint are off.

Thaw 2.0 could not show items in the Thaw Bar, search or Layout without it. Thaw 2.1 and Thaw 3 can.

### macOS keeps asking after you said yes

1. Open **System Settings → Privacy & Security → Screen Recording**.
2. Remove Thaw from the list.
3. Add it again.

## Apps that control Thaw

An app that changes Thaw's settings through `thaw://` links has to be authorized first. The first time, Thaw shows a dialog with the app's name and what it wants. See [URL schemes](URI_SCHEMES.md).

If items still do not move after Accessibility is granted, see [Frequent issues](../FREQUENT_ISSUES.md).
