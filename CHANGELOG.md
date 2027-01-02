# Changelog

All notable changes to Thaw are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

The `release.yml` workflow reads the section matching the release tag
(`## [tag]`) and uses it as the release notes for both the GitHub Release
and the Sparkle appcast, unless overridden with the `release_notes` input.

Each release's sections go in this order:

1. `### New`
2. `### Changed`
3. `### Fixed`
4. `### Known issues`

Leave out a section that would be empty. If one runs long, split it by area
with `####` headings, such as `#### Layout`. Do not put the area in the
section's name.

Anything else goes before the first section, or in its own section after
these four. The website shows each section's name beside its list, and counts
the items under New and Fixed.

## [Unreleased]

### Changed

- Reduced mode is gone. [Punkto](https://www.getthaw.app/punkto) replaces it and can bring over the apps you chose. If you still use it, Thaw says so once when it opens.
- The hidden `enableRevealMotion` and `enableLayoutWorkshop` switches are gone. Showing and hiding, and Layout, look as they do without them.

### Fixed

- Right-clicking Thaw's icon just after the Thaw Bar opens or closes brings up its sidebar or menu at once. It could take over a second, and clicking again made it take longer.

## [3.2.0-alpha.1] - 2027-01-01

**macOS 27 only · Build 150**

The first alpha of 3.2.0, with your Mac's readings in the menu bar and your own items in a panel. Includes everything in 3.1.0.

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

- Widgets can show live readings in the menu bar, each on its own: CPU, memory, network, battery, storage, docking station, sound, device batteries and local servers. Each one shows always or only when something needs your attention.
- The Widgets icon shows your Mac's volume in live mode, and says when it's muted or fixed.
- With Native hiding, each widget and the unified icon can go in its own section in Layout.
- Settings › Widgets has everything the Widgets window had, with your Mac's readings at the top, one tab for the widgets and one for the unified icon, which you can turn off on its own. Clicking the Widgets icon opens it.
- Your Items is one list for as many apps, files, links and Shortcuts as you like, in groups. All of it opens in a panel under the menu bar, with your battery's time left at the top.
- Choose whether the CPU and network widgets update every 2 or 4 seconds, in Settings › Widgets.

### Changed

- Capture Hidden Items and Pop Out Editor are now above your sections, next to new Undo and Redo buttons.
- With Native hiding, Edit is in the same row as those buttons.
- From macOS 27.4, Layout no longer shows the list of known macOS 27 limitations.
- The first time you set up Thaw, it opens Layout, where you can hide your first item.
- With Native hiding, Layout tells you to choose Edit, then Done, and how to see your hidden items again.
- When Layout can't load your items, you can try again without closing the window.

### Fixed

- The Widgets icon uses much less memory each time it changes.
- A shortcut you set in the welcome is still there after you reopen Thaw.
- Pressing Return in a group's name without changing it no longer erases the name.
- Continue in the permissions window no longer makes macOS ask for Screen Recording when you haven't asked for it.
- Layout loads your items without Screen Recording, and Pop Out Editor works before you choose Edit.
- When you connect or disconnect a display while Thaw's icon is missing, Thaw tries to bring it back right away instead of after up to a minute.

## [3.1.0] - 2027-01-04

**macOS 27 only · Build 148**

Thaw 3.1 turns Simple Mode back into classic Thaw, adds a pane and a sidebar you open from Thaw's icon, and lets you put your own items in the menu bar. With Native hiding, a full menu bar keeps the order you gave it, and what doesn't fit waits in the Thaw Bar.

Your settings, profiles and hiding method carry over from Thaw 3.0. A right click on Thaw's icon keeps opening the menu until you choose the pane in Settings › General.

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

#### Simple Mode

- Simple Mode brings back classic Thaw: hiding, Layout, Appearance, the Thaw Bar and shortcuts in the full window's sidebar, with fewer pages and options.
- All Settings in the toolbar leaves Simple Mode for every page and option, including profiles, scripts, triggers, widgets and modules.
- If you only want to hide menu bar items, [Punkto](https://www.getthaw.app/punkto) is Thaw at its smallest. It replaces Reduced mode and the one-page Simple Mode of earlier versions. Reduced mode is deprecated and goes in a later release; Try Punkto… in its menu opens Punkto's page.

#### Right-click pane and sidebar

- Right-clicking Thaw's icon can open a pane with your menu bar's apps by section, as a list or as icons. Click an app or press Return to open its item, or drag apps between sections or into a new order.
- The pane can open as a sidebar down the edge of the screen, and a pin keeps it open while you work in other apps.
- Type in the pane to filter its apps by name, including names you gave items. The sidebar has a search field, and Return opens the app you found.
- Undo or ⌘Z takes back a move in the pane.
- In the sidebar, select several apps to show or hide them all at once or move them to Always Hidden.
- The sidebar lists hidden apps with a Dock badge first, under Needs Attention, and a click opens them.
- In the sidebar, click a section's header to fold it. While you drag, it opens folded sections, lights up the ones the apps can go to and makes room where they'll land.
- The sidebar shows your active profile with a menu to switch profiles, and has switches to swap shown and hidden items and to turn Zen Mode on and off.
- Right-click in Settings › General chooses whether a right click on Thaw's icon opens its menu or the pane. If you're updating, it keeps opening the menu until you choose the pane.

#### Layout

- With Native hiding, Layout has an Edit button. The bars stay as they are until you press it. While you edit, nothing is hidden or moved under the pointer and Layout does not warn that the menu bar is out of room, so you can drag freely; Done saves the order and, when “Move items that don’t fit into Hidden” is on, moves what does not fit into the Thaw Bar. By @mackid1993.
- The menu bar can keep your Hidden items in view on the left, after the front app’s menus. Turn it on in Layout, under Options.
- In Layout, Forget Item removes an item its app no longer has, and Undo brings it back. By @mackid1993.
- You can rearrange the items inside a group in Layout by dragging one over the others, with Shift-Option-Left Arrow and Shift-Option-Right Arrow, or from VoiceOver's actions menu. Dragging an item out of its group still moves the whole group. By @mackid1993.
- With Native hiding, right-click an item or group while editing Layout, or Option-right-click it in the Thaw Bar, and choose Hide When There’s No Room to have that app leave first when the menu bar is full. It needs “Move items that don’t fit into Hidden” to be on. It is not listed in the Thaw Bar while it is gone, and comes back when there is room. By @mackid1993.
- Layout has Capture hidden items automatically, which takes the pictures your hidden items are missing while you're away from your Mac. Suggested by @jgordon00 in [#1890](https://github.com/orgs/thaw-app/discussions/1890).
- Layout has a switch that hides the System & App Protection Override indicator. It needs access to one file you pick, or Full Disk Access. By @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).
- The Game Mode icon can be hidden with the Native hiding method. Requested by mrleblanc101 on Discord.
- Removing a spacer or ungrouping a group on the Layout page offers Undo for a few seconds.

#### Groups, spacers and your own items

- Settings › Layout › Your Items adds up to four menu bar items of your own. Each opens an app, a file or folder, a link or a Shortcut, or shows a menu of them.
- An item that opens an app can show that app's Dock badge, such as unread mail.
- A group shown as a folder can be kept in Hidden: drag its icon to the place you want in Hidden in Settings › Layout. Click it in the Thaw Bar and its items open underneath, while the Thaw Bar stays open. Until then they wait in Always Hidden, if you use that section. The folder shows the badges of the apps in it as one. On a Mac with a display where Hidden opens in the menu bar, the folder keeps its menu bar icon too. Suggested by @MattyB95 in [#1960](https://github.com/orgs/thaw-app/discussions/1960).
- Profiles remember which groups are folders, how they look and whether they are in Hidden.
- Turning a folder on or off in the Groups tab can be undone.
- A group folder's icon can be one of Thaw's icons or an image you pick, and a picked image can follow the menu bar's light or dark look. Suggested by @p3P4 in [#1880](https://github.com/thaw-app/Thaw/issues/1880).
- In Settings › Layout › Spacers, a spacer can show a line, dot, slash, star, diamond or heart instead of an empty gap, in its own color or the menu bar's.
- A spacer can show your own text: choose Text as its mark in Settings › Layout › Spacers.

#### Thaw Bar

- The Thaw Bar has two more arrangements: Split gives each group its own piece of the bar, and List shows each item's name in a row.
- The Thaw Bar can show each item's name below its icon, set for each display with Show names below icons in Settings › Thaw Bar. Suggested by @Ofenbank in [#1973](https://github.com/thaw-app/Thaw/issues/1973).
- The Thaw Bar can open in the menu bar itself, in place of the front app's menus: choose In the menu bar, on the left as its Location.
- You can rearrange items in the Thaw Bar by Command-dragging them, as on the menu bar. A Command-click still opens the item. In a bar opened with a shortcut, Option or Command-Option with an arrow key moves the highlighted item, and VoiceOver has the moves in its actions menu. By @mackid1993.
- Hovering an item in the Thaw Bar or on Layout's bars names which of its app's items it is, such as iStat Menus: CPU, from the tooltip the app set on it. A name you gave the item still wins. By @mackid1993.
- With Native hiding on macOS 27, hidden items that keep changing, such as iStat Menus' readouts, stay up to date in the Thaw Bar and its folders, refreshed when it opens and about once a minute while it stays open. By @mackid1993.
- An app you approved can show your hidden items in the Thaw Bar's place, such as Droppy in the notch. Turn on “Show hidden items in an approved app” in Thaw Bar settings, under All Displays.
- The Thaw Bar's Item size goes up to 200%, for large displays. Suggested by @Ofenbank in [#1887](https://github.com/thaw-app/Thaw/issues/1887).

#### Menu bar look and icons

- When a hidden app has a badge on its Dock icon, such as unread messages, a dot appears on Thaw's icon, and the Thaw Bar and the pane show the badge on that app's items. The option is in Settings › General. Its wording was suggested by benji and Mr. Peanutbutter on Discord.
- Thaw's icon animates when you show or hide items.
- Settings › General has icon packs: add a folder or images once, then pick them wherever you choose an icon for the menu bar.
- The menu bar look can add a beam of light that circles the Thaw Bar and the search field while they're open, and runs along the menu bar while hidden items show.
- The menu bar's look can show only while a window touches the menu bar, and stay clear otherwise. Turn on “Only when a window touches the menu bar” in Appearance, under Advanced.
- With the Split menu bar shape, a supported window manager's workspace bar that sits in the menu bar gets its own pill when there is room for one.
- Scroll over the Sound item in the menu bar to change the volume, and middle-click it to mute. Turn it on in Visibility, under On scroll.
- The Time Machine replacement shows your latest backup at the top of its menu.

#### Search and Shortcuts

- Right-click a search result for its actions, including Rename…, and to see the section it's in. Search also finds an item you renamed by its old name.
- ⌘Z in search takes back the moves you made since it opened.
- Settings search finds settings by words in your language once they're translated, and offers to turn on a module that's off when it finds one of its features.
- Shortcuts has actions to set Zen Mode on or off, search menu bar items, toggle the Thaw Bar and get the active profile.

#### Settings

- Settings › Troubleshooting can export your settings and profiles to a file and import them on this Mac or another. Suggested by @AuthorProxy in [#1590](https://github.com/thaw-app/Thaw/issues/1590).
- Settings › Troubleshooting starts from what you see, such as a missing icon, checks the likely causes and offers the fix that fits.
- Troubleshooting has a Find Removed Apps tool. It lists the apps macOS still keeps in Control Center's menu bar app list after they were deleted and removes the ones you leave checked. Apps it could not check start unchecked. Apple's items and Thaw are never listed. Thaw backs up the list first, then restarts Control Center and the menu bar. By @mackid1993.
- Settings › Shortcuts filters by name, by keys such as ⌥S or “option s”, or by whether a shortcut is assigned, and marks two shortcuts that use the same keys.
- A line under a shortcut says when macOS refused its keys or something else uses them, such as another Thaw shortcut, macOS or Copy. Use Only Here takes the keys from the other Thaw shortcut.
- Settings › Profiles says which profile is active and why, such as your Focus or this Space, and lists the rules that apply where the menu bar is now.
- Settings › Visibility and the pane say why Zen Mode is on, such as a shared screen or the camera, and Turn Off for Now keeps it off until that ends.
- Settings › Displays sums up what each display does, copies one display's settings to another and compares two displays.
- Settings › Appearance says which look you're editing, undoes changes and copies Light Mode's look to Dark Mode.
- Settings › Modules lists what Thaw does on its own, such as applying a profile when a display becomes active, and what it did recently.
- What's New links to a page on the website that lists what Thaw can access.

### Changed

- New installs hide with Native on every macOS 27 version. If you're updating, Thaw keeps the hiding method you had.
- On macOS 27.4 and later, Settings › Layout › Options no longer shows Hiding method, since Native is the only one there, and its options are in fewer groups.
- Text size in Settings › General, from Small to Extra Large, replaces the app zoom, and every Thaw window follows it.
- Settings › General lists what a click, double-click, Option-click and right-click on Thaw's icon do in one place, beside an icon you can try them on.
- Thaw's Sound panel is laid out like Apple's, shows the battery of your AirPods and their case, and opens AirPods settings.
- The Thaw Bar and search ease in from where they open, the notch details grow from the notch, and each closes back the way it came.
- The highlight in the Thaw Bar slides from icon to icon.
- Showing and hiding items in quick succession changes the message under the menu bar in place.
- While you record a shortcut, the keys you hold show as key caps.
- Icons you drag on the Layout page cast a shadow while you hold them.
- Capture Hidden Items shows a check when it's done.
- Switching tabs on the Layout page brings the new tab in from its side.
- The line under the Layout page's bars is shorter, with the rest behind an info button, and Capture Hidden Items stands out when pictures are missing.
- Settings › Thaw Bar picks the display from the same picture as Displays, and When opened by a shortcut is now under All Displays.
- Settings › Profiles names the selected profile in each section, and keeps replacing a profile apart from applying it.
- Settings › Privacy has a button that opens the website page on what Thaw can access.
- The welcome screens offer the same update choices as Settings: Off, Check only, or Check and download.
- In Appearance, Round screen corners is under Advanced.
- New settings, and the pages they are on, have a New tag in Settings.
- Settings shows fewer warnings.
- In Simple Mode, Settings runs in its own process, as it already did with Simple Mode off, so closing it frees its memory. Layout still runs in Thaw itself.
- Thaw uses less processor time while the menu bar is idle and while the Thaw Bar is open.
- Thaw checks for Dock badges and Mission Control less often while nothing changes, to use less CPU.
- An app that shows Thaw's hidden items can now fetch only the pictures that changed, so Thaw does less work each time one does.

### Fixed

#### Order and a full menu bar

- With Native hiding, clicking a hidden item in the Thaw Bar opens its menu on a nearly full menu bar, including when macOS puts the item behind its overflow arrow. By @EncodeTS in [#1920](https://github.com/thaw-app/Thaw/pull/1920).
- Fixed running menu bar items folded behind macOS's native overflow arrow disappearing from Layout on macOS 27. By @EncodeTS in [#1927](https://github.com/thaw-app/Thaw/pull/1927).
- With Native hiding, an app you show appears on its section's side of Thaw's icon, from the Thaw Bar too. By @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).
- With Native hiding, moving an item to Hidden or Always Hidden in Layout no longer moves other sections' icons or Thaw's own. By @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).
- Fixed clicking hidden items from the Thaw Bar on a notched display with multiple Spaces or an external monitor failing to expand native overflow and open the item's menu on macOS 27.3.
- Fixed items dragged back to Visible returning to Hidden after a wide menu bar item fails to fit beside the notch on macOS 27. By @EncodeTS in [#1944](https://github.com/thaw-app/Thaw/pull/1944).
- An app and the helper app inside it, which macOS can only hide together, now move, show and hide together, so neither icon goes missing. Reported by @mrtomatwo in [#1971](https://github.com/thaw-app/Thaw/issues/1971).
- Thaw waits to move visible items back into place when the Hidden divider is on the wrong side of Thaw’s icon on the same display. By @oops-ai.
- Live Activities and recording indicators no longer appear in Layout or in the saved order. They still take room on the menu bar, so Thaw hides other items to make space for them. By @mackid1993.
- With Native hiding, the order you set in Layout is no longer replaced by the menu bar's own order when macOS does not take it, so a group such as iStat Menus keeps the order you gave it. A Command-drag on the menu bar still sets the order, and macOS moving items around later no longer replaces it. By @mackid1993.
- With Native hiding, a group of items, from one app or one you made, keeps its order when the menu bar is full and it moves to the Thaw Bar, and when it comes back. The Thaw Bar and Layout list it in that order, and a new order you give it there holds on the menu bar. By @mackid1993.
- With Native hiding, Thaw remembers how wide each hidden item is across a relaunch, so it no longer brings back an item that has no room on a full menu bar. By @mackid1993.
- With Native hiding, items no longer flip between the menu bar and the Thaw Bar every few seconds while a Live Activity such as a timer is showing. By @mackid1993.
- With Native hiding, macOS's overflow arrow no longer stays up after Thaw starts on a full menu bar. By @mackid1993.
- With Native hiding, an app with several menu bar items now moves to the Thaw Bar whole when the menu bar is full, even when macOS has already folded some of its items behind its overflow arrow. By @mackid1993.
- With Native hiding, when the menu bar is full, Thaw hides enough items that macOS no longer folds one behind its overflow arrow. By @mackid1993.
- On macOS 27, when macOS's overflow arrow stays up, Thaw reads the menu bar again within seconds and makes room, instead of waiting for something else to change. By @mackid1993.
- With Native hiding, an app that comes back from the Thaw Bar when the menu bar has room again, as after you end a timer, takes the places you gave it in Layout. Its items could come back out of order and on both sides of Thaw's icon. By @mackid1993.
- On macOS 27, items moved to the Thaw Bar because the menu bar was full come back on their own once there is room again, instead of staying there until the display changes. Thaw measures the free room on the menu bar first, so they no longer come back while it is still full and bring macOS's overflow arrow back. By @mackid1993.
- With Native hiding, opening an app with several menu bar items from the Thaw Bar again right after closing it no longer brings back macOS's overflow arrow. By @mackid1993.
- With Native hiding on macOS 27, an app that does not fit keeps its own pictures in Layout and the Thaw Bar instead of its app icon. Thaw keeps the app on the menu bar until it has a picture of each of its items, then moves it to the Thaw Bar, and keeps those pictures across relaunches and updates. By @mackid1993.
- With Native hiding, the Thaw Bar lists every item of an app that does not fit on the menu bar, in the order you saved, instead of only the items Thaw last read, in their old places. By @mackid1993.
- Layout lists every item you placed whose app is running, including items macOS folded behind its overflow arrow and stopped reporting, Apple's among them while macOS's overflow arrow is up. They show their last picture or their app's icon and can be dragged like any other, and the order you give them holds when they come back to the menu bar. By @mackid1993.
- With Native hiding, an item that Thaw once read twice while its app was being shown no longer stays in the Thaw Bar and Layout as a second copy. By @mackid1993.
- With Native hiding, an app you keep in Visible that did not fit now comes out left of Thaw's icon when you open it from the Thaw Bar, a group whole, like any hidden item. It takes the place you gave it again once there is room for it. By @mackid1993.
- Items hidden because the menu bar was full come back after a Live Activity ends.
- Icons of an app that shows several, such as CodexBar, keep the order you drag them into. Reported by @fangerya in [#2045](https://github.com/thaw-app/Thaw/issues/2045).
- When the menu bar is full on a Mac with a notch, a new item no longer stays visible beside a group of new items that was moved out, which left a gap in the order. By @elior-esh.
- Layout keeps Control Center and the Clock at the end of Visible when another item moves there.
- Changing displays no longer mixes up the order of visible items. By @EncodeTS.
- LinearMouse stays in the section you put it in when the battery level it shows changes. Reported by @MeteorSkyOne in [#2059](https://github.com/thaw-app/Thaw/issues/2059).
- Visible icons no longer jump back and forth after Thaw puts a divider back in place. By @EncodeTS.
- Raycast's weather item keeps one place when the temperature changes, and temperatures already saved as separate items collapse back to that one item. By @krxshp.
- An item that couldn't move to its place is tried again, instead of being left alone until a relaunch. By @krxshp.

#### Thaw Bar and hidden items

- When menu bar icons briefly lose their names during a reveal, Thaw can restore more names when nearby icons compete for the same position or macOS reports them out of order. By @krxshp.
- The Thaw Bar page says when Thaw opened the Thaw Bar because hidden items didn't fit, instead of calling it off. Visibility shows where hidden items appear as two pictures. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- Clicking an icon revealed by the menu bar's overflow arrows no longer opens the Thaw Bar on top of the icon's menu. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- Clicking the Apple menu as the Thaw Bar opens or closes no longer leaves you unable to type in other apps or on the lock screen. Reported by @ilazycat in [#1972](https://github.com/thaw-app/Thaw/issues/1972).
- Hidden menu bar items now keep their captured icons more reliably after restarting Thaw. By @EncodeTS in [#1967](https://github.com/thaw-app/Thaw/pull/1967).
- Thaw no longer stops responding for a few seconds when another app asks it for its item pictures.
- Moving through the Thaw Bar with the arrow keys keeps the highlighted item in view, and up and down stay in the same column of a grid.
- Hidden menu bar items of programs that aren't packaged as an app no longer go missing after you restart the program or Thaw.
- Opening a hidden item while macOS is slow to show it no longer leaves the menu bar stuck over full-screen apps.
- ⌘-dragging Thaw's icon to the left, past the Hidden section's edge, no longer moves visible items to Hidden. Reported by @flwrenn in [#1976](https://github.com/thaw-app/Thaw/issues/1976).
- Double-clicking empty menu bar space while your hidden items are open now shows the Always Hidden ones instead of only closing the section.
- An item another app keeps shown through a `thaw://` link now hides when that app lets go of it.
- Thaw hides items again when an app such as Crisp leaves a fully transparent panel under the menu bar. By @xialu4820723.
- Capture Hidden Items replaces a picture that has a strip of the icon beside it at its left edge. If the strip is faint, hold Option for Retake All Pictures. Thaw kept the old picture either way. By @oenderg.
- Opening an item from the Thaw Bar no longer leaves that app's tooltip stuck on screen until you click the item again. By @mackid1993.
- An item whose app runs in two copies, such as one for its settings, opens from the Thaw Bar. By @mackid1993.
- With Native hiding, the pictures of an app's items that Thaw has not read lately, such as three of iStat Menus' readouts, stay in the Thaw Bar instead of dropping back to the app icon until the app publishes them again. By @mackid1993.
- With Native hiding, an item opened from the Thaw Bar opens what a click on the menu bar opens. Dropbox showed its menu instead of its window. By @mackid1993.
- The first time the Thaw Bar opens after launch, its icons no longer start out black on a dark menu bar. By @mackid1993.
- [OpenChamber](https://github.com/openchamber/openchamber) is no longer listed twice in Layout and the Thaw Bar after it shows a count of waiting approvals or errors. By @oenderg.
- Now Playing keeps its cover art in Settings › Layout and the Thaw Bar when the art has little color, instead of showing a solid square.
- Thaw recognizes when a second click closes a hidden item's menu even if a submenu disappeared just before the click. By @Matlockhole.
- Buttons in an expanded Live Activity work where they overlap the menu bar while Click shows hidden items. Reported by @avocadoattack in [#2032](https://github.com/thaw-app/Thaw/issues/2032).
- Show on hover and menu bar tooltips work when you control the Mac through Screen Sharing. Reported by @Yell0whead in [#2040](https://github.com/thaw-app/Thaw/issues/2040). By @gagan-baghel.
- When macOS stops answering a screen capture, Thaw waits before trying again and says so in Layout.
- Thaw pauses screenshots if one gets stuck, even if you close the panel that requested it. By @krxshp.
- With more than one display, the Thaw Bar opens under Thaw's icon instead of at the right edge when macOS reports the icon's place on another display. By @AliBilen123.
- The Thaw Bar opens under Thaw's icon right after you move the icon, instead of where it was before. By @AliBilen123.
- After a display change, the Swap Bar stays centred under the status items. By @krxshp.

#### Menu bar look and clicks

- Thaw's icon no longer stays in the Dock when you switch apps after hiding the front app's menus. Reported by @JtMotoX in [#2140](https://github.com/thaw-app/Thaw/issues/2140).
- The Edge glass effect sits behind application menu text on desktop Spaces. By @krxshp.
- On macOS 27.3, clicks on menus and status items no longer go missing when Thaw styles the menu bar. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- When you switch apps, the menu background follows the visible titles and Thaw no longer opens the previous app's menu. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- The menu background fits the visible icons as the overflow arrows open and close and privacy indicators come and go. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- The menu bar background stays visible while you Command-drag an icon. By @jon-hotaisle in [#1940](https://github.com/thaw-app/Thaw/pull/1940).
- With Screen Recording access, Thaw shows the icon when macOS leaves the drag image blank, even on repeated drags with Command held down. By @jon-hotaisle in [#1940](https://github.com/thaw-app/Thaw/pull/1940).
- Switching Spaces no longer briefly clears the menu bar appearance while repositioning its overlay. Reported by @ahydronous in [#2101](https://github.com/thaw-app/Thaw/issues/2101). By @krxshp.
- Menu bar item names no longer appear if the pointer leaves the item during the tooltip delay. Reported by @dgrenier in [#2115](https://github.com/thaw-app/Thaw/issues/2115). By @krxshp.
- The message under the menu bar no longer cuts off its last letters.
- On Macs with a notch, Thaw's handling of clicks on app menus and the overflow arrows no longer makes key presses, right clicks and other mouse buttons wait for Thaw.
- Switching to an app that is slow to answer no longer holds Thaw up while it measures that app's menus.
- In right-to-left languages, the arrow between menu names now points the right way.
- Dragging windows and selecting text no longer stutters while Thaw is busy. Reported by @LoneFireBlossom in [#2108](https://github.com/thaw-app/Thaw/issues/2108).

#### Layout

- Layout's list of known macOS 27 limitations says how to make the System & App Protection Override indicator hideable. Reported by @volcbs in [#1918](https://github.com/thaw-app/Thaw/issues/1918), added by @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).
- A hidden app no longer stays listed twice when its menu bar item gets a real name in place of a generic one, or only the capitals in its name change. Reported by @EncodeTS in [#1966](https://github.com/thaw-app/Thaw/issues/1966).
- Layout no longer offers to hide AV Controls, the camera and microphone indicator, which macOS keeps shown. Reported by @mapoftheisland in [#1965](https://github.com/thaw-app/Thaw/issues/1965).
- Settings › Layout no longer uses more and more memory the longer it stays open.
- Layout no longer shows an app as running after its last copy quits.
- Undo and Redo in Layout turn off after you apply a profile or reset all settings, when there is nothing left to undo. By @berkguneey.
- Checkboxes in Layout’s list respond again after a drag down them is interrupted, such as by a right-click. By @berkguneey.
- When Native hiding can't hide an app, Layout now names other programs listed for its Menu Bar switch. By @krxshp.
- A hidden app no longer shows twice in Layout after it updates.

#### Modules, alerts and Thaw's own items

- Siri can see the app you're using again while Thaw runs, instead of only Thaw. Reported by @Mudflapper in [#1434](https://github.com/thaw-app/Thaw/issues/1434).
- The microphone alert and Zen Mode no longer react when macOS listens for a moment as a notification sound plays. Reported by @philsnow in [#2116](https://github.com/thaw-app/Thaw/issues/2116).
- Module windows, such as Scripts and Triggers, no longer open on their own when Thaw restarts itself, as it can just after you log in.
- Reset Triggers no longer brings back old rules on the next launch if Thaw’s settings were unavailable during the reset. By @krxshp.
- Scripts now imports global scripts on a later launch if it couldn’t read Thaw’s settings the first time. By @krxshp.
- Scripts loads a newly added profile’s scripts before you edit them, so the first switch to that profile keeps your changes. By @krxshp.
- Triggers ignores duplicate replies when refreshing the list of menu bar items, so a late error can’t replace a successful result. By @krxshp.
- Triggers reports when Thaw does not answer a menu bar item refresh. You can retry without losing the last list. By @krxshp.
- Another app can no longer make Thaw skip your profile scripts by claiming the Scripts module is ready when it isn’t running.
- The icon-change trigger can show Thaw Time Machine when a backup starts while the icon is hidden. By @oops-ai.
- Back Up Now in Thaw's Time Machine icon starts a backup even when the last one is recent. Reported by @Yell0whead in [#2010](https://github.com/thaw-app/Thaw/issues/2010). By @gagan-baghel.
- Turning one of Thaw's own items, such as the Space indicator, off and on again before it has started can no longer crash Thaw later. By @mackid1993.
- The Sound item and its panel show the right icon for each AirPods model.
- The Sound panel no longer lists devices that macOS can't play sound through by default.
- The volume slider in the Sound panel no longer lags with Bluetooth headphones.
- The Sound, Wi-Fi and Bluetooth panels no longer show dark square edges behind their rounded corners.
- The Sound, Wi-Fi and Bluetooth panels follow the menu bar's light or dark look, like Apple's.
- Thaw's own items, such as Desktop and Sound, hide together with the other hidden items instead of just before them.

#### Settings and the rest

- Finding a setting in Settings search that another setting hides now opens that setting and says what to turn on.
- Going through the welcome screens again keeps your update choice.
- Closing Settings with VoiceOver, or another app that uses Accessibility, no longer quits Thaw. By @mackid1993.
- Thaw now says when it runs from outside the Applications folder, which can keep its icon off the menu bar. General, Layout and Troubleshooting name the cause and how to fix it. Reported by @davidcelis in [#1699](https://github.com/thaw-app/Thaw/issues/1699).
- Thaw no longer shows Control Center App List as allowed when macOS still refuses to read the file you chose, and no longer opens a second file window over the first. By @fkkonkr539.
- From macOS 27.3, asking for access opens System Settings and shows the steps to add Thaw there.
- Settings opens again when its process is shutting down or fails to start.
- Closing Settings always ends its process, which could stay open and keep its memory.
- Thaw's memory no longer grows as you show and hide items.
- `thawctl` rejects a second setting key or value so it can’t silently change the wrong setting. By @krxshp.
- `thawctl` rejects repeated `--display`, `--bundle` and `--item-id` flags so a second flag can’t silently redirect a command. By @krxshp.
- Moving a menu bar item through a `thaw://` link is confirmed sooner when the move is already done. By @Matlockhole.

### Thanks

- @mackid1993 made Native hiding keep your order on a full menu bar, added Edit and Done in Layout, rearranging in the Thaw Bar and Find Removed Apps, and fixed several crashes.
- @krxshp fixed tooltips, switching Spaces, Triggers, Scripts, screen captures and `thawctl`, and split large parts of the code into smaller ones that can be tested.
- @EncodeTS made hidden items open on a nearly full menu bar and across displays, and kept captured icons after a restart.
- @jon-hotaisle kept clicks and the menu background in step with the menus on macOS 27.3.
- @MattyB95 made folders work in Hidden and open from the Thaw Bar.
- @oenderg fixed stuck menu bars and old pictures, and kept OpenChamber as one item.
- @AliBilen123 made the Thaw Bar open under Thaw's icon.
- @Matlockhole, @gagan-baghel, @oops-ai, @berkguneey, @arcaartem, @fkkonkr539 and @xialu4820723 sent fixes for menus, Screen Sharing, Time Machine, Layout, clicks beside the notch, permissions and hiding again.
- @elior-esh fixed wide groups beside the notch and brought more tests under SwiftLint.
- @yatping and @kmshiii added previews for Settings pages.
- @pybash1 and @stephenturner improved Punkto.

Translated on [Crowdin](https://crowdin.com/project/thaw) by Loth Gabor into Hungarian, by Andrea Bruno (bruand81) into Italian, by Hideaki KAGAWA (ChadaStar) and Ryuichi Arafune into Japanese, by Sergio Suárez into Spanish, by shiQi (smile7pc) into Simplified and Traditional Chinese, by GY33 and Calvin Walker (aslindon) into Simplified Chinese, by miguel-del-Quebec and st-thomas-real into French, and by Roland Schütz and Chris-Toffi into German.

Thank you as well to everyone who tested the alphas, betas and release candidates and reported what went wrong.

## [3.1.0-rc.5] - 2027-01-02

**macOS 27 only · Build 147**

The fifth release candidate for 3.1.0, with nine fixes.

### Fixed

- Thaw's icon no longer stays in the Dock when you switch apps after hiding the front app's menus. Reported by @JtMotoX in [#2140](https://github.com/thaw-app/Thaw/issues/2140).
- When menu bar icons briefly lose their names during a reveal, Thaw can restore more names when nearby icons compete for the same position or macOS reports them out of order. By @krxshp.
- The Edge glass effect sits behind application menu text on desktop Spaces. By @krxshp.
- The Modules page now warns when Triggers can’t read its saved rules instead of listing rules that won’t run. By @krxshp.
- `thawctl` rejects repeated `--display`, `--bundle` and `--item-id` flags so a second flag can’t silently redirect a command. By @krxshp.
- Scripts loads a newly added profile’s scripts before you edit them, so the first switch to that profile keeps your changes. By @krxshp.
- Closing a section while Thaw puts your items back in order no longer leaves Thaw reading the menu bar. By @Matlockhole.
- Triggers reports when Thaw does not answer a menu bar item refresh. You can retry without losing the last list. By @krxshp.
- Thaw pauses screenshots if one gets stuck, even if you close the panel that requested it. By @krxshp.

### Thanks

Translated on [Crowdin](https://crowdin.com/project/thaw) by Andrea Bruno (bruand81) into Italian.

## [3.1.0-rc.4] - 2027-01-01

**macOS 27 only · Build 146**

Happy New Year! The fourth release candidate for 3.1.0 is the first Thaw release of 2027, with six fixes. Thank you to everyone who tested, reported bugs, translated and sent code in 2026.

### Changed

- The badge option in Settings › General is now called "Show notification badges from hidden apps on the Thaw icon", so it says where the badge appears. Suggested by benji and Mr. Peanutbutter on Discord.

### Fixed

- Siri can see the app you're using again while Thaw runs, instead of only Thaw. Reported by @Mudflapper in [#1434](https://github.com/thaw-app/Thaw/issues/1434).
- The microphone alert and Zen Mode no longer react when macOS listens for a moment as a notification sound plays. Reported by @philsnow in [#2116](https://github.com/thaw-app/Thaw/issues/2116).
- Module windows, such as Scripts and Triggers, no longer open on their own when Thaw restarts itself, as it can just after you log in.
- Menu bar item names no longer appear if the pointer leaves the item during the tooltip delay. Reported by @dgrenier in [#2115](https://github.com/thaw-app/Thaw/issues/2115). By @krxshp.
- Switching Spaces no longer briefly clears the menu bar appearance while repositioning its overlay. Reported by @ahydronous in [#2101](https://github.com/thaw-app/Thaw/issues/2101). By @krxshp.
- Moving a menu bar item through a `thaw://` link is confirmed sooner when the move is already done. By @Matlockhole.

### Thanks

Translated on [Crowdin](https://crowdin.com/project/thaw) by Hideaki KAGAWA (ChadaStar) and Ryuichi Arafune into Japanese, and by Calvin Walker (aslindon) into Simplified Chinese.

## [3.1.0-rc.3] - 2026-12-31

**macOS 27 only · Build 145**

The third release candidate for 3.1.0, with a Sound panel closer to Apple's and seventeen fixes.

### Changed

- Thaw's Sound panel is laid out like Apple's, shows the battery of your AirPods and their case, and opens AirPods settings.

### Fixed

- On a full menu bar with Native hiding, Thaw again measures how much room is missing correctly just after a Live Activity or the microphone indicator leaves.
- Reset Triggers no longer brings back old rules on the next launch if Thaw’s settings were unavailable during the reset.
- Scripts now imports global scripts on a later launch if it couldn’t read Thaw’s settings the first time.
- Concealed menu bar snapshots no longer override live on-screen icons when Thaw determines position weight order, preventing repeated left-to-right flips after a divider repair.
- Raycast's weather item keeps one place when the temperature changes, and temperatures already saved as separate items collapse back to that one item.
- After a menu bar restriction change, a parked item is tried again when its drop loses its anchors, is waiting on system item hiding, or fails once for another reason, instead of being left alone until the app relaunches.
- Triggers ignores duplicate replies when refreshing the list of menu bar items, so a late error can’t replace a successful result.
- The "New" tags in Settings are readable in light mode.
- Dragging windows and selecting text no longer stutters while Thaw is busy. Reported by @LoneFireBlossom in [#2108](https://github.com/thaw-app/Thaw/issues/2108).
- `thawctl` rejects a second setting key or value so it can’t silently change the wrong setting.
- The Sound item and its panel show the right icon for each AirPods model.
- The Sound panel no longer lists devices that macOS can't play sound through by default.
- The volume slider in the Sound panel no longer lags with Bluetooth headphones.
- The Sound, Wi-Fi and Bluetooth panels no longer show dark square edges behind their rounded corners.
- The Sound, Wi-Fi and Bluetooth panels follow the menu bar's light or dark look, like Apple's.
- Showing or hiding items no longer flashes a frosted shape over them.
- Thaw's own items, such as Desktop and Sound, hide together with the other hidden items instead of just before them.

## [3.1.0-rc.2] - 2026-12-30

**macOS 27 only · Build 144**

The second release candidate for 3.1.0, with six fixes and nothing new.

### Fixed

- When Native hiding can't hide an app, Layout now names other programs listed for its Menu Bar switch.
- With more than one display, the Thaw Bar opens under Thaw's icon instead of at the right edge when macOS reports the icon's place on another display.
- After a display change, the Swap Bar stays centred under the status items.
- The Thaw Bar opens under Thaw's icon right after you move the icon, instead of where it was before.
- A hidden app no longer shows twice in Layout after it updates.
- In right-to-left languages, the arrow between menu names now points the right way.

## [3.1.0-rc] - 2026-12-29

**macOS 27 only · Build 143**

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

- The Thaw Bar has two more arrangements: Split gives each group its own piece of the bar, and List shows each item's name in a row.
- The sidebar lists hidden apps with a Dock badge first, under Needs Attention, and a click opens them.
- What's New links to a page on the website that lists what Thaw can access.
- Scroll over the Sound item in the menu bar to change the volume, and middle-click it to mute. Turn it on in Visibility, under On scroll.
- A spacer can show your own text: choose Text as its mark in Settings › Layout › Spacers.
- The menu bar's look can show only while a window touches the menu bar, and stay clear otherwise. Turn on “Only when a window touches the menu bar” in Appearance, under Advanced.
- The Game Mode icon can be hidden with the Native hiding method. Requested by mrleblanc101 on Discord.
- An app you approved can show your hidden items in the Thaw Bar's place, such as Droppy in the notch. Turn on “Show hidden items in an approved app” in Thaw Bar settings, under All Displays.

### Changed

- The menu and sidebar you open from the Thaw icon use the same glass as Control Center, and their text turns light or dark with the menu bar.
- The sidebar's bar shows Thaw's name without the small app icon.
- Thaw checks for Dock badges and Mission Control less often while nothing changes, to use less CPU.
- In Simple Mode, the Layout page no longer explains how to drag icons.
- In Appearance, Round screen corners is under Advanced.
- New settings, and the pages they are on, have a New tag in Settings.

### Fixed

- Thaw recognizes when a second click closes a hidden item's menu even if a submenu disappeared just before the click. By @Matlockhole.
- Thaw no longer shows Control Center App List as allowed when macOS still refuses to read the file you chose, and no longer opens a second file window over the first. By @fkkonkr539.
- Thaw's memory no longer grows as you show and hide items.
- From macOS 27.3, asking for access opens System Settings and shows the steps to add Thaw there.
- Another app can no longer make Thaw skip your profile scripts by claiming the Scripts module is ready when it isn’t running.
- Items hidden because the menu bar was full come back after a Live Activity ends.
- Layout no longer shows an app as running after its last copy quits.
- Icons of an app that shows several, such as CodexBar, keep the order you drag them into. Reported by @fangerya in [#2045](https://github.com/thaw-app/Thaw/issues/2045).
- Buttons in an expanded Live Activity work where they overlap the menu bar while Click shows hidden items. Reported by @avocadoattack in [#2032](https://github.com/thaw-app/Thaw/issues/2032).
- Show on hover and menu bar tooltips work when you control the Mac through Screen Sharing. Reported by @Yell0whead in [#2040](https://github.com/thaw-app/Thaw/issues/2040). By @gagan-baghel.
- Settings opens again when its process is shutting down or fails to start.
- Closing Settings always ends its process, which could stay open and keep its memory.
- When the menu bar is full on a Mac with a notch, a new item no longer stays visible beside a group of new items that was moved out, which left a gap in the order. By @elior-esh.
- Black icons no longer disappear when another app shows Thaw's hidden items on a dark background.
- Clicking Edit in Layout no longer brings back items an app has stopped showing.
- Layout keeps Control Center and the Clock at the end of Visible when another item moves there.
- Changing displays no longer mixes up the order of visible items. By @EncodeTS.
- Undo and Redo in Layout turn off after you apply a profile or reset all settings, when there is nothing left to undo. By @berkguneey.
- Checkboxes in Layout’s list respond again after a drag down them is interrupted, such as by a right-click. By @berkguneey.
- When macOS stops answering a screen capture, Thaw waits before trying again and says so in Layout.
- LinearMouse stays in the section you put it in when the battery level it shows changes. Reported by @MeteorSkyOne in [#2059](https://github.com/thaw-app/Thaw/issues/2059).

### Thanks

Translated on [Crowdin](https://crowdin.com/project/thaw) by Sergio Suárez into Spanish, by Ryuichi Arafune into Japanese, by shiQi (smile7pc) into Simplified and Traditional Chinese, by GY33 into Simplified Chinese, by miguel-del-Quebec and st-thomas-real into French, and by Roland Schütz and Chris-Toffi into German.

## [3.1.0-beta.2] - 2026-12-26

**macOS 27 only · Build 142**

Happy holidays from the Thaw team! Thank you for testing the betas, reporting bugs, translating Thaw and sending fixes.

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

- The menu bar can keep your Hidden items in view on the left, after the front app’s menus. Turn it on in Layout, under Options.
- Troubleshooting has a Find Removed Apps tool. It lists the apps macOS still keeps in Control Center's menu bar app list after they were deleted and removes the ones you leave checked. Apps it could not check start unchecked. Apple's items and Thaw are never listed. Thaw backs up the list first, then restarts Control Center and the menu bar. By @mackid1993.
- With Native hiding, Layout has an Edit button. The bars stay as they are until you press it. While you edit, nothing is hidden or moved under the pointer and Layout does not warn that the menu bar is out of room, so you can drag freely; Done saves the order and, when “Move items that don’t fit into Hidden” is on, moves what does not fit into the Thaw Bar. By @mackid1993.
- In Layout, Forget Item removes an item its app no longer has, and Undo brings it back. By @mackid1993.
- You can rearrange the items inside a group in Layout by dragging one over the others, with Shift-Option-Left Arrow and Shift-Option-Right Arrow, or from VoiceOver's actions menu. Dragging an item out of its group still moves the whole group. By @mackid1993.
- With Native hiding, right-click an item or group while editing Layout, or Option-right-click it in the Thaw Bar, and choose Hide When There’s No Room to have that app leave first when the menu bar is full. It needs “Move items that don’t fit into Hidden” to be on. It is not listed in the Thaw Bar while it is gone, and comes back when there is room. By @mackid1993.
- Hovering an item in the Thaw Bar or on Layout's bars names which of its app's items it is, such as iStat Menus: CPU, from the tooltip the app set on it. A name you gave the item still wins. By @mackid1993.
- You can rearrange items in the Thaw Bar by Command-dragging them, as on the menu bar. A Command-click still opens the item. In a bar opened with a shortcut, Option or Command-Option with an arrow key moves the highlighted item, and VoiceOver has the moves in its actions menu. By @mackid1993.
- With Native hiding on macOS 27, hidden items that keep changing, such as iStat Menus' readouts, stay up to date in the Thaw Bar and its folders, refreshed when it opens and about once a minute while it stays open. By @mackid1993.

### Changed

- On macOS 27.4 and later, Settings › Layout › Options no longer shows Hiding method, since Native is the only one there, and its options are in fewer groups.
- In Simple Mode, Settings runs in its own process, as it already did with Simple Mode off, so closing it frees its memory. Layout still runs in Thaw itself.
- Thaw uses less processor time while the menu bar is idle and while the Thaw Bar is open.
- An app that shows Thaw's hidden items can now fetch only the pictures that changed, so Thaw does less work each time one does.

### Fixed

- Switching to an app that is slow to answer no longer holds Thaw up while it measures that app's menus.
- Thaw hides items again when an app such as Crisp leaves a fully transparent panel under the menu bar. By @xialu4820723.
- The icon-change trigger can show Thaw Time Machine when a backup starts while the icon is hidden. By @oops-ai.
- Back Up Now in Thaw's Time Machine icon starts a backup even when the last one is recent. Reported by @Yell0whead in [#2010](https://github.com/thaw-app/Thaw/issues/2010). By @gagan-baghel.
- Thaw waits to move visible items back into place when the Hidden divider is on the wrong side of Thaw’s icon on the same display. By @oops-ai.
- Closing Settings with VoiceOver, or another app that uses Accessibility, no longer quits Thaw. By @mackid1993.
- Thaw no longer lets go of a hidden app it still watches for a badge, which could crash it some time after that app quit or restarted. By @mackid1993.
- Turning one of Thaw's own items, such as the Space indicator, off and on again before it has started can no longer crash Thaw later. By @mackid1993.
- Capture Hidden Items replaces a picture that has a strip of the icon beside it at its left edge. If the strip is faint, hold Option for Retake All Pictures. Thaw kept the old picture either way. By @oenderg.
- Opening an item from the Thaw Bar no longer leaves that app's tooltip stuck on screen until you click the item again. By @mackid1993.
- An item whose app runs in two copies, such as one for its settings, opens from the Thaw Bar. By @mackid1993.
- Live Activities and recording indicators no longer appear in Layout or in the saved order. They still take room on the menu bar, so Thaw hides other items to make space for them. By @mackid1993.
- With Native hiding, the order you set in Layout is no longer replaced by the menu bar's own order when macOS does not take it, so a group such as iStat Menus keeps the order you gave it. A Command-drag on the menu bar still sets the order, and macOS moving items around later no longer replaces it. By @mackid1993.
- With Native hiding, a group of items, from one app or one you made, keeps its order when the menu bar is full and it moves to the Thaw Bar, and when it comes back. The Thaw Bar and Layout list it in that order, and a new order you give it there holds on the menu bar. By @mackid1993.
- With Native hiding, Thaw remembers how wide each hidden item is across a relaunch, so it no longer brings back an item that has no room on a full menu bar. By @mackid1993.
- With Native hiding, items no longer flip between the menu bar and the Thaw Bar every few seconds while a Live Activity such as a timer is showing. By @mackid1993.
- With Native hiding, macOS's overflow arrow no longer stays up after Thaw starts on a full menu bar. By @mackid1993.
- With Native hiding, an app with several menu bar items now moves to the Thaw Bar whole when the menu bar is full, even when macOS has already folded some of its items behind its overflow arrow. By @mackid1993.
- With Native hiding, when the menu bar is full, Thaw hides enough items that macOS no longer folds one behind its overflow arrow. By @mackid1993.
- On macOS 27, when macOS's overflow arrow stays up, Thaw reads the menu bar again within seconds and makes room, instead of waiting for something else to change. By @mackid1993.
- With Native hiding, an app that comes back from the Thaw Bar when the menu bar has room again, as after you end a timer, takes the places you gave it in Layout. Its items could come back out of order and on both sides of Thaw's icon. By @mackid1993.
- On macOS 27, items moved to the Thaw Bar because the menu bar was full come back on their own once there is room again, instead of staying there until the display changes. Thaw measures the free room on the menu bar first, so they no longer come back while it is still full and bring macOS's overflow arrow back. By @mackid1993.
- With Native hiding, opening an app with several menu bar items from the Thaw Bar again right after closing it no longer brings back macOS's overflow arrow. By @mackid1993.
- With Native hiding, the pictures of an app's items that Thaw has not read lately, such as three of iStat Menus' readouts, stay in the Thaw Bar instead of dropping back to the app icon until the app publishes them again. By @mackid1993.
- With Native hiding on macOS 27, an app that does not fit keeps its own pictures in Layout and the Thaw Bar instead of its app icon. Thaw keeps the app on the menu bar until it has a picture of each of its items, then moves it to the Thaw Bar, and keeps those pictures across relaunches and updates. By @mackid1993.
- With Native hiding, the Thaw Bar lists every item of an app that does not fit on the menu bar, in the order you saved, instead of only the items Thaw last read, in their old places. By @mackid1993.
- Layout lists every item you placed whose app is running, including items macOS folded behind its overflow arrow and stopped reporting, Apple's among them while macOS's overflow arrow is up. They show their last picture or their app's icon and can be dragged like any other, and the order you give them holds when they come back to the menu bar. By @mackid1993.
- With Native hiding, an item that Thaw once read twice while its app was being shown no longer stays in the Thaw Bar and Layout as a second copy. By @mackid1993.
- With Native hiding, an app you keep in Visible that did not fit now comes out left of Thaw's icon when you open it from the Thaw Bar, a group whole, like any hidden item. It takes the place you gave it again once there is room for it. By @mackid1993.
- With Native hiding, an item opened from the Thaw Bar opens what a click on the menu bar opens. Dropbox showed its menu instead of its window. By @mackid1993.
- The first time the Thaw Bar opens after launch, its icons no longer start out black on a dark menu bar. By @mackid1993.
- [OpenChamber](https://github.com/openchamber/openchamber) is no longer listed twice in Layout and the Thaw Bar after it shows a count of waiting approvals or errors. By @oenderg.
- Now Playing keeps its cover art in Settings › Layout and the Thaw Bar when the art has little color, instead of showing a solid square.
- Settings › Layout no longer uses more and more memory the longer it stays open.
- Thaw now says when it runs from outside the Applications folder, which can keep its icon off the menu bar. General, Layout and Troubleshooting name the cause and how to fix it. Reported by @davidcelis in [#1699](https://github.com/thaw-app/Thaw/issues/1699).

## [3.1.0-beta.1] - 2026-12-23

**macOS 27 only · Build 141**

Includes everything in 3.0.2.

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

- Layout has Capture hidden items automatically, which takes the pictures your hidden items are missing while you're away from your Mac. Suggested by @jgordon00 in [#1890](https://github.com/orgs/thaw-app/discussions/1890).
- Settings › General has icon packs: add a folder or images once, then pick them wherever you choose an icon for the menu bar.
- A group shown as a folder can be kept in Hidden: drag its icon to the place you want in Hidden in Settings › Layout. Click it in the Thaw Bar and its items open underneath, while the Thaw Bar stays open. Until then they wait in Always Hidden, if you use that section. The folder shows the badges of the apps in it as one. On a Mac with a display where Hidden opens in the menu bar, the folder keeps its menu bar icon too. Suggested by @MattyB95 in [#1960](https://github.com/orgs/thaw-app/discussions/1960).
- Profiles remember which groups are folders, how they look and whether they are in Hidden.
- Turning a folder on or off in the Groups tab can be undone.
- With the Split menu bar shape, a supported window manager's workspace bar that sits in the menu bar gets its own pill when there is room for one.
- The Thaw Bar can open in the menu bar itself, in place of the front app's menus: choose In the menu bar, on the left as its Location.
- The Thaw Bar can show each item's name below its icon, set for each display with Show names below icons in Settings › Thaw Bar. Suggested by @Ofenbank in [#1973](https://github.com/thaw-app/Thaw/issues/1973).
- Removing a spacer or ungrouping a group on the Layout page offers Undo for a few seconds.
- Shortcuts has actions to set Zen Mode on or off, search menu bar items, toggle the Thaw Bar and get the active profile.

### Changed

- While you record a shortcut, the keys you hold show as key caps.
- Showing and hiding items in quick succession changes the message under the menu bar in place.
- The highlight in the Thaw Bar slides from icon to icon.
- Icons you drag on the Layout page cast a shadow while you hold them.
- Capture Hidden Items shows a check when it's done.
- Switching tabs on the Layout page brings the new tab in from its side.
- Simple Mode explains dragging icons between the sections on its Layout page, and says what clicking the Thaw icon does with your settings.
- The welcome screens offer the same update choices as Settings: Off, Check only, or Check and download.
- The line under the Layout page's bars is shorter, with the rest behind an info button, and Capture Hidden Items stands out when pictures are missing.
- Settings › Thaw Bar picks the display from the same picture as Displays, and When opened by a shortcut is now under All Displays.
- Settings › Privacy has a button that opens the website page on what Thaw can access.
- Settings › Profiles names the selected profile in each section, and keeps replacing a profile apart from applying it.

### Fixed

- Fixed clicking hidden items from the Thaw Bar on a notched display with multiple Spaces or an external monitor failing to expand native overflow and open the item's menu on macOS 27.3.
- Fixed items dragged back to Visible returning to Hidden after a wide menu bar item fails to fit beside the notch on macOS 27. By @EncodeTS in [#1944](https://github.com/thaw-app/Thaw/pull/1944).
- Importing settings from another Mac no longer replaces what Thaw recorded on this Mac to put the Live Activities settings back after hiding the System & App Protection Override indicator.
- Settings export no longer saves a file that import refuses for holding more than 100 profiles or being larger than 32 MB, and import leaves out a profile that is listed without its file.
- Settings export says so when one of your profiles is damaged, instead of saving a file that can't be imported.
- If you had zoomed Thaw in or out, updating now picks the closest text size instead of going back to the default.
- Turning on the switch that hides the System & App Protection Override indicator no longer moves the indicator when Thaw couldn't save your choice.
- Clicking the Apple menu as the Thaw Bar opens or closes no longer leaves you unable to type in other apps or on the lock screen. Reported by @ilazycat in [#1972](https://github.com/thaw-app/Thaw/issues/1972).
- Hidden menu bar items now keep their captured icons more reliably after restarting Thaw. By @EncodeTS in [#1967](https://github.com/thaw-app/Thaw/pull/1967).
- The message under the menu bar no longer cuts off its last letters.
- Thaw no longer stops responding for a few seconds when another app asks it for its item pictures.
- Finding a setting in Settings search that another setting hides now opens that setting and says what to turn on.
- Going through the welcome screens again keeps your update choice.
- Moving through the Thaw Bar with the arrow keys keeps the highlighted item in view, and up and down stay in the same column of a grid.
- On Macs with a notch, Thaw's handling of clicks on app menus and the overflow arrows no longer makes key presses, right clicks and other mouse buttons wait for Thaw.
- Hidden menu bar items of programs that aren't packaged as an app no longer go missing after you restart the program or Thaw.
- Thaw's Sound, Wi-Fi and Bluetooth panels no longer have a black outline.
- Opening a hidden item while macOS is slow to show it no longer leaves the menu bar stuck over full-screen apps.
- ⌘-dragging Thaw's icon to the left, past the Hidden section's edge, no longer moves visible items to Hidden. Reported by @flwrenn in [#1976](https://github.com/thaw-app/Thaw/issues/1976).
- Double-clicking empty menu bar space while your hidden items are open now shows the Always Hidden ones instead of only closing the section.
- A hidden app no longer stays listed twice when its menu bar item gets a real name in place of a generic one, or only the capitals in its name change. Reported by @EncodeTS in [#1966](https://github.com/thaw-app/Thaw/issues/1966).
- Layout no longer offers to hide AV Controls, the camera and microphone indicator, which macOS keeps shown. Reported by @mapoftheisland in [#1965](https://github.com/thaw-app/Thaw/issues/1965).
- An app and the helper app inside it, which macOS can only hide together, now move, show and hide together, so neither icon goes missing. Reported by @mrtomatwo in [#1971](https://github.com/thaw-app/Thaw/issues/1971).
- An item another app keeps shown through a `thaw://` link now hides when that app lets go of it.

### Thanks

- @MattyB95 made folders work in Hidden and open from the Thaw Bar ([#1961](https://github.com/thaw-app/Thaw/pull/1961)).
- @EncodeTS made hidden items open across Spaces and displays ([#1949](https://github.com/thaw-app/Thaw/pull/1949)), kept items you drag to Visible from going back to Hidden beside the notch ([#1944](https://github.com/thaw-app/Thaw/pull/1944)) and kept captured icons after a restart ([#1967](https://github.com/thaw-app/Thaw/pull/1967)).
- @arcaartem kept key presses and other clicks from waiting for Thaw on Macs with a notch ([#1983](https://github.com/thaw-app/Thaw/pull/1983)).
- @oenderg kept the menu bar from getting stuck over full-screen apps ([#1988](https://github.com/thaw-app/Thaw/pull/1988)).

## [3.0.2] - 2026-12-23

**macOS 27 only · Build 136**

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

- Layout's sections show how many items they hold and accept drops on their name, and an empty section says what dropping there does.
- Layout's Visible section shows roughly how many more items fit in the menu bar, including the one you're dragging there, or that some don't fit.
- Clicking an item in Layout's bars opens its details with Visible, Hidden and Always Hidden at the top and, outside Simple Mode, its shortcut, and says why when macOS keeps the item where it is.
- With several items selected in Settings › Layout, a toolbar under the sections says how many and shows, hides, groups or deselects them all at once.

### Changed

- Settings › Layout shows its sections on one surface, and a long section wraps onto more rows instead of scrolling sideways.
- Every Layout drag taps the trackpad the same way, with a different tap where a drop can't go.
- Profiles shows the selected profile's menu bar over your desktop picture, or its colors where Thaw can't read it, with the items now on the bar at their real size and the sections named under them.
- The Privacy page shows its switches first: network access, then apps that change settings.
- In Settings › Profiles, Apply is now Apply to Menu Bar, and Update with Current Setup is Update from Menu Bar.
- A profile's right-click and ⋯ menus have Update from Menu Bar. Suggested by @nukesean in [#1624](https://github.com/thaw-app/Thaw/discussions/1624).
- The Displays page lists saved displays that aren't connected in a Disconnected Displays menu beside Identify, instead of the "Not connected" picker.
- Pressing Return in menu bar search when nothing matches shakes the panel and outlines the field in red.

### Fixed

- With the Split menu bar shape, you can move menu bar items by ⌘-dragging them again. Thaw stops reading the bar while you hold ⌘, and the shape catches up when you let go. Reported by @arcaartem in [#1964](https://github.com/thaw-app/Thaw/issues/1964).
- Settings › Visibility shows Hide after for "When I click elsewhere" and "When I switch apps" too, since both wait that long before hiding your items. Reported by @aliafshany in [#1049](https://github.com/thaw-app/Thaw/issues/1049).
- Clicking a hidden item again to close its menu no longer counts as a click that opened nothing. By @Matlockhole in [#1970](https://github.com/thaw-app/Thaw/pull/1970).
- With Thaw's icon turned off, Thaw hides items again after you show them. Reported by @OniNemesis in [#1916](https://github.com/thaw-app/Thaw/issues/1916).
- When Thaw can't read an app's menu bar item after the app restarts, the Thaw Bar no longer gets an extra copy of its icon. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- Thaw no longer crashes now and then when another app comes to the front, for example to take a screenshot.
- After a display is disconnected, as when a MacBook's lid is closed, the closed Thaw Bar no longer keeps asking macOS about it, which could make the Mac lag while an app is in full screen. Reported by @HarryWang29 in [#1950](https://github.com/thaw-app/Thaw/issues/1950).
- A menu bar shape drawn around the icons no longer falls behind the bar when the leftmost icon's app is slow to answer.
- When Thaw can't read its list of profiles, it leaves the list and the profile shortcuts as they are instead of removing the shortcuts and replacing the list.
- After you undo saving a layout into the active profile, new menu bar items are placed by the layout you went back to.
- Turning off Accessibility for Thaw while it is running no longer blocks your keyboard and mouse. Reported by @arcaartem in [#1930](https://github.com/thaw-app/Thaw/issues/1930).
- When another app asks Thaw about your menu bar items, Thaw's answer no longer brings that app to the front, which could leave extra copies of its icon in the Dock.
- Shaped solid menu bar tints stay visible when switching apps in dark mode with the system menu bar background off, where macOS supports it. Dark patches near status icons no longer interrupt the tint. Reported by @jon-hotaisle in [#1061](https://github.com/thaw-app/Thaw/issues/1061), who fixed it in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Split menu bar tint fits its menus and icons more evenly. On displays without a notch, the tint follows icons as they move after a menu bar click. On notched displays, the right pill lines up with the revealed icon’s slot when available, and otherwise fits around the icon itself. Icons that spill to the left of the notch get their own tint, even with a Glass menu bar background. The tint keeps its right margin even when macOS omits system icons from the list. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Split menu bar tint follows the macOS screen-sharing indicator. It tracks the moving icons around the indicator, even close to the notch, and closes the gap when it goes away. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Thaw keeps the tint aligned with macOS’s double chevrons as icons move. Once Thaw has located the chevrons, it can route clicks that macOS sends to the active app. If it briefly loses track of the control, it tries once more and hands the click back to macOS if the chevrons are still in place. Pausing Thaw mid-click no longer drops the click. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Inline reveals can use the macOS overflow chevrons on notched displays. Thaw Bar still opens when the menu bar does not have enough room on either side. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Status icons respond more reliably after you reveal hidden items by clicking blank space to the left of the notch. If Thaw can’t protect the second click from hitting a newly revealed icon, it no longer treats that click as a request to show always-hidden items. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Menu titles on the left of a notched display respond when macOS sends the click to the wrong place. Clicking a title’s edges no longer triggers Thaw’s blank-space gesture. If you drag away or switch apps before releasing, Thaw returns the gesture to the original app. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Menu bar items no longer change places after the menu bar runs out of room while you switch Spaces. Thaw could save the order of the items macOS had folded behind its overflow arrow, then rearrange the menu bar to match. By @Omoeba in [#1886](https://github.com/thaw-app/Thaw/pull/1886).
- Menu bar items no longer change places while the Mac is locked. Thaw could move an app's item on the lock screen, where it can't see the clock, battery or Wi-Fi, and shift other items past them. By @Omoeba in [#1886](https://github.com/thaw-app/Thaw/pull/1886).
- Search and item shortcuts now open items shown in the menu bar whose apps ignore Thaw's quiet press, such as BetterDisplay. When pressing an item opens nothing, Thaw clicks it, and remembers which apps need the click. By @oenderg in [#1889](https://github.com/thaw-app/Thaw/pull/1889).
- Layout no longer flashes a warning while the menu bar is full for a moment.
- Layout no longer says Focus is hidden when the Native hiding method leaves it in the menu bar.
- From macOS 27.3, the permissions window names System & App Protection Override and walks you through macOS's warning, instead of pointing to Accessibility. Reported by @MilesTEG1 in [#1882](https://github.com/thaw-app/Thaw/issues/1882).
- From macOS 27.3, Thaw asks again when it was allowed to control only some apps, and says which switch gives it the whole menu bar.
- Turning off "Open items the notch pushes out in the Thaw Bar" now keeps the Thaw Bar closed when items don't fit beside the notch, and Settings says when it still opens. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- Bug reports no longer say Native hiding is chosen but not running while it runs. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- Undoing Create Profile makes the earlier profile active again instead of leaving no profile active.
- Layout's sort buttons no longer stay black on a dark menu bar.
- Settings search now says where to find Show Welcome Screens Again: the … menu on the About page.
- A menu bar shape with a glass tint no longer shows a dark triangle at its ends next to the screen's edges.
- Search no longer highlights what's under a pointer you haven't moved while you type or use the arrow keys.
- Thaw hides apps again on macOS 27.4, which no longer allows the Full hiding method: Thaw uses Native there, and Full will be removed in a later version. Reported by @gregmichael in [#1888](https://github.com/thaw-app/Thaw/issues/1888).
- Thaw can hide the System & App Protection Override indicator with Native hiding.
- An app that quits when Thaw presses its menu bar item, such as PixelSnap 2, gets a real click from then on. Reported by @QuietTail in [#1877](https://github.com/thaw-app/Thaw/issues/1877).
- What's New's Beta and Alpha tabs also list the stable releases those channels get, and About says when Thaw stays on a beta or alpha until the channel you picked has a newer version. Reported by @drtaru in [#1908](https://github.com/thaw-app/Thaw/issues/1908).

### Thanks

- @jon-hotaisle kept shaped solid tints visible in dark mode, fitted the split tint to menus, icons, the screen-sharing indicator and the overflow chevrons, and made clicks beside the notch more reliable ([#1801](https://github.com/thaw-app/Thaw/pull/1801)).
- @Omoeba kept the menu bar's order after it runs out of room and while the Mac is locked ([#1886](https://github.com/thaw-app/Thaw/pull/1886)).
- @oenderg made search and item shortcuts click shown items whose press opens nothing ([#1889](https://github.com/thaw-app/Thaw/pull/1889)).
- @arcaartem made ⌘-dragging work with the Split shape ([#1978](https://github.com/thaw-app/Thaw/pull/1978)), made Punkto check its access to the clock again when a permission changes ([#1963](https://github.com/thaw-app/Thaw/pull/1963)) and moved the event tap's location type into its own file ([#1951](https://github.com/thaw-app/Thaw/pull/1951)).
- @Matlockhole made Thaw recognize a second click that closes a menu ([#1970](https://github.com/thaw-app/Thaw/pull/1970)).
- @elior-esh brought ThawAX, ThawLayout and PunktoEngine's own files under SwiftLint and split the layout solver by planner ([#1906](https://github.com/thaw-app/Thaw/pull/1906), [#1907](https://github.com/thaw-app/Thaw/pull/1907)).
- @yatping moved Punkto's decisions out of its app delegate ([#1939](https://github.com/thaw-app/Thaw/pull/1939)), corrected its comments and documented `UseOrderEngine` ([#1928](https://github.com/thaw-app/Thaw/pull/1928)), cleaned up the SonarQube settings ([#1911](https://github.com/thaw-app/Thaw/pull/1911)), tested the Thaw Bar preview's open buttons ([#1883](https://github.com/thaw-app/Thaw/pull/1883)) and passed the Thaw Bar controls one bindings value ([#1893](https://github.com/thaw-app/Thaw/pull/1893)).
- @rodrigomcps added Thaw's and the permissions' state to Punkto's Copy Details ([#1933](https://github.com/thaw-app/Thaw/pull/1933)).
- @AeroCrafter shared Punkto's position reads and reused its owner map on restore ([#1894](https://github.com/thaw-app/Thaw/pull/1894)).

Translated on [Crowdin](https://crowdin.com/project/thaw) by shiQi (smile7pc) into French, Czech, and Simplified and Traditional Chinese, by ChartFreak and gerstemann into German, by Corentin Cras-Méneur, DaSNyB and Dahu-l-Arthropode into French, by Ryuichi Arafune, Takeshi Nishimura and Yoshizaki Subaru into Japanese, by Max Zhang into Simplified Chinese, by 謝昀捷 into Traditional Chinese, by Adam Konopka into Polish, by Adrao Apxan into Indonesian, by Gabriel Ečegi into Czech, by abelman into Russian, by Alexandre Martins into Brazilian Portuguese, and by Luca Tronchin into Italian.

## [3.1.0-alpha.1] - 2026-12-20

**macOS 27 only · Build 140**

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

#### Simple Mode

- Simple Mode brings back classic Thaw: hiding, Layout, Appearance, the Thaw Bar and shortcuts in the full window's sidebar, with fewer pages and options.
- All Settings in the toolbar leaves Simple Mode for every page and option, including profiles, scripts, triggers, widgets and modules.
- If you only want to hide menu bar items, [Punkto](https://www.getthaw.app/punkto) is Thaw at its smallest. It replaces Reduced mode and the one-page Simple Mode of earlier versions. Reduced mode is deprecated and goes in a later release; Try Punkto… in its menu opens Punkto's page.

#### Right-click pane

- Right-clicking Thaw's icon can open a pane with your menu bar's apps by section, as a list or as icons. Click an app or press Return to open its item, or drag apps between sections or into a new order.
- The pane can open as a sidebar down the edge of the screen, and a pin keeps it open while you work in other apps.
- Type in the pane to filter its apps by name, including names you gave items. The sidebar has a search field, and Return opens the app you found.
- Undo or ⌘Z takes back a move in the pane.
- In the sidebar, select several apps to show or hide them all at once or move them to Always Hidden.
- In the sidebar, click a section's header to fold it. While you drag, it opens folded sections, lights up the ones the apps can go to and makes room where they'll land.
- The sidebar shows your active profile with a menu to switch profiles, and has switches to swap shown and hidden items and to turn Zen Mode on and off.
- Right-click in Settings › General chooses whether a right click on Thaw's icon opens its menu or the pane. If you're updating, it keeps opening the menu until you choose the pane.

#### Your own menu bar items

- Settings › Layout › Your Items adds up to four menu bar items of your own. Each opens an app, a file or folder, a link or a Shortcut, or shows a menu of them.
- An item that opens an app can show that app's Dock badge, such as unread mail.

#### Menu bar

- When a hidden app has a badge on its Dock icon, such as unread messages, a dot appears on Thaw's icon, and the Thaw Bar and the pane show the badge on that app's items.
- Thaw's icon animates when you show or hide items.
- The menu bar look can add a beam of light that circles the Thaw Bar and the search field while they're open, and runs along the menu bar while hidden items show.
- The Thaw Bar's Item size goes up to 200%, for large displays. Suggested by @Ofenbank in [#1887](https://github.com/thaw-app/Thaw/issues/1887).
- A group folder's icon can be one of Thaw's icons or an image you pick, and a picked image can follow the menu bar's light or dark look. Suggested by @p3P4 in [#1880](https://github.com/thaw-app/Thaw/issues/1880).
- In Settings › Layout › Spacers, a spacer can show a line, dot, slash, star, diamond or heart instead of an empty gap, in its own color or the menu bar's.
- The Time Machine replacement shows your latest backup at the top of its menu.
- Layout has a switch that hides the System & App Protection Override indicator. It needs access to one file you pick, or Full Disk Access. By @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).

#### Search

- Right-click a search result for its actions, including Rename…, and to see the section it's in. Search also finds an item you renamed by its old name.
- ⌘Z in search takes back the moves you made since it opened.
- Settings search finds settings by words in your language once they're translated, and offers to turn on a module that's off when it finds one of its features.

#### Settings

- Settings › Troubleshooting can export your settings and profiles to a file and import them on this Mac or another. Suggested by @AuthorProxy in [#1590](https://github.com/thaw-app/Thaw/issues/1590).
- Settings › Troubleshooting starts from what you see, such as a missing icon, checks the likely causes and offers the fix that fits.
- Settings › Shortcuts filters by name, by keys such as ⌥S or “option s”, or by whether a shortcut is assigned, and marks two shortcuts that use the same keys.
- A line under a shortcut says when macOS refused its keys or something else uses them, such as another Thaw shortcut, macOS or Copy. Use Only Here takes the keys from the other Thaw shortcut.
- Settings › Profiles says which profile is active and why, such as your Focus or this Space, and lists the rules that apply where the menu bar is now.
- Settings › Visibility and the pane say why Zen Mode is on, such as a shared screen or the camera, and Turn Off for Now keeps it off until that ends.
- Settings › Displays sums up what each display does, copies one display's settings to another and compares two displays.
- Settings › Appearance says which look you're editing, undoes changes and copies Light Mode's look to Dark Mode.
- Settings › Modules lists what Thaw does on its own, such as applying a profile when a display becomes active, and what it did recently.

### Changed

- Text size in Settings › General, from Small to Extra Large, replaces the app zoom, and every Thaw window follows it.
- Settings › General lists what a click, double-click, Option-click and right-click on Thaw's icon do in one place, beside an icon you can try them on.
- The Thaw Bar and search ease in from where they open, the notch details grow from the notch, and each closes back the way it came.
- New installs hide with Native on every macOS 27 version. If you're updating, Thaw keeps the hiding method you had.
- Settings shows fewer warnings.

### Fixed

- The Thaw Bar page says when Thaw opened the Thaw Bar because hidden items didn't fit, instead of calling it off. Visibility shows where hidden items appear as two pictures. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- When Thaw can't read an app's menu bar item after the app restarts, the Thaw Bar no longer gets an extra copy of its icon. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- With Thaw's icon turned off, Thaw hides items again after you show them. Reported by @OniNemesis in [#1916](https://github.com/thaw-app/Thaw/issues/1916).
- With Native hiding, clicking a hidden item in the Thaw Bar opens its menu on a nearly full menu bar, including when macOS puts the item behind its overflow arrow. By @EncodeTS in [#1920](https://github.com/thaw-app/Thaw/pull/1920).
- Fixed running menu bar items folded behind macOS's native overflow arrow disappearing from Layout on macOS 27. By @EncodeTS in [#1927](https://github.com/thaw-app/Thaw/pull/1927).
- Thaw no longer crashes now and then when another app comes to the front, for example to take a screenshot.
- With Native hiding, an app you show appears on its section's side of Thaw's icon, from the Thaw Bar too. By @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).
- With Native hiding, moving an item to Hidden or Always Hidden in Layout no longer moves other sections' icons or Thaw's own. By @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).
- Layout's list of known macOS 27 limitations says how to make the System & App Protection Override indicator hideable. Reported by @volcbs in [#1918](https://github.com/thaw-app/Thaw/issues/1918), added by @mackid1993 in [#1929](https://github.com/thaw-app/Thaw/pull/1929).
- On macOS 27.3, clicks on menus and status items no longer go missing when Thaw styles the menu bar. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- When you switch apps, the menu background follows the visible titles and Thaw no longer opens the previous app's menu. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- The menu background fits the visible icons as the overflow arrows open and close and privacy indicators come and go. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- Clicking an icon revealed by the menu bar's overflow arrows no longer opens the Thaw Bar on top of the icon's menu. By @jon-hotaisle in [#1931](https://github.com/thaw-app/Thaw/pull/1931).
- The menu bar background stays visible while you Command-drag an icon. By @jon-hotaisle in [#1940](https://github.com/thaw-app/Thaw/pull/1940).
- With Screen Recording access, Thaw shows the icon when macOS leaves the drag image blank, even on repeated drags with Command held down. By @jon-hotaisle in [#1940](https://github.com/thaw-app/Thaw/pull/1940).

### Thanks

- @EncodeTS made hidden items open from the Thaw Bar on a nearly full menu bar ([#1920](https://github.com/thaw-app/Thaw/pull/1920)) and kept items folded behind the overflow arrow in Layout ([#1927](https://github.com/thaw-app/Thaw/pull/1927)).
- @mackid1993 made Native hiding keep each app on its section's side of Thaw's icon and added the switch for the Protection Override indicator ([#1929](https://github.com/thaw-app/Thaw/pull/1929)).
- @jon-hotaisle kept clicks and the menu background in step with the visible menus on macOS 27.3 ([#1931](https://github.com/thaw-app/Thaw/pull/1931)) and kept the icon and background visible during a Command-drag ([#1940](https://github.com/thaw-app/Thaw/pull/1940)).

## [3.0.2-rc] - 2026-12-21

**macOS 27 only · Build 135**

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### Fixed

- With Thaw's icon turned off, Thaw hides items again after you show them. Reported by @OniNemesis in [#1916](https://github.com/thaw-app/Thaw/issues/1916).
- When Thaw can't read an app's menu bar item after the app restarts, the Thaw Bar no longer gets an extra copy of its icon. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- Thaw no longer crashes now and then when another app comes to the front, for example to take a screenshot.
- After a display is disconnected, as when a MacBook's lid is closed, the closed Thaw Bar no longer keeps asking macOS about it, which could make the Mac lag while an app is in full screen. Reported by @HarryWang29 in [#1950](https://github.com/thaw-app/Thaw/issues/1950).
- A menu bar shape drawn around the icons no longer falls behind the bar when the leftmost icon's app is slow to answer.
- When Thaw can't read its list of profiles, it leaves the list and the profile shortcuts as they are instead of removing the shortcuts and replacing the list.
- After you undo saving a layout into the active profile, new menu bar items are placed by the layout you went back to.
- Turning off Accessibility for Thaw while it is running no longer blocks your keyboard and mouse. Reported by @arcaartem in [#1930](https://github.com/thaw-app/Thaw/issues/1930).
- When another app asks Thaw about your menu bar items, Thaw's answer no longer brings that app to the front, which could leave extra copies of its icon in the Dock.

### Thanks

- @elior-esh brought ThawAX, ThawLayout and PunktoEngine's own files under SwiftLint and split the layout solver by planner ([#1906](https://github.com/thaw-app/Thaw/pull/1906), [#1907](https://github.com/thaw-app/Thaw/pull/1907)).
- @yatping moved Punkto's decisions out of its app delegate ([#1939](https://github.com/thaw-app/Thaw/pull/1939)), corrected its comments and documented `UseOrderEngine` ([#1928](https://github.com/thaw-app/Thaw/pull/1928)), and cleaned up the SonarQube settings ([#1911](https://github.com/thaw-app/Thaw/pull/1911)).
- @rodrigomcps added Thaw's and the permissions' state to Punkto's Copy Details ([#1933](https://github.com/thaw-app/Thaw/pull/1933)).
- @arcaartem moved the event tap's location type into its own file ([#1951](https://github.com/thaw-app/Thaw/pull/1951)).

Translated on [Crowdin](https://crowdin.com/project/thaw) by shiQi (smile7pc) into all 19 languages, by ChartFreak into German, by Corentin Cras-Méneur and DaSNyB into French, by Ryuichi Arafune and Takeshi Nishimura into Japanese, by Max Zhang into Simplified Chinese, by 謝昀捷 into Traditional Chinese, by Adam Konopka into Polish, and by Adrao Apxan into Indonesian.

## [3.0.2-beta] - 2026-12-17

**macOS 27 only · Build 134**

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### New

- Layout's sections show how many items they hold and accept drops on their name, and an empty section says what dropping there does.
- Layout's Visible section shows roughly how many more items fit in the menu bar, including the one you're dragging there, or that some don't fit.
- Clicking an item in Layout's bars opens its details with Visible, Hidden and Always Hidden at the top and, outside Simple Mode, its shortcut, and says why when macOS keeps the item where it is.
- With several items selected in Settings › Layout, a toolbar under the sections says how many and shows, hides, groups or deselects them all at once.

### Changed

- Settings › Layout shows its sections on one surface, and a long section wraps onto more rows instead of scrolling sideways.
- Every Layout drag taps the trackpad the same way, with a different tap where a drop can't go.
- Profiles shows the selected profile's menu bar over your desktop picture, or its colors where Thaw can't read it, with the items now on the bar at their real size and the sections named under them.
- The Privacy page shows its switches first: network access, then apps that change settings.
- In Settings › Profiles, Apply is now Apply to Menu Bar, and Update with Current Setup is Update from Menu Bar.
- A profile's right-click and ⋯ menus have Update from Menu Bar. Suggested by @nukesean in [#1624](https://github.com/thaw-app/Thaw/discussions/1624).
- The Displays page lists saved displays that aren't connected in a Disconnected Displays menu beside Identify, instead of the "Not connected" picker.
- Pressing Return in menu bar search when nothing matches shakes the panel and outlines the field in red.

### Fixed

- Shaped solid menu bar tints stay visible when switching apps in dark mode with the system menu bar background off, where macOS supports it. Dark patches near status icons no longer interrupt the tint. Reported by @jon-hotaisle in [#1061](https://github.com/thaw-app/Thaw/issues/1061), who fixed it in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Split menu bar tint fits its menus and icons more evenly. On displays without a notch, the tint follows icons as they move after a menu bar click. On notched displays, the right pill lines up with the revealed icon’s slot when available, and otherwise fits around the icon itself. Icons that spill to the left of the notch get their own tint, even with a Glass menu bar background. The tint keeps its right margin even when macOS omits system icons from the list. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Split menu bar tint follows the macOS screen-sharing indicator. It tracks the moving icons around the indicator, even close to the notch, and closes the gap when it goes away. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Thaw keeps the tint aligned with macOS’s double chevrons as icons move. Once Thaw has located the chevrons, it can route clicks that macOS sends to the active app. If it briefly loses track of the control, it tries once more and hands the click back to macOS if the chevrons are still in place. Pausing Thaw mid-click no longer drops the click. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Inline reveals can use the macOS overflow chevrons on notched displays. Thaw Bar still opens when the menu bar does not have enough room on either side. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Status icons respond more reliably after you reveal hidden items by clicking blank space to the left of the notch. If Thaw can’t protect the second click from hitting a newly revealed icon, it no longer treats that click as a request to show always-hidden items. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Menu titles on the left of a notched display respond when macOS sends the click to the wrong place. Clicking a title’s edges no longer triggers Thaw’s blank-space gesture. If you drag away or switch apps before releasing, Thaw returns the gesture to the original app. By @jon-hotaisle in [#1801](https://github.com/thaw-app/Thaw/pull/1801).
- Menu bar items no longer change places after the menu bar runs out of room while you switch Spaces. Thaw could save the order of the items macOS had folded behind its overflow arrow, then rearrange the menu bar to match. By @Omoeba in [#1886](https://github.com/thaw-app/Thaw/pull/1886).
- Menu bar items no longer change places while the Mac is locked. Thaw could move an app's item on the lock screen, where it can't see the clock, battery or Wi-Fi, and shift other items past them. By @Omoeba in [#1886](https://github.com/thaw-app/Thaw/pull/1886).
- Search and item shortcuts now open items shown in the menu bar whose apps ignore Thaw's quiet press, such as BetterDisplay. When pressing an item opens nothing, Thaw clicks it, and remembers which apps need the click. By @oenderg in [#1889](https://github.com/thaw-app/Thaw/pull/1889).
- Layout no longer flashes a warning while the menu bar is full for a moment.
- Layout no longer says Focus is hidden when the Native hiding method leaves it in the menu bar.
- From macOS 27.3, the permissions window names System & App Protection Override and walks you through macOS's warning, instead of pointing to Accessibility. Reported by @MilesTEG1 in [#1882](https://github.com/thaw-app/Thaw/issues/1882).
- From macOS 27.3, Thaw asks again when it was allowed to control only some apps, and says which switch gives it the whole menu bar.
- Turning off "Open items the notch pushes out in the Thaw Bar" now keeps the Thaw Bar closed when items don't fit beside the notch, and Settings says when it still opens. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- Bug reports no longer say Native hiding is chosen but not running while it runs. Reported by @lumamaluma in [#1874](https://github.com/thaw-app/Thaw/issues/1874).
- Undoing Create Profile makes the earlier profile active again instead of leaving no profile active.
- Layout's sort buttons no longer stay black on a dark menu bar.
- Settings search now says where to find Show Welcome Screens Again: the … menu on the About page.
- A menu bar shape with a glass tint no longer shows a dark triangle at its ends next to the screen's edges.
- Search no longer highlights what's under a pointer you haven't moved while you type or use the arrow keys.
- Thaw hides apps again on macOS 27.4, which no longer allows the Full hiding method: Thaw uses Native there, and Full will be removed in a later version. Reported by @gregmichael in [#1888](https://github.com/thaw-app/Thaw/issues/1888).
- Thaw can hide the System & App Protection Override indicator with Native hiding.
- An app that quits when Thaw presses its menu bar item, such as PixelSnap 2, gets a real click from then on. Reported by @QuietTail in [#1877](https://github.com/thaw-app/Thaw/issues/1877).
- What's New's Beta and Alpha tabs also list the stable releases those channels get, and About says when Thaw stays on a beta or alpha until the channel you picked has a newer version. Reported by @drtaru in [#1908](https://github.com/thaw-app/Thaw/issues/1908).

### Thanks

- @jon-hotaisle kept shaped solid tints visible in dark mode, fitted the split tint to menus, icons, the screen-sharing indicator and the overflow chevrons, and made clicks beside the notch more reliable ([#1801](https://github.com/thaw-app/Thaw/pull/1801)).
- @Omoeba kept the menu bar's order after it runs out of room and while the Mac is locked ([#1886](https://github.com/thaw-app/Thaw/pull/1886)).
- @oenderg made search and item shortcuts click shown items whose press opens nothing ([#1889](https://github.com/thaw-app/Thaw/pull/1889)).
- @yatping tested the Thaw Bar preview's open buttons ([#1883](https://github.com/thaw-app/Thaw/pull/1883)) and passed the Thaw Bar controls one bindings value ([#1893](https://github.com/thaw-app/Thaw/pull/1893)).
- @AeroCrafter shared Punkto's position reads and reused its owner map on restore ([#1894](https://github.com/thaw-app/Thaw/pull/1894)).

Translated on [Crowdin](https://crowdin.com/project/thaw) by Gabriel Ečegi into Czech, by ChartFreak and gerstemann into German, by Takeshi Nishimura, Ryuichi Arafune and Yoshizaki Subaru into Japanese, by abelman into Russian, by Alexandre Martins into Brazilian Portuguese, by Luca Tronchin into Italian, by Adam Konopka into Polish, and by Dahu-l-Arthropode into French.

## [3.0.1] - 2026-12-15

**macOS 27 only · Build 133**

> [!WARNING]
> Some of Thaw isn't translated yet and shows in English. You can help translate it on [Crowdin](https://crowdin.com/project/thaw).

### Fixed

- **Opening a menu bar item through Thaw no longer keeps timing out after one attempt was interrupted.**
- **The Apply Menu Bar Profile action in Shortcuts no longer reports success when the profile's arrangement could not be applied.**
- **Applying a profile that restarts apps to change spacing now applies it once, so its scripts no longer run twice.**
- **Settings no longer shows outdated pictures of menu bar items, or app icons in their place, when you open it.**
- **The Displays and Thaw Bar pages open on your main display instead of the one whose name comes first.**
- **The Thaw Bar preview's "Nothing to preview" message is readable on a dark bar in a light Settings window.**
- **Layout's notice about apps that may still be hidden points to Troubleshooting, not "Tools".**
- **Settings and the Layout window no longer repeat a section's heading in the line just under it.**
- **Recording a shortcut takes the keys you press, even ones another Thaw shortcut uses, instead of running that shortcut.**
- **The microphone and camera alerts, and Thaw's other confirmations, are no longer cut off at the bottom.** Reported by @pbayer8 in [#1861](https://github.com/thaw-app/Thaw/issues/1861).
- **The microphone alert names the app, not its helper's identifier, when an app records through a helper.** Reported by @pbayer8 in [#1861](https://github.com/thaw-app/Thaw/issues/1861).
- **Recording a shortcut such as ⌃F no longer says macOS already uses it when macOS only uses those keys together with the Globe key.**
- **Menu bar item images are captured again on a Mac started with code signing enforcement turned off.**
- **Apps that show the Thaw Bar's items through `thaw://get-items` now hear when you rename one,** so they show the new name.
- **Swap and Zen Mode in the Settings window's More menu now act on the menu bar, and the menu shows whether each is on.**

### Thanks

Translated on [Crowdin](https://crowdin.com/project/thaw) by shiQi (smile7pc) into Simplified and Traditional Chinese, and by Dahu-l-Arthropode into French.

## [3.0.0] - 2026-12-11

**macOS 27 only · Build 132**

Thaw 3 is Thaw rebuilt for macOS 27. On macOS 27, Apple's own menu bar process draws every item, so Thaw now hides and orders items the way macOS does: a reorder lands in under a second, and Thaw never takes over your pointer. Layout gets its own window and undo for every edit. Wi-Fi, Bluetooth, Sound and Apple's other items can become Thaw items you can move and hide. Search is now Floe's launcher, and Settings is rebuilt. It took 28 builds to get here: 19 alphas from September, seven betas and two release candidates. Most fixes came from your reports and logs.

Everything from Thaw 2.1 is here too: groups, spacers, Zen Mode, Simple Mode, profiles for displays, Spaces and Focus, triggers and scripts.

After you update:

1. Thaw 3 needs macOS 27, and runs best on macOS 27.2 or later. On macOS 15 or 26, stay on Thaw 2. The `thaw` and `thaw@beta` Homebrew casks now install Thaw 3, so switch to `thaw-app/tap/thaw@2`, or `thaw-app/tap/thaw@2-beta` on macOS 15. See [Versions and update channels](https://github.com/thaw-app/Thaw/blob/development/docs/VERSIONS.md).
2. Your profiles, layouts, shortcuts and menu bar look carry over from Thaw 2. Layouts saved on macOS 26 are matched again on macOS 27.
3. Thaw asks for one new permission, **Menu Bar Layout Access**, next to Accessibility. It lets Thaw read and update the order macOS saves for your menu bar items. Screen Recording stays optional.
4. Pick a hiding method in **Settings › Layout › Options**. **Native** hides apps the way System Settings › Menu Bar does, and keeps Live Activities and Apple's own items on the bar. **Full** hides everything in a hidden section.
5. Press **Capture Hidden Items** in Layout to give your hidden items their pictures.
6. If something looks wrong, check [Known macOS 27 limitations](https://github.com/thaw-app/Thaw/blob/development/FREQUENT_ISSUES.md#known-macos-27-limitations) first, then [open an issue](https://github.com/thaw-app/Thaw/issues/new/choose).

> [!TIP]
> More from the Thaw team: [Punkto](https://www.getthaw.app/punkto) is Thaw at its smallest, one menu bar item that hides the apps you choose, and [Floe](https://www.getthaw.app/floe) is a launcher.

Thaw 3.1 is already in the works. Help shape it in the [feature requests](https://github.com/thaw-app/Thaw/issues?q=is%3Aissue%20is%3Aopen%20type%3AFeature) on GitHub.

### New

#### Layout

- **Pop Out Editor opens Layout in its own window,** with every item in a list, a filter, an item editor and full keyboard control.
- **⌘Z undoes every Layout edit,** including drags, groups, Move to and Move All.
- **Select several items** with ⌘-click or ⇧-click, then drag them or move them together from their menu.
- **Layout works from the keyboard,** and VoiceOver announces every move.
- **A group can show as a folder,** with its own icon and color.
- **Choose Icon… gives any item an icon of your own,** from the app or from a file. Requested by @Snowman833 in [#912](https://github.com/thaw-app/Thaw/issues/912).
- **Every item has its own "Show name and details on hover" switch.** Requested by @vdpenaranda in [#1727](https://github.com/thaw-app/Thaw/issues/1727).
- **Section dividers can be a line, a dot, a slash or an image you choose.**
- **Capture Hidden Items takes the pictures of your Hidden and Always Hidden items.** Prompted by @Zorgatone in [#1437](https://github.com/thaw-app/Thaw/issues/1437).
- **Layout warns when items don't fit, when macOS hides Focus, or when macOS leaves a Visible item off a menu bar that has room,** and offers a fix. Reported by @JosefGvirt in [#1477](https://github.com/thaw-app/Thaw/issues/1477).
- **On a MacBook with a notch, Layout names the items the notch covers** and moves them to Hidden in one click.
- **Layout lists what macOS 27 doesn't let Thaw do,** under Known macOS 27 limitations.
- **The trackpad taps** when a drag crosses into another section or lands, and when a slider reaches its default.

#### Hiding

- **Two hiding methods:** Native hides apps the way System Settings › Menu Bar does, and Full hides everything in a hidden section, the Clock and Control Center included. Prompted by Probert on Discord.
- **The Swap Bar trades your shown and hidden items** with one press, from Thaw's menu, a shortcut or Shortcuts.
- **A click on Thaw's icon can swap Visible and Hidden** instead of showing hidden items, if you turn it on.
- **Show on hover works on Thaw's icon too.** Suggested by @daniilsys in [#1431](https://github.com/thaw-app/Thaw/issues/1431).
- **Hide items again is one choice:** never, when you click elsewhere, when you switch apps, or after a delay.
- **Wide displays keep hidden items in the menu bar** on any display at least as wide as you choose.
- **Thaw's menu shows how many items each section holds.**

#### Control Center items

- **Replace Control Center items swaps Focus, AirDrop, Now Playing, Fast User Switching, Time Machine, the Input menu, Wi-Fi, Bluetooth and Sound for Thaw items you can move and hide.** Reported by @nullsin in [#1153](https://github.com/thaw-app/Thaw/issues/1153) and @jmstacey in [#1124](https://github.com/thaw-app/Thaw/issues/1124).
- **The Wi-Fi, Bluetooth and Sound replacements open panels like Control Center's.**
- **When a monitor plays your sound over HDMI or DisplayPort, the Sound replacement sets the monitor's own volume.**
- **The Time Machine replacement spins during a backup** and can stay out of the menu bar until one starts. Suggested by jak1mo on Discord.

#### Thaw Bar

- **The Thaw Bar has its own settings page** with a live preview.
- **Item size, Item spacing and Trim space around items** set how the Thaw Bar lays out its items. Requested by @mannycastaneda in [#1388](https://github.com/thaw-app/Thaw/issues/1388). Spacing and trimming by @Omoeba in [#1737](https://github.com/thaw-app/Thaw/pull/1737).
- **The Thaw Bar works from the keyboard:** open it with its shortcut, move with the arrow keys, and press Return or Space to click. VoiceOver reads each item as you move to it.
- **The Thaw Bar's look has a Corners slider,** from square to round.
- **A hidden item you click opens its menu under its own icon in the menu bar,** and a right click opens the menu without showing the item when the app allows it.

#### Search

- **Search is Floe's launcher,** grouped by section in an Extended or Compact layout, and takes its look from your menu bar.
- **Search can rename and move items** from the keyboard.
- **A shortcut opens an item by its first letter.**
- **A click on Thaw's icon can open search** instead of showing hidden items, if you turn it on. Requested by @darkdreamingdan in [#1833](https://github.com/thaw-app/Thaw/issues/1833).

#### Modules

- **Modules switches Scripts, Triggers and Widgets on and off,** and a module that's off doesn't run.
- **Widgets builds your own menu bar icon** with live readings for battery, Wi-Fi, volume, CPU and Bluetooth audio, adapted from [Barometer](https://github.com/mackid1993/Barometer) by @mackid1993. Suggested by @joaofrgomes in [#1378](https://github.com/thaw-app/Thaw/issues/1378).

#### Profiles and Spaces

- **A profile can keep your layout changes and apply again when Thaw starts.** Suggested by Keylag.
- **A profile shows what applying it would change,** with pictures of your items, before you apply it.
- **⌘Z undoes creating, duplicating, renaming, deleting and saving profiles.**
- **Displays can show the current Space in the menu bar.**
- **A Template tab sets the Thaw Bar and spacing for displays you connect later.**

#### Appearance

- **More glass finishes,** including Liquid Glass with Edge, Sheer, Dim, Invert and Dynamic Glass.
- **Match System follows Liquid Glass in System Settings › Appearance,** and Accent follows your accent color.
- **Adaptive Gradient tints the menu bar** with the two main colors of your wallpaper.
- **A slider sets a gradient's angle.** Suggested by Danilo Carvalho on Discord.
- **Dashed and dotted borders, a Corners slider for the shape, and rounded screen corners.**
- **The look can stay on the built-in display,** so other displays keep the standard menu bar. Requested by @dreambe in [#1830](https://github.com/thaw-app/Thaw/issues/1830).
- **A Settings theme of System, Light, Dark or Black,** where Black suits OLED displays.

#### Automation

- **Shortcuts, Spotlight and Control Center controls can open an item's menu, show hidden items, toggle Zen Mode and apply a profile.**
- **`thaw://move-item` moves items between sections,** as a drop in Layout does, for apps you approve.
- **Launchers can open menu bar items and apply profiles,** and Floe works without setup.
- **Another app can show the Thaw Bar's items, open them and take their pictures** through `thaw://` links.
- **`thawctl` drives Thaw from Terminal.**

#### Settings and help

- **Settings is rebuilt** on [ThawUI](https://github.com/thaw-app/ThawUI), with a new sidebar, tabs on the longer pages, and search that goes straight to the row.
- **The welcome is shorter,** a first launch starts in Simple Mode, and every permission is in one list.
- **Privacy shows what Thaw reads from the screen** and lets you turn off each network connection.
- **Restart Menu Bar and Restore Missing Items in Troubleshooting** fix a stuck menu bar without losing your layout.
- **Export Logs zips your logs and capture samples** for a bug report.
- **What's New opens an update's notes before you install it.**
- **Settings rows slide into place, small buttons highlight under the pointer,** and applying a profile or capturing hidden items shows a spinner.
- **VoiceOver names Thaw's icon and its section dividers.** [Accessibility](https://github.com/thaw-app/Thaw/blob/development/ACCESSIBILITY.md) says what works with VoiceOver, Voice Control and the keyboard, and how to report what doesn't.

### Changed

- **Thaw uses less memory and power,** and reads a busy menu bar faster. With help from @doxncwfn in [#1599](https://github.com/thaw-app/Thaw/pull/1599) and [#1600](https://github.com/thaw-app/Thaw/pull/1600).
- **Thaw no longer moves your pointer to reorder the menu bar.**
- **Manual arrangement leaves the order entirely to you.** Reported by @nullsin and @1Hendrix in [#1092](https://github.com/thaw-app/Thaw/issues/1092).
- **Thaw takes pictures of hidden items only when you press Capture Hidden Items,** or when an approved app asks for them. Reported by @alexbuildsthings in [#1534](https://github.com/thaw-app/Thaw/issues/1534).
- **The sections are called Visible, Hidden and Always Hidden everywhere.**
- **Layout shows one list at a time,** under the Options, Groups, Spacers and Apple's Items tabs. Suggested by Keylag.
- **Shortcuts, Thaw Bar, Displays and Troubleshooting have tabs.**
- **Automatic updates is one choice:** Off, Check only, or Check and download.
- **The Nightly update channel is called Alpha.**
- **Thaw has a gold app icon and accent color,** and a dark icon in dark mode, as in Thaw 2.
- **Profiles shows one profile at a time,** and switching profiles by display or Space lives there.
- **An imported profile's scripts stay off until you turn them on.**
- **Applying a profile no longer restarts menu bar apps without asking,** and connecting a display no longer restarts them at all.
- **Launch at login uses macOS's own login items.**
- **thaw:// links answer only the app that asked,** and more actions need an app you approved.
- **French, Russian, and Simplified and Traditional Chinese cover about three quarters of Thaw 3,** up from about a fifth. The other 15 languages now cover about a quarter, and you can help translate them on [Crowdin](https://crowdin.com/project/thaw).

### Known issues

- **macOS 27 hides an app's items together,** so keep all of an app's items in one section. Reported by @Vicjjh in [#1125](https://github.com/thaw-app/Thaw/issues/1125).
- **Each app pads its own items,** so spacing can look uneven. Reported by @woofingcough in [#1126](https://github.com/thaw-app/Thaw/issues/1126).
- **macOS keeps the Clock and Control Center at the right end of the menu bar,** and leaves the Game Mode indicator on the bar.
- **With Native hiding, Zoom and other apps without an entry in System Settings › Menu Bar stay on the bar.**
- **On macOS 27.0.1, full-screen video and ⌘-dragging the recording indicators can break the menu bar,** which macOS 27.2 fixes. Reported by @deadcoder0904 in [#1404](https://github.com/thaw-app/Thaw/issues/1404) and by Keylag on Discord.
- **Text that isn't translated yet shows in English.** New translations arrive with each update, such as 3.0.1.

The full list is in [Known macOS 27 limitations](https://github.com/thaw-app/Thaw/blob/development/FREQUENT_ISSUES.md#known-macos-27-limitations).

### Thanks

Thaw 3.0.0 was built by René Jiménez (@diazdesandi), Camille Guillory (@camguillory), Zachary Aflalo (@Belligerently), Toni Förster (@stonerl) and Alvie Stoddard (@alvst), with code from:

- @elior-esh wrote tests for Settings, Profiles and the item model, split the move code into smaller parts that tests can reach, ran the packages' own tests and the fuzz harness in CI, documented every `thaw://` action and setting, added Xcode previews to the Tools pages and to ThawUI's controls, and stopped a windowless click from counting as a click on Thaw's icon.
- @Omoeba kept hidden items' pictures up to date and in the Thaw Bar when their app restarts, made hidden items open reliably, kept your menu bar spacing when a profile applies, kept a locally built Thaw running after its Focus filter runs, brought back Thaw Bar spacing, and kept tests off your Mac's real menu bar spacing.
- @pengusto made Return search for what you typed and ⌘Z undo typing first, made the capture inspector translatable, and synced the string catalog.
- @doublezz10 kept a rename going on a repeated ⌘E, kept the Always Hidden bar controls usable, and added and documented isolated previews.
- @doxncwfn cut memory use in Thaw's polling loops and made menu bar panels load only when needed.
- @WGlegola added the Displays previews and moved the unpark decisions into code that tests can reach.
- @mithulpranav24012008 added the General previews and fixed a link in the architecture docs.
- @yatping wrote tests for the capture inspector, the hiding picker and the Spaces controls in Settings.
- @alox92 spaced Thaw Bar icons by what they draw, and made a timed-out script stop the command it was running.
- @sayborok taught the fuzz harness the Capture Hidden Items link and cleaned up Punkto's test defaults.
- @EvanProgramming made Thaw and its capture helper check each other in builds without a signing team.
- @nahuelcamillo matched the Mac App Store version of iStat Menus.
- @chaitanya-mutyala-git kept the iStat Menus clock in its saved section.
- @Mujun05 recovered a partly read item list and kept chat apps recognized when their titles show unread counts.
- @jiayuqi7813 fixed the Thaw Bar's icon tint when it opens on another display.
- @dmisgano99 made the clock open Notification Center in full screen on a MacBook with a notch.
- @cnicc made Thaw show a hidden item before pressing it, so the menu bar can hide again.
- @django23 kept "Don't ask again" when you cancel the spacing prompt.
- @malash made Thaw respect each display's always-show setting, and added the switches for the Thaw Bar and for double-clicking Thaw's icon.
- @SakuraWang6 made section names translate the same way everywhere.
- @ElonJask added "Hide Dock icon when toggling the menu bar".
- @jon-hotaisle gave the All Settings button more room.
- @amanthanvi stopped ThawUI's HUD capsule from resizing its own panel.
- @fatmmouse explained how to reach Settings when Thaw's icon is missing.
- @NginxL brought the shortcut and launcher docs up to date, and stopped a closed Thaw Bar from closing again when you switch Spaces or displays.
- @rafabittt removed two unused parameters from the move code and grouped the layout wait's clock.
- @stanleyswiss kept Outlook's menu bar item as one item, so each new meeting no longer leaves another copy of its icon in Hidden.
- @EncodeTS fixed a crash after long use, when macOS sends many Space changes.
- @oops-ai stopped Thaw from counting a menu bar restore after the item manager is gone.
- @xandev641 lined up ThawAutomation's dependency versions with the app's.

and reports, ideas, logs and testing from

@1Hendrix · @abominateryan · @afrazkhan · @albertomalossi · @alexbuildsthings · @amour86 · @apaeffgen · @AuthorProxy · @berters · @Bluto-Nixon · @bondskin · @bortolatto-creator · @BrookZeng2023 · @BruceInLouisville · @BryanWall · @ByronScottJones · @Chamiu · @colemickens · @cookie-drummer · @CoolJosh0221 · @crimsonsunset · @d5tkshfbzd-hash · @Dahu-l-Arthropode · @daniilsys · @darkdreamingdan · @daschles · @davehealy · @davidcelis · @deadcoder0904 · @dev-kaj223 · @djbclark · @Dominik-esb · @DoNotResuscitate · @dreambe · @edhinnig · @eisaias2000 · @elrazez · @emaba · @emile-lala · @esimioni · @etibes303 · @exchgr · @fateoffuriou · @felixkaiser · @fishcharlie · @flwrenn · @frederiknolte · @gdellag · @gigecogary · @gmedicina · @gullevek · @gzebadua · @hamishC0 · @HarishRaj10644 · @hawartens · @ifangxiang · @imquangdang · @infinityrbx · @iWockstar · @JackCosta2612 · @jaimefordham · @jasonericsiegel · @javierrr-ho · @jimbobbibong-max · @JMoVS · @jmstacey · @joaofrgomes · @JorgeCS99 · @JosefGvirt · @JoySan0704 · @jpotisch · @Kodiak-01 · @ksinan647 · @kxxc · @KyNorthstar · @lam1011 · @lathe-agent-oa · @ldjessee-code · @ldngoc-misa · @learnerLj · @leo1oel · @llimllib · @lucifercraig12345-create · @lyramsr · @Macador · @macdaddy1944 · @Macusercom · @majn4-hub · @ManiForoughi2 · @mannycastaneda · @Mason-Boom · @MetzgerHund · @mferber · @MHX792 · @michaeljauk · @miguel-del-Quebec · @moonwitch · @mrleblanc101 · @Mudflapper · @n0tishaan · @na-zar · @Nateay0 · @nebiros · @netheremp · @nickawilliams · @NickBenthem · @Nisgrak · @nk-tedo-001 · @nullsin · @okwme · @olivermrose · @padixa · @Pap1 · @Parakeet709 · @perlytiara · @pethersonlopes · @pikeas · @pro-sumer · @promarcel · @promonteiro89 · @psyrendust · @PurtucRobert · @rachelkd · @raymondtian30 · @redoadika · @RonenMars · @rsirota · @rtheodoro · @runar · @RyloRiz · @RyuSeongbin · @Sasquadatch · @schoesa · @scnario · @scsyc · @sdquinn · @SebastienBn · @shaneoreilly · @ShashankKarpal · @SkyTodInfi · @Snowman833 · @SpeedmaxX · @Star-Lord-PHB · @steermomo · @taciturnaxolotl · @TheBenMeadows · @TheDocHudson · @theherk · @thomast8 · @TianfeiXu · @tzm41 · @vdpenaranda · @Vicjjh · @void-AGT · @volcbs · @walkintom · @wanfengtangyan · @wangzi0218 · @willingning-coder · @woofingcough · @ylluminate · @zhang-stephen · @zinowiewfilip · @Zorgatone · @ztm-njau · @zubayrali

and Andrew (andrwmai), crazyJosh, Danilo Carvalho, Etsef Zale, Fofer, HiroMike, influx, Jam, jak1mo, katla, Keylag, Kristian Kruse, krossen6, Let that sink in (neverthelessyo), lyly, Probert, Sal, siren, xX-Mordran-Xx, ꩜ツ iamnotacat ツ꩜ and everyone else on [Discord](https://discord.gg/KDfWjWDnR4) who sent logs between releases, and the more than 80 people who ran the macOS 27 previews.

Thaw 3 was translated on [Crowdin](https://crowdin.com/project/thaw) by

Alox (alox92) · baguettepowered · Cheng Chien (JamesQian1999) · Clazsci · David (lanssd) · DongHyeonDev · efehalilbeyoglu · Elton Volponi (EV5150) · Grzegorz Marciniak (UserGrzegorz) · Howard (howardhey) · J0KER2J0KER · James Lu (b159732000) · Jonatan Mark Bakucz (johnnybakucz) · Leonard Nürnberg (LennyN95) · Maciej Chojnacki (bytepl) · Roland Schütz (RobMcRob24) · shiQi (smile7pc) · Silvio Ferreira (SilvioFerreira) · Snowman833 · Takeshi Nishimura (takeshinishimura) · tom (tomqtom) · Tomás Pérez (tomy.perez) · Xihong Xie (Timmy140) · 杨成锴 (homeboyc) · 阿子 (zivalin)

and everyone in [Credits](https://github.com/thaw-app/Thaw/blob/development/CREDITS.md) whose Thaw 2 translations carry over.

Thanks to our supporters:

[![Vercel OSS Program](https://vercel.com/oss/program-badge-2026.svg)](https://vercel.com/open-source-program)

Thaw 3 was built with:

- [SonarQube Cloud](https://sonarcloud.io/project/overview?id=thaw-app_Thaw): checks code quality and test coverage.
- [CodeRabbit](https://www.coderabbit.ai): reviews pull requests.
- [Strix](https://www.strix.ai): checks pull requests for security problems.
- [Graphify](https://graphify.com): maps the code and checks what each pull request affects.
- [Crowdin](https://crowdin.com/project/thaw): hosts the translations.

Everything else is on [Built with](https://www.getthaw.app/built-with).

Thank you. Thaw 3 wouldn't exist without you.

### Support

If you find Thaw useful and want to support its development:

- GitHub Sponsors: https://github.com/sponsors/stonerl
- Ko-fi: https://ko-fi.com/stonerl
- Patreon: https://www.patreon.com/c/stonerl
- PayPal: https://www.paypal.me/tonifoerster

**Full Changelog**: https://github.com/thaw-app/Thaw/compare/3.0.0-alpha.1...3.0.0

## [3.0.0-rc.2] - 2026-12-05

**macOS 27 only · Build 131**

This release candidate fixes issues reported on rc.1. Thaw keeps the menu bar in order more reliably after you log in and while it moves many items, says when the menu bar is too full for its icon, and has its dark icon back.

> [!TIP]
> More from the Thaw team: want a simpler experience? Here's [Punkto](https://www.getthaw.app/punkto), Thaw at its smallest: one menu bar item that hides the apps you choose. Want a launcher? Here's [Floe](https://www.getthaw.app/floe).

> [!TIP]
> If you'd like to help, [#1788](https://github.com/thaw-app/Thaw/issues/1788) lists work that's ready to pick up. Some of it needs no Swift at all.

### Fixed

- **Thaw no longer undoes a newer rearrangement of the menu bar with an older one that stalled,** and a rearrangement waiting behind a stalled one starts as soon as Thaw gives up on it.
- **A reorder you make no longer stops partway after Thaw has moved many items in a row,** and items macOS refused to move, or hides on its own, no longer use up Thaw's tries at putting the menu bar in order.
- **After you log in, Thaw waits for apps that are still starting before it arranges the menu bar,** and no longer takes a menu bar it couldn't read for one that has settled.
- **Thaw says when the menu bar is too full for its icon.** If macOS has no room for the Thaw icon, General and Layout say that the menu bar is full and how to make room. They used to point to System Settings. Reported by @schoesa in [#1766](https://github.com/thaw-app/Thaw/issues/1766).
- **The Wi-Fi, Bluetooth and Sound panels have clean rounded borders.** Reported by @raymondtian30 in [#1779](https://github.com/thaw-app/Thaw/issues/1779).
- **A spacer you remove leaves Layout right away.** Reported by @Dahu-l-Arthropode in [#1778](https://github.com/thaw-app/Thaw/issues/1778).
- **Thaw's icon is dark again in dark mode,** with an orange cube on a near-black background, as in Thaw 2. Reported by @walkintom in [#1744](https://github.com/thaw-app/Thaw/issues/1744).
- **Clicking the clock shows your hidden items only for a moment as Notification Center opens, and not at all as it closes.** Reported by @tzm41 in [#1781](https://github.com/thaw-app/Thaw/issues/1781).
- **Without Screen Recording, Layout's Visible row shows its icons at one size, and Control Center and the clock as their symbols instead of grey boxes.**

## [3.0.0-rc.1] - 2026-12-03

**macOS 27 only · Build 130**

This release candidate has everything from alpha.15, alpha.16 and alpha.17. Thaw uses less memory and power, and Wi-Fi, Bluetooth and Sound get Thaw's own items with panels like Control Center's. Moving a Control Center item no longer restarts Control Center, and Pop Out Editor is finished.

> [!NOTE]
> Making Thaw lighter meant changes across the app, so an issue fixed before might come back. If you see one, please [let us know](https://github.com/thaw-app/Thaw/issues/new/choose), so we can plan around it.

> [!TIP]
> If you'd like to help, [#1529](https://github.com/thaw-app/Thaw/issues/1529) lists work that's ready to pick up. Some of it needs no Swift at all.

### New

- **Replace Control Center items can replace Wi-Fi, Bluetooth and Sound** with Thaw's own items.
- **The Sound replacement opens a panel like Apple's Sound module,** with the volume slider, your outputs and Sound Settings. Hold Option when you click it to see inputs too.
- **When a monitor plays your sound over HDMI or DisplayPort, the Sound replacement's slider and mute set the monitor's own volume.**
- **The Wi-Fi and Bluetooth replacements open a panel like Sound's,** with the on/off switch, your connection or devices, and their settings.
- **Pop Out Editor is no longer a work in progress.**
- **The Layout window shows the warnings Settings › Layout shows.**
- **The Layout window's item editor shows an item's position and width,** and can move all of an app's items together.
- **The Layout window has a shortcut,** "Show Layout in a window", and a link, `thaw://toggle-layout-window`.
- **Every item has its own "Show name and details on hover" switch** in Layout. See [#1727](https://github.com/thaw-app/Thaw/issues/1727).
- **One switch sets "Show when their icons change"** for all the items selected in the Layout window.
- **With the Full hiding method, Layout warns when macOS leaves a Visible item off a menu bar that has room,** and says what to do.
- **The Thaw Bar settings have Item spacing and Trim space around items.**
- **`thaw://capture-hidden-items` takes the pictures of hidden items,** as the Capture Hidden Items button in Layout does. It needs Settings URI on and an approved app.
- **Another app can show the Thaw Bar's items and open them,** with `thaw://get-items`, `thaw://get-item-image` and `thaw://open-item`. It needs Settings URI on and an approved app.

### Changed

- **Thaw uses less memory and power.**
- **The welcome is shorter,** and a first launch starts in Simple Mode.
- **The permissions window is smaller,** with every permission in one list.
- **Simple Mode can take pictures of your hidden items.** Capture Hidden Items shows under the sections preview while any of them has no picture.
- **Thaw takes pictures of hidden items only when you press Capture Hidden Items or an approved app sends `thaw://capture-hidden-items`,** with either hiding method. Reported by @alexbuildsthings in [#1534](https://github.com/thaw-app/Thaw/issues/1534).
- **Setup and Troubleshooting no longer offer Reduced mode.** A new app is coming to replace it.
- **The Standard hiding method is now called Full,** and works as before.
- **An item that shows details on hover no longer shows its name as well,** so the two don't overlap.
- **Modules shows a list like the other settings pages,** or cards from the toolbar.
- **Settings says that Click, Hover and Scroll under "Show hidden items on" are optional.**
- **No setting carries an Alpha or Beta tag any more.**
- **"Panel instead of the status menu" is gone,** so a right click on the Thaw icon always opens its menu.
- **The Thaw Bar's "Show clicked items in the menu bar" option is gone,** since a clicked item is shown in the menu bar first either way.
- **Copy Version Information on the About page also copies how Thaw is set up,** without naming any app or item.
- **Exported diagnostics no longer include saved item lists,** and Thaw keeps only the newest five.
- **Known macOS 27 limitations says how to reach Wi-Fi, Bluetooth and Sound with Native hiding.**
- **The `enableControlItemPanel` and `openHiddenItemsInMenuBar` keys are gone from `thaw://`.**
- **A copy of Thaw you build yourself without a signing team checks that it only talks to its own menu bar capture helper,** as release builds already do.

### Fixed

#### Control Center items

- **Moving Wi-Fi, Bluetooth, Sound or another Control Center item into or out of Visible no longer empties the right side of the menu bar for a few seconds.** Thaw used to restart Control Center for each change.
- **Starting or quitting Thaw no longer restarts Control Center,** and Control Center items you hide stay hidden when Thaw quits.
- **Quitting Thaw brings back the Apple items its Control Center replacements stood in for.**
- **Turning off a Control Center replacement puts Apple's item back where the replacement was.**
- **A Control Center replacement that fails to start, or to restart after a spacing change, no longer leaves Apple's item hidden.**
- **With the arrangement set to Manual, Sound and Wi-Fi can be moved in the Layout bar again.**
- **The Input menu replacement shows your keyboard layout's short label,** such as TR, as Apple's does, instead of a keyboard symbol.
- **After Control Center restarts, the menu bar puts your items back in order about three seconds sooner.** Thaw was waiting for Live Activities and camera or microphone indicators that weren't showing.

#### Layout and items

- **The menu bar no longer has an empty gap where Thaw's section dividers sit while their sections are closed.** macOS gave each hidden divider the full spacing between items, so a gap could appear after a Space switch and stay until Thaw restarted. Reported by @void-AGT in [#1596](https://github.com/thaw-app/Thaw/issues/1596).
- **Revealing hidden items no longer leaves some of them on top of others,** and any left that way are straightened out once the menu bar stops moving.
- **Menu bar apps that start or quit while Thaw runs are picked up right away,** even those without a Dock icon.
- **Items that appear while the menu bar is being rearranged no longer go missing from Layout.**
- **Thaw no longer rearranges the menu bar while it is still settling** after a launch or display change, and rebuilds it fewer times when it starts, especially with Native hiding.
- **With the arrangement set to Manual, items you put in Visible stay there when Thaw starts,** as does an item you ⌘-drag to another section while Thaw is closed.
- **An app with several icons keeps their order when you move it into Hidden.**
- **An app that restarts while a profile applies keeps its place.**
- **An app without a bundle identifier keeps its place while other items are hidden,** such as a command-line tool with a menu bar icon.
- **An app that keeps starting a second copy of itself no longer makes Thaw rescan and tidy the menu bar every few seconds.**
- **iStat Menus keeps its items' sections as their readings change.** The Mac App Store version no longer fills Layout with a new item for every reading, the clock keeps its section when the weekday changes, and the battery item keeps its section when its charging state changes.
- **Thaw no longer mistakes an item with a changing title for a new one** on a display to the left of your main display.
- **Stats' icons can be moved** and no longer snap back or split around Thaw's icon.
- **Synology Drive's icon can be moved.**
- **A reorder in Layout keeps applying until the menu bar shows it.**
- **Thaw saves menu bar changes and moves items that don't fit,** even when it missed some apps while looking.
- **An app's icons no longer show in a folder and in the menu bar at once.** Reported by @AuthorProxy in [#1617](https://github.com/thaw-app/Thaw/issues/1617).
- **Layout offers Thaw's own Focus item** even if you never changed how Focus shows in the menu bar.
- **Visible items no longer show another app's icon in Layout** when macOS draws them away from where their app says they are.
- **Narrow menu bar icons, such as Stats' bar charts, show their own picture in Layout** and no longer the app's icon.
- **Resetting the layout shows item pictures in the Layout bar right away.**
- **The Layout window's filter and section strip fit a narrow list** and are no longer cut off at both ends.
- **⌘Z while you type a group name on the Layout settings page undoes the typing first,** instead of undoing your last layout change.
- **Two layout backups made in the same second no longer overwrite each other.**
- **Layout, Search and menu bar scans are faster with many items.**
- **App menus Thaw hid always come back when hidden items close,** also in full screen or with Settings open.
- **A click on another app's overlay over the menu bar no longer shows or hides the Hidden section as well,** such as an island drawn at the top of the screen.
- **With a slow double-click speed in macOS, two separate clicks on empty menu bar space no longer open Always Hidden.**

#### Thaw Bar and item pictures

- **Thaw Bar pictures of hidden items wait until the item has finished sliding in,** and a picture taken too early is retaken, so fewer come out cut in half.
- **The Thaw Bar spaces items as the menu bar does,** also with reduced menu bar spacing, trims transparent side margins from captured icons and keeps a minimum gap between them.
- **A hidden item comes back to the Thaw Bar within seconds of its app restarting.**
- **The Thaw Bar no longer stays at the right edge** when it opens before the Thaw icon reports where it is.
- **A hidden item you open from the Thaw Bar gets a new picture once its menu closes.**
- **A hidden item opened from the Thaw Bar on another display opens its menu there.** Reported by @RyuSeongbin in [#1356](https://github.com/thaw-app/Thaw/issues/1356).
- **Revealed items hide again when the pointer rests where the Thaw Bar was.**
- **Thaw updates a hidden item's picture when its icon gets shorter,** such as Docker Desktop's new whale.
- **A new picture no longer shows the item highlighted** when its menu was open at the time.
- **Item pictures saved by earlier builds are taken again,** so a cut-off or wrong picture no longer survives relaunches.

#### Settings

- **About 600 texts added since late October can now be translated,** such as the Layout page's tabs, tips and hiding options. They had not reached the string catalog, so they stayed in English in every language.
- **The description under the captured menu bar image can now use your app language.**
- **Thaw keeps a setting you change right before closing Settings.**
- **Closing Settings no longer sends What's New or Credits behind other apps.**
- **Grant Access for Notifications in Settings › Privacy asks macOS,** and Thaw learns of a permission granted there when Settings closes.

#### Other

- **Pressing Return right after typing in menu bar search opens a result for the current search text.**
- **Clicking the clock in a full-screen app on a MacBook with a notch opens Notification Center again.**
- **Quit in the Reduced mode menu no longer leaves Thaw running.**
- **A copy of Thaw you build yourself without a signing team no longer quits about a minute after you log in.**
- **Switching away from Thaw no longer logs an NSMenu assertion failure.**
- **The log no longer fills with failed lookups from Thaw.** Reported by @wangzi0218 in [#1662](https://github.com/thaw-app/Thaw/issues/1662).
- **The widget icon lights another dot as soon as a reading crosses it.**
- **`thawctl --help` and `thawctl -h` exit successfully** and print to standard output.
- **`thawctl reveal-item` needs exactly one of `--bundle` or `--item-id`.**
- **`thawctl set` turns down a setting with no name.**

### Thanks

- @Omoeba gave hidden items a new picture once their menu closes ([#1620](https://github.com/thaw-app/Thaw/pull/1620)), updated a picture when an icon gets shorter ([#1666](https://github.com/thaw-app/Thaw/pull/1666)), kept hidden items in the Thaw Bar when their app restarts ([#1713](https://github.com/thaw-app/Thaw/pull/1713)), spaced Thaw Bar items as the menu bar does ([#1737](https://github.com/thaw-app/Thaw/pull/1737)) and kept a locally built Thaw running after its Focus filter runs ([#1484](https://github.com/thaw-app/Thaw/pull/1484)).
- @elior-esh added isolated previews for the Tools pages ([#1603](https://github.com/thaw-app/Thaw/pull/1603)), moved the move refusal, group interleaving, reveal repair and section order checks out of `MenuBarItemManager+Moving` ([#1654](https://github.com/thaw-app/Thaw/pull/1654), [#1683](https://github.com/thaw-app/Thaw/pull/1683), [#1688](https://github.com/thaw-app/Thaw/pull/1688)), steadied three tests ([#1694](https://github.com/thaw-app/Thaw/pull/1694), [#1696](https://github.com/thaw-app/Thaw/pull/1696), [#1732](https://github.com/thaw-app/Thaw/pull/1732)) and, in ThawUI, added Xcode previews for the shared controls, the onboarding and settings pieces, pickers, sections, forms, sliders and the sidebar ([ThawUI#11](https://github.com/thaw-app/ThawUI/pull/11), [ThawUI#12](https://github.com/thaw-app/ThawUI/pull/12), [ThawUI#13](https://github.com/thaw-app/ThawUI/pull/13)).
- @Belligerently made `thawctl --help` succeed ([#1634](https://github.com/thaw-app/Thaw/pull/1634)) and `thawctl set` turn down a setting with no name ([#1656](https://github.com/thaw-app/Thaw/pull/1656)).
- @dmisgano99 made the clock open Notification Center again in full screen on a MacBook with a notch ([#1673](https://github.com/thaw-app/Thaw/pull/1673)).
- @alox92 spaced Thaw Bar icons by their visible bounds ([#1693](https://github.com/thaw-app/Thaw/pull/1693)).
- @nahuelcamillo matched the Mac App Store iStat Menus helper ([#1697](https://github.com/thaw-app/Thaw/pull/1697)).
- @chai-in kept the iStat Menus clock in its saved section ([#1709](https://github.com/thaw-app/Thaw/pull/1709)).
- @pengusto made the description under the captured menu bar image translatable ([#1742](https://github.com/thaw-app/Thaw/pull/1742)) and made ⌘Z undo a group name's typing first ([#1749](https://github.com/thaw-app/Thaw/pull/1749)).
- @EvanProgramming made Thaw and its capture helper check each other in builds without a signing team ([#1757](https://github.com/thaw-app/Thaw/pull/1757)).
- @WGlegola added previews for the Displays pages ([#1695](https://github.com/thaw-app/Thaw/pull/1695)) and moved the unpark decisions out of `MenuBarItemManager+RestrictionRepair` ([#1703](https://github.com/thaw-app/Thaw/pull/1703)).
- @mithulpranav24012008 added previews for the General settings rows ([#1723](https://github.com/thaw-app/Thaw/pull/1723)).
- @amanthanvi stopped the HUD capsule from resizing its own panel ([ThawUI#14](https://github.com/thaw-app/ThawUI/pull/14)).
- @hvbris asked for the hover switch, and @PurtucRobert, @macdaddy1944, @zinowiewfilip, @Macador, @okwme, @felixkaiser, @flwrenn, @ldjessee-code, @ksinan647 and @scnario reported the bugs this release fixes.

## [3.0.0-alpha.17] - 2026-12-02

**macOS 27 only · Build 129**

### New

- Pop Out Editor is no longer a work in progress.
- The Layout window shows the warnings Settings › Layout shows.
- The Layout window's item editor shows an item's position and width, and can move all of an app's items together.
- The Layout window has a shortcut, "Show Layout in a window", and a link, `thaw://toggle-layout-window`.
- Every item has its own "Show name and details on hover" switch in Layout ([#1727](https://github.com/thaw-app/Thaw/issues/1727)).
- With several items selected in the Layout window, one switch sets "Show when their icons change" for all of them.
- With the Full hiding method, Layout warns when macOS leaves a Visible item off a menu bar that has room, and says what to do.
- The Thaw Bar settings have Item spacing and Trim space around items.
- `thaw://capture-hidden-items` takes the pictures of hidden items, as the Capture Hidden Items button in Layout does. It needs Settings URI on and an approved app.
- Another app can show the Thaw Bar's items and open them, with `thaw://get-items`, `thaw://get-item-image` and `thaw://open-item`. It needs Settings URI on and an approved app.
- The Sound replacement opens a panel like Apple's Sound module, with the volume slider, your outputs and Sound Settings. Hold Option when you click it to see inputs too.
- When a monitor plays your sound over HDMI or DisplayPort, the Sound replacement's slider and mute set the monitor's own volume.
- The Wi-Fi and Bluetooth replacements open a panel like Sound's, with the on/off switch, your connection or devices, and their settings.

### Changed

- An item that shows details on hover no longer shows its name as well, so the two don't overlap.
- The Standard hiding method is now called Full, and works as before.
- No setting carries an Alpha or Beta tag any more.
- "Panel instead of the status menu" is gone, so a right click on the Thaw icon always opens its menu.
- The Thaw Bar's "Show clicked items in the menu bar" option is gone, since a clicked item is shown in the menu bar first either way.
- Copy Version Information on the About page also copies how Thaw is set up, without naming any app or item.
- The `enableControlItemPanel` and `openHiddenItemsInMenuBar` keys are gone from `thaw://`.
- A copy of Thaw you build yourself without a signing team now checks that it only talks to its own menu bar capture helper, as release builds already do.

### Fixed

- Synology Drive's icon can be moved.
- An app without a bundle identifier, such as a command-line tool with a menu bar icon, keeps its place in the menu bar while other items are hidden.
- The Layout window's filter and section strip fit a narrow list and are no longer cut off at both ends.
- About 600 texts added since late October, such as the Layout page's tabs, tips and hiding options, can now be translated. They had not reached the string catalog, so they stayed in English in every language.
- ⌘Z while you type a group name on the Layout settings page undoes the typing first, instead of undoing your last layout change.
- The description under the captured menu bar image can now use your app language.
- Pressing Return right after typing in menu bar search opens a result for the current search text.
- A click on another app's overlay over the menu bar, such as an island drawn at the top of the screen, no longer shows or hides the Hidden section as well.
- Narrow menu bar icons, such as Stats' bar charts, show their own picture in Layout and no longer the app's icon.
- The Thaw Bar spaces items as the menu bar does, also with reduced menu bar spacing.
- A copy of Thaw you build yourself without a signing team no longer quits about a minute after you log in.
- Grant Access for Notifications in Settings › Privacy now asks macOS, and Thaw learns of a permission granted there when Settings closes.
- Moving Wi-Fi, Bluetooth, Sound or another Control Center item into or out of Visible no longer empties the right side of the menu bar for a few seconds. Thaw used to restart Control Center for each change.
- Quitting or opening Thaw with a Control Center replacement on no longer empties the right side of the menu bar either.
- The Input menu replacement shows your keyboard layout's short label, such as TR, as Apple's does, instead of a keyboard symbol.
- After Control Center restarted, the menu bar took about three seconds longer than it needed to put your items back in order. Thaw was waiting for Live Activities and camera or microphone indicators that weren't showing.

### Thanks

- @Omoeba spaced Thaw Bar items as the menu bar does ([#1737](https://github.com/thaw-app/Thaw/pull/1737)) and kept a locally built Thaw running after its Focus filter runs ([#1484](https://github.com/thaw-app/Thaw/pull/1484)).
- @WGlegola moved the unpark decisions out of `MenuBarItemManager+RestrictionRepair` ([#1703](https://github.com/thaw-app/Thaw/pull/1703)).
- @mithulpranav24012008 added previews for the General settings rows ([#1723](https://github.com/thaw-app/Thaw/pull/1723)).
- @elior-esh made the item list's timing test judge its fastest run ([#1732](https://github.com/thaw-app/Thaw/pull/1732)).
- @pengusto made the description under the captured menu bar image translatable ([#1742](https://github.com/thaw-app/Thaw/pull/1742)).
- @EvanProgramming made Thaw and its capture helper check each other in builds without a signing team ([#1757](https://github.com/thaw-app/Thaw/pull/1757)).
- @hvbris asked for the hover switch, and @flwrenn, @ldjessee-code, @zinowiewfilip, @ksinan647 and @scnario reported the bugs this release fixes.

## [3.0.0-alpha.16] - 2026-11-27

**macOS 27 only · Build 128**

> [!NOTE]
> Making Thaw lighter meant changes across the app, so an issue fixed before might come back. If you see one, please [let us know](https://github.com/thaw-app/Thaw/issues/new/choose), so we can plan around it.

### New

- Replace Control Center items can now replace Wi-Fi, Bluetooth and Sound with Thaw's own items.

### Changed

- Modules shows a list like the other settings pages, or cards from the toolbar.
- Settings now says that Click, Hover and Scroll under "Show hidden items on" are optional.
- Exported diagnostics no longer include saved item lists, and Thaw keeps only the newest five.
- Known macOS 27 limitations now says how to reach Wi-Fi, Bluetooth and Sound with Native hiding.

### Fixed

- Switching away from Thaw no longer logs an NSMenu assertion failure.
- Thaw Bar pictures of hidden items are taken once the item has finished sliding in, so fewer come out cut in half.
- Menu bar apps that start or quit while Thaw runs are picked up right away, even those without a Dock icon.
- With the arrangement set to Manual, items you put in Visible stay there when Thaw starts.
- With the arrangement set to Manual, an item you ⌘-drag to another section while Thaw is closed stays there when Thaw starts.
- Revealing hidden items no longer leaves some of them on top of others in the menu bar.
- The Thaw Bar trims transparent side margins from captured icons and keeps a minimum gap between items.
- iStat Menus from the Mac App Store no longer fills Layout with a new item for every reading.
- The iStat Menus clock keeps its saved section when the weekday changes, also with seconds or without a comma.
- The iStat Menus battery item keeps its saved section when its charging state changes.
- Resetting the layout shows item pictures in the Layout bar right away.
- Closing Settings no longer sends What's New or Credits behind other apps.
- With the arrangement set to Manual, Sound and Wi-Fi can be moved in the Layout bar again.
- Item pictures saved by earlier builds are taken again, so a cut-off or wrong picture no longer survives relaunches.
- Visible items no longer show another app's icon in Layout when macOS draws them away from where their app says they are.
- A Control Center replacement that fails to start, or to restart after a spacing change, no longer leaves Apple's item hidden.
- Turning off a Control Center replacement puts Apple's item back where the replacement was.
- Stats' icons can be moved and no longer snap back or split around Thaw's icon.
- Thaw rebuilds the menu bar fewer times when it starts, especially with Native hiding.
- Control Center items you hide stay hidden when Thaw quits, so starting Thaw no longer restarts Control Center.
- Quitting Thaw brings back the Apple items its Control Center replacements stood in for.
- An app with several icons keeps their order when you move it into Hidden.
- Two layout backups made in the same second no longer overwrite each other.
- An app that keeps starting a second copy of itself no longer makes Thaw rescan and tidy the menu bar every few seconds.
- Layout, Search and menu bar scans are faster with many items.
- With a slow double-click speed in macOS, two separate clicks on empty menu bar space no longer open Always Hidden.
- Layout offers Thaw's own Focus item even if you never changed how Focus shows in the menu bar.
- App menus Thaw hid always come back when hidden items close, also in full screen or with Settings open.
- Items that appear while the menu bar is being rearranged no longer go missing from Layout.
- Quit in the Reduced mode menu no longer leaves Thaw running.
- Thaw no longer rearranges the menu bar while it is still settling after a launch or display change.
- Thaw Bar pictures taken while an item is still sliding in are retaken instead of kept cut off.
- Items left on top of each other by a reveal are straightened out once the menu bar stops moving.
- The Thaw Bar no longer stays at the right edge when it opens before the Thaw icon reports where it is.
- A hidden item comes back to the Thaw Bar within seconds of its app restarting.

### Thanks

- @elior-esh moved the group interleaving, reveal repair and section order checks out of `MenuBarItemManager+Moving` ([#1683](https://github.com/thaw-app/Thaw/pull/1683), [#1688](https://github.com/thaw-app/Thaw/pull/1688)) and steadied two tests ([#1694](https://github.com/thaw-app/Thaw/pull/1694), [#1696](https://github.com/thaw-app/Thaw/pull/1696)).
- @alox92 spaced Thaw Bar icons by their visible bounds ([#1693](https://github.com/thaw-app/Thaw/pull/1693)).
- @WGlegola added previews for the Displays pages ([#1695](https://github.com/thaw-app/Thaw/pull/1695)).
- @nahuelcamillo matched the Mac App Store iStat Menus helper ([#1697](https://github.com/thaw-app/Thaw/pull/1697)).
- @chai-in kept the iStat Menus clock in its saved section ([#1709](https://github.com/thaw-app/Thaw/pull/1709)).
- @amanthanvi stopped the HUD capsule from resizing its own panel ([ThawUI#14](https://github.com/thaw-app/ThawUI/pull/14)).
- @Omoeba kept hidden items in the Thaw Bar when their app restarts ([#1713](https://github.com/thaw-app/Thaw/pull/1713)).
- @PurtucRobert, @dmisgano99, @macdaddy1944, @zinowiewfilip, @Macador, @wangzi0218, @okwme and @felixkaiser reported the bugs this release fixes.

## [3.0.0-alpha.15] - 2026-11-22

**macOS 27 only · Build 127**

Greetings from Vice City! This alpha rolls up every fix since beta 7, plus the first round of making Thaw lighter. Thaw 3 is feature frozen now, so it's fixes from here on. Small ones land in the alphas first, and anything that gets in your way heads to the next beta too.

> [!NOTE]
> Making Thaw lighter meant changes across the app, so an issue fixed before might come back. If you see one, please [let us know](https://github.com/thaw-app/Thaw/issues/new/choose), so we can plan around it.

> [!TIP]
> If you'd like to help, [#1529](https://github.com/thaw-app/Thaw/issues/1529) lists work that's ready to pick up. Some of it needs no Swift at all.

### Changed

- **Thaw uses less memory and power.**
- **The welcome is shorter,** and a first launch starts in Simple Mode.
- **The permissions window is smaller,** with every permission in one list.
- **Simple Mode can take pictures of your hidden items.** Capture Hidden Items shows under the sections preview while any of them has no picture.
- **Setup and Troubleshooting no longer offer Reduced mode.** If you're using it, it keeps working.
- **Thaw takes pictures of hidden items only when you press Capture Hidden Items,** with either hiding method. Reported by @alexbuildsthings in [#1534](https://github.com/thaw-app/Thaw/issues/1534).

### Fixed

#### Layout and items

- **The menu bar no longer has an empty gap where Thaw's section dividers sit while their sections are closed.** macOS gave each hidden divider the full spacing between items, so a gap could appear after a Space switch and stay until Thaw restarted. Reported by @void-AGT in [#1596](https://github.com/thaw-app/Thaw/issues/1596).
- **An app that restarts while a profile applies keeps its place.**
- **Thaw no longer mistakes an item with a changing title for a new one** on a display to the left of your main display.
- **A reorder in Layout keeps applying until the menu bar shows it.**
- **Thaw saves menu bar changes and moves items that don't fit,** even when it missed some apps while looking.
- **An app's icons no longer show in a folder and in the menu bar at once.** Reported by @AuthorProxy in [#1617](https://github.com/thaw-app/Thaw/issues/1617).
- **The log no longer fills with failed lookups from Thaw.** Reported by @wangzi0218 in [#1662](https://github.com/thaw-app/Thaw/issues/1662).

#### Thaw Bar and item pictures

- **A hidden item you open from the Thaw Bar gets a new picture once its menu closes.** By @Omoeba in [#1620](https://github.com/thaw-app/Thaw/pull/1620).
- **Thaw updates a hidden item's picture when its icon gets shorter,** such as Docker Desktop's new whale. By @Omoeba in [#1666](https://github.com/thaw-app/Thaw/pull/1666).
- **A new picture no longer shows the item highlighted** when its menu was open at the time.
- **Revealed items hide again when the pointer rests where the Thaw Bar was.**
- **A hidden item opened from the Thaw Bar on another display opens its menu there.** Reported by @RyuSeongbin in [#1356](https://github.com/thaw-app/Thaw/issues/1356).

#### Other

- **Clicking the clock in a full-screen app on a MacBook with a notch opens Notification Center again.** By @dmisgano99 in [#1673](https://github.com/thaw-app/Thaw/pull/1673).
- **`thawctl --help` and `thawctl -h` exit successfully** and print to standard output. By @Belligerently in [#1634](https://github.com/thaw-app/Thaw/pull/1634).
- **`thawctl reveal-item` needs exactly one of `--bundle` or `--item-id`.**
- **`thawctl set` turns down a setting with no name.** By @Belligerently in [#1656](https://github.com/thaw-app/Thaw/pull/1656).
- **Thaw keeps a setting you change right before closing Settings.**
- **The widget icon lights another dot as soon as a reading crosses it.**

### Thanks

- @elior-esh added isolated previews for the Tools pages ([#1603](https://github.com/thaw-app/Thaw/pull/1603)) and moved the move refusal checks out of `MenuBarItemManager+Moving` ([#1654](https://github.com/thaw-app/Thaw/pull/1654)). In ThawUI they added Xcode previews for the shared controls, the onboarding and settings pieces, pickers, sections, forms, sliders and the sidebar ([ThawUI#11](https://github.com/thaw-app/ThawUI/pull/11), [ThawUI#12](https://github.com/thaw-app/ThawUI/pull/12), [ThawUI#13](https://github.com/thaw-app/ThawUI/pull/13)).

## [3.0.0-beta.7] - 2026-11-17

**macOS 27 only · Build 126**

This beta has everything from alpha.13 and alpha.14, and the fixes made since. Scripts, Triggers and Widgets become modules you can switch on and off, Settings is rebuilt on [ThawUI](https://github.com/thaw-app/ThawUI), Layout gets a pop-out window and undo for every edit, and search becomes Floe's launcher. Your settings, triggers, scripts and widget design carry over.

Thaw 3 is now feature frozen: no new features before 3.0, only finishing the ones already here, like Pop Out Editor. From here on, betas only get fixes for bugs that get in your way, and smaller fixes ship in the alphas. See you in Vice City.

> [!TIP]
> If you'd like to help, [#1529](https://github.com/thaw-app/Thaw/issues/1529) lists work that's ready to pick up. Some of it needs no Swift at all.

### New

- **Pop Out Editor (work in progress).** Opens Layout in a window with every item in a list, a filter, an editor for the selected item and full keyboard control.
- **Every Layout edit can be undone** with ⌘Z, including moving a group, Move to and Move All.
- **Drag down the Layout window's checkboxes** to show or hide several items at once.
- **Trackpad taps for Layout and sliders,** when a drag crosses a section or lands and when a slider reaches its default.
- **The current Space in the menu bar,** in Displays › Spaces.
- **Layout warns when items don't fit or macOS hides Focus,** with a one-click fix for each. Reported by @JosefGvirt in [#1477](https://github.com/thaw-app/Thaw/issues/1477).
- **The widget icon shows real readings** and Bluetooth audio, in a larger size. Suggested by @joaofrgomes in [#1378](https://github.com/thaw-app/Thaw/issues/1378).
- **Thaw 2 settings are back:** Always Hidden only, inline notch overflow, Settings without a Dock icon, and log size and retention.
- **Settings that only worked through links have rows** in Visibility and Layout.
- **Export Logs** zips logs and capture samples for a bug report, in Troubleshooting.
- **Privacy shows the Notifications permission.**
- **Displays lists displays that aren't connected,** and can forget them.
- **Hold Option on Capture Hidden Items to retake every picture.**
- **Release notes can stay closed after an update,** in Privacy.
- **Modules.** Settings › Modules switches Scripts, Triggers and Widgets on and off, and a module that's off doesn't run.

### Changed

- **Search is rebuilt as Floe's launcher,** grouped by section in an Extended or Compact layout, and it takes its look from your menu bar.
- **Settings search goes to the row** and finds each module's switch.
- **Segmented choices and the tabs in Settings are the system's own control.** The selection is a glass lens you can press and drag across the choices.
- **The Thaw Bar has its own switch again,** and so does double-clicking Thaw's icon for Always Hidden. By @malash in [#1339](https://github.com/thaw-app/Thaw/pull/1339).
- **Apply to All Displays asks first.**
- **Reset Thaw clears everything but your layout and profiles,** and Reset permissions forgets the files you picked.
- **Thaw reads a busy menu bar faster,** and profiles and looks follow a Space switch sooner.
- **The Thaw Bar drops in from the menu bar.**
- **Switch to Reduced mode from Troubleshooting,** where Thaw runs as one icon that hides whole apps.
- **What's New shows its Stable, Beta and Alpha tabs beside the title.**
- **Thaw does less work while the menu bar sits idle.** It no longer redraws the bar's look on every click or asks about every running app every three seconds.
- **The item list in Troubleshooting also records where macOS draws each item.**
- **Capture samples also include the picture Thaw kept for each hidden item.**

#### Modules

- **Triggers, Scripts and Widgets run as small apps next to Thaw.** Open each from its page in Settings. The widget icon moved there from Experiments.
- **Profile switches don't wait for a "before switching" script,** and scripts go with a profile you export or copy.

#### Thaw's icon

- **The cube in Thaw's icon is even.** Its top face no longer looks paler than its sides, and the shapes inside it share one flat cream.

#### Settings

- **A new sidebar,** with everyday pages first, then your modules, then Modules, Privacy and Tools, and About last.
- **Modules is a grid of cards,** each with the part's icon, what it does and its switch. Profiles can be turned off there too, and your saved profiles are kept.
- **Some pages moved:** Displays & Spaces is now Displays, Automation became Triggers and Scripts, and Experiments' features sit on the pages they belong to.
- **Theme: System, Light, Dark or Black,** in General › Language and theme, replacing "Black background in dark mode".
- **Fewer glass finishes:** Glass with a Tint switch, and Liquid Glass with Edge, Sheer, Dim, Invert and Dynamic Glass.
- **The Thaw Bar's own look has a Corners slider,** from square to round, and Corners sliders show their value.
- **Hide items again is one menu** in Simple Mode and Visibility: Never, When I click elsewhere, When I switch apps or a delay.
- **One name for each thing** across Settings and menus, with the sections called Visible, Hidden and Always Hidden and a badge on Alpha and Beta features.
- **The Thaw Bar's Location choices say where it opens,** and shortcuts have their own choice, When opened by a shortcut.
- **Displays has a Template tab** with the Thaw Bar and spacing settings for new displays.
- **Spacing has one warning at the top,** and Layout explains Apple's items in Known macOS 27 limitations.
- **The arrow keys step through What's New and Acknowledgements,** and permission icons line up.

### Fixed

#### Layout and items

- **An item that shows live text is recognized as one item within about two minutes,** such as a clock or a song title.
- **The Layout window's green button zooms it instead of going full screen,** where only quitting Thaw got you out.
- **The widget icon hides again with the Native hiding method.** It stayed on the menu bar in Hidden and Always Hidden.
- **Native hiding starts again when a hidden app has no entry in System Settings › Menu Bar,** such as one you removed. Reported by @SebastienBn in [#1513](https://github.com/thaw-app/Thaw/issues/1513).
- **Native hiding hides your apps again when macOS puts its list back right after Thaw changed it.** Reported by @macdaddy1944 in [#1501](https://github.com/thaw-app/Thaw/issues/1501).
- **An app you switched back on in System Settings says so in Layout,** instead of saying macOS won't let Thaw switch it off.
- **Undo brings a moved group back whole again.** It used to restore only the batch's ungrouped items.
- **Live item pictures update again when their left part changes,** like right-aligned text getting shorter on an item that keeps its width.
- **Shift and the arrow keys extend the selection down the Layout window's list,** and a Shift-click no longer selects rows a filter hides.
- **A read-only Layout window no longer groups the selection.**
- **The order you drag the menu bar into is pinned,** even when an app is slow to answer Thaw at that moment.
- **Hiding an item from Layout no longer sends Visible items to Always Hidden** after Thaw restarts.
- **Items with a countdown, such as Raycast's calendar, stay put.** Reported by @jasonericsiegel in [#1489](https://github.com/thaw-app/Thaw/issues/1489).
- **Items no longer move at launch or while you log in,** because Thaw waits for the menu bar to settle. Fixed by @camguillory in [#1452](https://github.com/thaw-app/Thaw/pull/1452).
- **Hidden items no longer collapse** right after you point at them.
- **Item pictures are no longer cut off,** including on Macs with a taller menu bar, and f.lux gets its picture.
- **Capture Hidden Items is faster** and counts items Native hiding parks. By @Belligerently in [#1488](https://github.com/thaw-app/Thaw/pull/1488).
- **Layout says when a drag didn't land,** and refused moves point to the right setting.
- **Unresponsive apps show an hourglass,** and switched-off system items show their own symbol in Layout and Search.
- **Control-click opens a row's menu in the Layout window's list,** as a right click does.
- **A selection you clear or change right after a move stays that way** instead of jumping back to the moved items.
- **Two same-width items of one app can no longer show each other's picture.**
- **An item with a changing title is recognized after its app restarts,** even when the old copy was still quitting.
- **Capture Hidden Items retakes a picture that is cut off at its left or right edge,** and a cut-off picture can no longer replace a complete one.
- **A hidden item's picture is taken where macOS draws it,** not at the spot its app reports, which could cut it off. ([#1454](https://github.com/thaw-app/Thaw/issues/1454))
- **Pictures of hidden items survive a restart.** Restarting Thaw could lose all of them, or the saved ones it hadn't loaded yet. Reported by katla on Discord.
- **Pictures of hidden items survive an update.** Each update threw them away, so hidden items showed app icons until you captured them again. Thaw now keeps them and replaces each one the next time it can take a new picture.
- **Layout keeps your selection when a move is refused or changes nothing.**
- **A chosen icon now shows.** Choose Icon kept showing Thaw's picture of the item. Automatic goes back to the picture.
- **Items that show up late after a restart go back to their place** instead of staying next to Thaw's icon. By @Omoeba in [#1531](https://github.com/thaw-app/Thaw/pull/1531).
- **Opening a hidden item no longer opens the item next to it,** and moves the pointer only when it has to. By @Omoeba in [#1531](https://github.com/thaw-app/Thaw/pull/1531).
- **"Move items that don’t fit into Hidden" moves only the items that don't fit.** On a full menu bar it could move most of your Visible items to Hidden.
- **Items that don't fit stay in Hidden when you change your layout,** instead of all coming back until macOS runs out of room again.
- **Capture Hidden Items says when the menu bar is full,** instead of listing every hidden item as missing a picture.
- **Turning off Automatically rehide also stops hides already on their way.** By @Belligerently in [#1575](https://github.com/thaw-app/Thaw/pull/1575).
- **Closing hidden items stops every section's hide timer,** so an old countdown can't close items you reveal later. By @Belligerently in [#1571](https://github.com/thaw-app/Thaw/pull/1571).
- **Items you reopen with a shortcut no longer close because of an earlier click elsewhere.**
- **Switching apps no longer hides items you've revealed when you move the pointer back** to the menu bar or the Thaw Bar before they close. By @Belligerently in [#1628](https://github.com/thaw-app/Thaw/pull/1628).
- **A cancelled click no longer opens the item, leaves the pointer on it or waits for the pointer to stop.** Partly by @Belligerently in [#1578](https://github.com/thaw-app/Thaw/pull/1578).
- **Thaw drops far fewer clicks on menu bar items while an app is frozen.** By @Belligerently in [#1580](https://github.com/thaw-app/Thaw/pull/1580).
- **Thaw no longer crashes when two Apple items swap places while one is briefly unnamed.** By @Belligerently in [#1576](https://github.com/thaw-app/Thaw/pull/1576).
- **Native hiding no longer mixes visible items in with hidden ones after an app launches.** By @camguillory.
- **Notes in the layout editor's right-click menu are dimmed,** so they don't look like commands.
- **Items with a blank name get their picture taken.**
- **Layout picks up new items when macOS leaves out Thaw's own icon,** and QQ and WeChat keep one item each. Reported by @Mujun05 in [#1449](https://github.com/thaw-app/Thaw/issues/1449) and fixed in [#1450](https://github.com/thaw-app/Thaw/pull/1450).
- **Capture Hidden Items no longer lists a kept picture as missing** when macOS rebuilds the menu bar. Fixed by @Belligerently in [#1448](https://github.com/thaw-app/Thaw/pull/1448).
- **An Apple item that Thaw replaces, such as AirDrop, no longer shows twice** in Layout and the Thaw Bar.
- **Thaw's icon can be moved again, and items stop shuffling,** on Macs where macOS ignored where Thaw put its icon and dividers.
- **Pictures of hidden items fit again after you narrow the menu bar spacing.** By @Omoeba in [#1620](https://github.com/thaw-app/Thaw/pull/1620).
- **An icon that got much narrower gets its new picture,** such as one that stops showing text. By @Omoeba in [#1620](https://github.com/thaw-app/Thaw/pull/1620).
- **A cut-off picture no longer replaces a good one** that Thaw loaded from disk. By @Omoeba in [#1620](https://github.com/thaw-app/Thaw/pull/1620).
- **A hidden item's picture is no longer taken while its icon is still sliding in.** A cut-off one is left out and the item keeps the picture it had.
- **Thaw stops retrying a picture that keeps failing.** An item whose picture fails on every refresh is now set aside for 30 seconds.
- **An app Thaw hides to make room keeps its picture.** It was thrown away on every refresh, so the Thaw Bar showed the app's icon instead.

#### Thaw Bar

- **Showing a section while the Thaw Bar is open no longer hides it early.**
- **The Thaw Bar keeps hidden items' pictures after macOS warns that memory is low,** instead of showing app icons until they were captured again. Reported by @na-zar in [#1606](https://github.com/thaw-app/Thaw/issues/1606).
- **App menus keep their place when Always Hidden opens in the Thaw Bar,** and Hidden no longer stays expanded behind the panel.
- **One click on Thaw's icon works** when double-click opens Always Hidden and macOS's double-click speed is slow. Reported by @bortolatto-creator in [#1492](https://github.com/thaw-app/Thaw/issues/1492).
- **A long click on a Thaw Bar item opens it,** and the arrow keys move the highlight at once.
- **The preview shows what the bar shows,** and each display uses its own hover and scroll setting.
- **The Thaw Bar no longer resizes and repositions itself many times a second** while the pointer moves over it.
- **The Thaw Bar settings stay available when only Always Hidden uses the bar,** and the preview shows that section. By @doublezz10 in [#1566](https://github.com/thaw-app/Thaw/pull/1566).
- **The template has the Open Always Hidden in the Thaw Bar switch,** as each display does.
- **App icons in the Thaw Bar match the size** of the item pictures beside them.
- **Thaw stops using the Thaw Bar once macOS's overflow arrow is gone,** also while Thaw's Settings is open.

#### Spaces and profiles

- **A `thaw://apply-profile` link no longer applies a profile** while Profiles is turned off.
- **The profile preview shows what your items look like,** with Layout's pictures and system symbols.
- **Renaming or duplicating an old profile no longer starts turning Always Hidden off** on the next apply or Space switch.
- **Undo is cleared when a profile applies,** so ⌘Z can't write one profile's old order into another's layout.
- **Spaces settings stay after Thaw quits,** and a Space's own look survives a logout.
- **Editing the look in a Space with its own look changes that Space.**
- **Applying a profile keeps shortcuts added since it was saved,** and a new one saved with Always Hidden off turns it off. Older profiles still only turn it on.
- **Export All includes scripts and shortcuts,** and a profile's preview lists everything it changes.
- **Undoing a new or duplicated profile keeps the profile you're on.** By @Belligerently in [#1487](https://github.com/thaw-app/Thaw/pull/1487).
- **Thaw's list of Spaces updates when a display connects or disconnects.**
- **Switching Spaces on a second display right after the first is no longer missed.**
- **A Space indicator that could not start is fully turned off,** so turning it on again starts clean.
- **thaw:// reports every per-display setting,** including for a disconnected display.
- **Use Template copies the Always Hidden only choice too.**
- **A profile applied as Thaw starts keeps its order** when some items show up late. By @Omoeba in [#1531](https://github.com/thaw-app/Thaw/pull/1531).
- **A profile action that arrives after that profile was removed no longer clears another profile’s display or Space association.** By @Belligerently in [#1555](https://github.com/thaw-app/Thaw/pull/1555).
- **Importing profiles no longer assigns one shortcut twice.** By @Belligerently in [#1556](https://github.com/thaw-app/Thaw/pull/1556).
- **Undoing a profile's deletion restores its apply shortcut,** unless another profile took it. By @Belligerently in [#1557](https://github.com/thaw-app/Thaw/pull/1557).
- **An apply shortcut you clear stays cleared through undo and redo.**
- **Profile previews no longer list display changes that won't happen.** By @Belligerently in [#1572](https://github.com/thaw-app/Thaw/pull/1572).
- **Reset all settings also clears menu bar looks saved for single Spaces.** By @Belligerently in [#1579](https://github.com/thaw-app/Thaw/pull/1579).
- **Applying a profile keeps your menu bar spacing,** including spacing set with a thaw:// link. Partly fixed by @Omoeba in [#1451](https://github.com/thaw-app/Thaw/pull/1451).

#### Search

- **⌘E during a rename keeps the name you're typing,** without a beep. By @doublezz10 in [#1565](https://github.com/thaw-app/Thaw/pull/1565).
- **Search shortcuts no longer act on an item when the key is meant for another window.** By @Belligerently in [#1570](https://github.com/thaw-app/Thaw/pull/1570).
- **Search shows an item's new name at its next refresh.** By @Belligerently in [#1573](https://github.com/thaw-app/Thaw/pull/1573).

#### Settings

- **Settings search no longer offers pages for modules you turned off.**
- **The Shortcuts page no longer shows an empty Profiles tab** while Profiles is turned off.
- **A search result that jumps to a row which isn't showing no longer flashes that row later.**
- **Hide the menu bar opens Displays on its Spaces tab.**
- **Each permission row has its own search target,** so the jump lands on the one you picked.
- **Log rotation rows are left out of search while diagnostic logging is off,** since the rows aren't there.
- **The Swap Bar stays off** after an upgrade from a version that called it the Transport Bar.
- **Simple Mode mentions double-clicking Thaw's icon only while that shortcut is on.**
- **Show Samples turns on as soon as a capture sample is saved.**
- **Buttons in Settings are all one height.**
- **The Logs and Item list buttons in Tools no longer look turned off.**
- **About's update rows have the same separators as the other pages.**
- **App language shows System Default** when you haven't picked a language.
- **Recording a shortcut stops when you leave its page,** and Shift-Escape cancels it.
- **The Settings window no longer shrinks** right after it opens.

#### Other

- **`thaw://release-item?bundle=` lets go of every item of that app the sender holds.**
- **Smart rehide no longer skips a click outside the menu bar** while the Thaw icon has no window yet.
- **Smart rehide no longer hides items you just revealed** while it checks for an open menu.
- **Thaw's memory no longer jumps by about 50 MB** each time you switch apps or show a section with a menu bar shape, tint or shadow on.
- **The Thaw Bar preview in Settings no longer holds about 60 MB** for a picture of your wallpaper.
- **Thaw restarts itself once when macOS refuses its Accessibility reads at login,** instead of staying unable to see other apps' menu bar items.
- **The widget icon is redrawn only when what it shows changes,** which cuts the Widgets module's memory and processor use.
- **Turning "Show release notes after an update" off keeps the window closed** after Thaw updates.
- **A Mac without a battery draws its widget icon in the menu bar's own ink** instead of as a fixed grey picture.
- **Reset Thaw also puts back the widgets switch, the recording alert position and Remember last search,** and forgets a few remembered choices.
- **The Widgets and Scripts windows open at full size.**
- **The capsule border comes back after the Mac wakes.**
- **Reduce Motion keeps short fades** and no longer pauses the notch panel.
- **Setup names the permission it's waiting for** and what you give up without Accessibility.
- **Diagnostic logs no longer warn on every layout pass.**
- **Reset Thaw no longer brings old item pictures back** when a window opens right after it.
- **Setup's checkmark bounces when you grant a permission,** not each time the page opens.
- **Turning diagnostic logging off no longer leaves a new log file open.**
- **Show Emoji & Symbols in Thaw's Input menu opens the viewer.** Reported by @Macador in [#1518](https://github.com/thaw-app/Thaw/issues/1518).
- **What's New opens on the version you have installed,** not the newest release.
- **Closing What's New or a Settings page no longer leaks a little memory each time.**
- **The Split shape shrinks back sooner after hiding.**
- **Zen Mode stays off when you turn it off during a screen share or call,** until the share or call ends. By @Belligerently in [#1577](https://github.com/thaw-app/Thaw/pull/1577).
- **The CPU widget no longer crashes after about 248 days of uptime.** By @Belligerently in [#1581](https://github.com/thaw-app/Thaw/pull/1581).
- **Screenshots no longer show the Finder menus you hid** on the desktop.
- **Links in the release notes open only over https,** and a Wi-Fi sign-in page can't replace your saved release notes.
- **Thaw's Time Machine icon keeps updating** when Time Machine stops answering.
- **Option-right-click on empty menu bar space opens Thaw's menu.** On macOS 27.2 a plain right-click there opens Apple's menu instead.

### Thanks

- @Omoeba stopped the test suite from resetting your Mac's menu bar spacing ([#1533](https://github.com/thaw-app/Thaw/pull/1533)).
- @elior-esh took on the November review in [#1529](https://github.com/thaw-app/Thaw/issues/1529). They documented every `thaw://` action and setting ([#1532](https://github.com/thaw-app/Thaw/pull/1532)), added tests for the Profiles pages, tips and widgets ([#1538](https://github.com/thaw-app/Thaw/pull/1538), [#1539](https://github.com/thaw-app/Thaw/pull/1539), [#1541](https://github.com/thaw-app/Thaw/pull/1541), [#1542](https://github.com/thaw-app/Thaw/pull/1542), [#1546](https://github.com/thaw-app/Thaw/pull/1546), [#1548](https://github.com/thaw-app/Thaw/pull/1548)) and tidied the code behind them ([#1544](https://github.com/thaw-app/Thaw/pull/1544), [#1545](https://github.com/thaw-app/Thaw/pull/1545)). They also fixed six weak tests ([#1550](https://github.com/thaw-app/Thaw/pull/1550)), moved the Layout list's checkbox sweep out of its page ([#1551](https://github.com/thaw-app/Thaw/pull/1551)), fuzzed a missing `thaw://` route ([#1552](https://github.com/thaw-app/Thaw/pull/1552)), ran each package's tests in CI ([#1553](https://github.com/thaw-app/Thaw/pull/1553)) and tested the Displays pages ([#1561](https://github.com/thaw-app/Thaw/pull/1561), [#1564](https://github.com/thaw-app/Thaw/pull/1564)).
- @doublezz10 added isolated previews for the Visibility settings and documented them ([#1567](https://github.com/thaw-app/Thaw/pull/1567), [#1568](https://github.com/thaw-app/Thaw/pull/1568)).
- @Belligerently made the accessibility read test independent of timing ([#1574](https://github.com/thaw-app/Thaw/pull/1574)) and tested the Settings pages ([#1582](https://github.com/thaw-app/Thaw/pull/1582), [#1584](https://github.com/thaw-app/Thaw/pull/1584), [#1586](https://github.com/thaw-app/Thaw/pull/1586), [#1587](https://github.com/thaw-app/Thaw/pull/1587)).

## [3.0.0-alpha.14] - 2026-11-14

**macOS 27 only · Build 125**

Layout gets a pop-out window and undo for every edit, search becomes Floe's launcher, and Settings fills its gaps.

> [!TIP]
> If you'd like to help, [#1529](https://github.com/thaw-app/Thaw/issues/1529) lists work that's ready to pick up. Some of it needs no Swift at all.

### New

- **Pop Out Editor (work in progress).** Opens Layout in a window with every item in a list, a filter, an editor for the selected item and full keyboard control.
- **Every Layout edit can be undone,** with ⌘Z anywhere on the Layout page.
- **Drag down the Layout window's checkboxes to show or hide several items at once.** A dragged row opens a gap where it will land, and the list scrolls at its edges.
- **Trackpad taps for Layout and sliders.** A drag taps as it crosses into another section and when it lands, and the spacing and item size sliders tap at their defaults.
- **The current Space in the menu bar,** in Displays › Spaces.
- **Layout warns when items don't fit or macOS hides Focus,** with a one-click fix for each. Reported by @JosefGvirt in [#1477](https://github.com/thaw-app/Thaw/issues/1477).
- **The widget icon shows real readings** and Bluetooth audio, in a larger size. Suggested by @joaofrgomes in [#1378](https://github.com/thaw-app/Thaw/issues/1378).
- **Thaw 2 settings are back:** Always Hidden only and inline notch overflow in the Thaw Bar, Settings without a Dock icon, and log size and retention. Your Thaw 2 choices carry over.
- **Settings that only worked through links have rows** in Visibility and Layout.
- **Export Logs** zips logs and capture samples for a bug report, in Troubleshooting.
- **Privacy shows the Notifications permission.**
- **Displays lists displays that aren't connected,** and can forget them.
- **Hold Option on Capture Hidden Items to retake every picture.**
- **Release notes can stay closed after an update,** in Privacy.

### Changed

- **Search is Floe's launcher,** grouped by section, with Extended and Compact layouts in Visibility. Detailed and Large become Extended.
- **Settings search goes to the row** and finds each module's switch.
- **Extras is now Modules.**
- **Segmented choices and the tabs in Settings are the system's own control.** The selection is a glass lens you can press and drag across the choices.
- **One name for each section: Visible, Hidden and Always Hidden.**
- **The Thaw Bar has its own switch again,** and so does double-clicking Thaw's icon for Always Hidden. By @malash in [#1339](https://github.com/thaw-app/Thaw/pull/1339).
- **Apply to All Displays asks first.**
- **Reset Thaw clears everything but your layout and profiles,** and Reset permissions forgets the files you picked.
- **Thaw reads a busy menu bar faster,** and profiles and looks follow a Space switch sooner.
- **The Thaw Bar drops in from the menu bar.**
- **Corners sliders show their value,** Square, a percentage or Round, and match the other sliders.
- **Switch to Reduced mode from Troubleshooting,** where Thaw runs as one icon that hides whole apps.
- **The experimental reorder editor is gone.**
- **Zoom is off for now.** ⌘+, ⌘− and the Zoom menu are gone until a zoomed Settings window stops ignoring clicks. Reported in [#1244](https://github.com/thaw-app/Thaw/issues/1244) and [#1265](https://github.com/thaw-app/Thaw/issues/1265).
- **What's New shows its Stable, Beta and Alpha tabs beside the title.**
- **Thaw does less work while the menu bar sits idle.** Unless the menu bar's shape is drawn around the icons, Thaw no longer checks the position of its first visible icon twice a second.

### Fixed

#### Layout and items

- **The Layout window's green button zooms it instead of going full screen,** where only quitting Thaw got you out.
- **The widget icon hides again with the Native hiding method.** It stayed on the menu bar in Hidden and Always Hidden.
- **Native hiding starts again when a hidden app has no entry in System Settings › Menu Bar,** such as one you removed. Reported by @SebastienBn in [#1513](https://github.com/thaw-app/Thaw/issues/1513).
- **Native hiding hides your apps again when macOS puts its list back right after Thaw changed it.** Thaw used to leave every app on the menu bar with a warning. Reported by @macdaddy1944 in [#1501](https://github.com/thaw-app/Thaw/issues/1501).
- **An app you switched back on in System Settings says so in Layout,** instead of saying macOS won't let Thaw switch it off.
- **Undo brings a moved group back whole again.** It used to restore only the batch's ungrouped items.
- **Live item pictures update again when their left part changes,** like right-aligned text getting shorter on an item that keeps its width.
- **Shift and the arrow keys extend the selection down the Layout window's list,** and a Shift-click no longer selects rows a filter hides.
- **Reordering or moving a group, Move to and Move All can be undone,** and so can a same-section drag in a list with groups or folders.
- **A read-only Layout window no longer groups the selection.**
- **The order you drag the menu bar into is pinned,** even when an app is slow to answer Thaw at that moment.
- **Hiding an item from Layout no longer sends Visible items to Always Hidden** after Thaw restarts.
- **Items with a countdown, such as Raycast's calendar, stay put.** Reported by @jasonericsiegel in [#1489](https://github.com/thaw-app/Thaw/issues/1489).
- **Items no longer move at launch** when Thaw can't read the whole bar in time, and your saved layout comes back once the bar settles.
- **Hidden items no longer collapse** right after you point at them.
- **Item pictures are no longer cut off,** including on Macs with a taller menu bar, and f.lux gets its picture.
- **Capture Hidden Items is faster** and counts items Native hiding parks. By @Belligerently in [#1488](https://github.com/thaw-app/Thaw/pull/1488).
- **Layout says when a drag didn't land,** and refused moves point to the right setting.
- **Unresponsive apps show an hourglass,** and switched-off system items show their own symbol.
- **Control-click opens a row's menu in the Layout window's list,** as a right click does.
- **A selection you clear or change right after a move stays that way** instead of jumping back to the moved items.
- **Two same-width items of one app can no longer show each other's picture.**
- **An item with a changing title is recognized after its app restarts,** even when the old copy was still quitting.
- **Capture Hidden Items retakes a picture that is cut off at its left edge,** and a cut-off picture can no longer replace a complete one.
- **Pictures of hidden items survive a restart.** Restarting Thaw could lose all of them. Reported by katla on Discord.
- **Layout keeps your selection when a move is refused or changes nothing.**
- **A chosen icon now shows.** Choose Icon kept showing Thaw's picture of the item. Automatic goes back to the picture.
- **Items that show up late after a restart go back to their place** instead of staying next to Thaw's icon. By @Omoeba in [#1531](https://github.com/thaw-app/Thaw/pull/1531).
- **Opening a hidden item no longer opens the item next to it,** and works the first time after Thaw starts. By @Omoeba in [#1531](https://github.com/thaw-app/Thaw/pull/1531).
- **Opening a hidden item moves the pointer only when it has to,** and clicking an item is faster. By @Omoeba in [#1531](https://github.com/thaw-app/Thaw/pull/1531).
- **"Move items that don’t fit into Hidden" moves only the items that don't fit.** On a full menu bar it could move most of your Visible items to Hidden.
- **Capture Hidden Items says when the menu bar is full,** instead of listing every hidden item as missing a picture.
- **Turning off Automatically rehide also stops hides already on their way.** By @Belligerently in [#1575](https://github.com/thaw-app/Thaw/pull/1575).
- **Closing hidden items stops every section's hide timer,** so an old countdown can't close items you reveal later. By @Belligerently in [#1571](https://github.com/thaw-app/Thaw/pull/1571).
- **Items you reopen with a shortcut no longer close because of an earlier click elsewhere.**
- **A cancelled click no longer opens the item or leaves the pointer on it.** By @Belligerently in [#1578](https://github.com/thaw-app/Thaw/pull/1578).
- **Thaw drops far fewer clicks on menu bar items while an app is frozen.** By @Belligerently in [#1580](https://github.com/thaw-app/Thaw/pull/1580).
- **Thaw no longer crashes when two Apple items swap places while one is briefly unnamed.** By @Belligerently in [#1576](https://github.com/thaw-app/Thaw/pull/1576).
- **Native hiding no longer mixes visible items in with hidden ones after an app launches.** By @camguillory.
- **Item pictures refresh every few seconds instead of every second,** so macOS's screen recording indicator no longer stays on while Layout is open.

#### Thaw Bar

- **App menus keep their place when Always Hidden opens in the Thaw Bar,** and Hidden no longer stays expanded behind the panel.
- **One click on Thaw's icon works** when double-click opens Always Hidden and macOS's double-click speed is slow. Reported by @bortolatto-creator in [#1492](https://github.com/thaw-app/Thaw/issues/1492).
- **A long click on a Thaw Bar item opens it,** and the arrow keys move the highlight at once.
- **The preview shows what the bar shows,** and each display uses its own hover and scroll setting.
- **The Thaw Bar no longer resizes and repositions itself many times a second** while the pointer moves over it.
- **The Thaw Bar settings stay available when only Always Hidden uses the bar,** and the preview shows that section. By @doublezz10 in [#1566](https://github.com/thaw-app/Thaw/pull/1566).
- **The template has the Open Always Hidden in the Thaw Bar switch,** as each display does.

#### Spaces and profiles

- **The profile preview shows what your items look like,** with Layout's pictures for items in the menu bar and symbols for Wi-Fi, Clock and other system items.
- **Renaming or duplicating an old profile no longer starts turning Always Hidden off** on the next apply or Space switch.
- **Undo is cleared when a profile applies,** so ⌘Z can't write one profile's old order into another's layout.
- **Spaces settings stay after Thaw quits,** and a Space's own look survives a logout.
- **Editing the look in a Space with its own look changes that Space.**
- **Applying a profile keeps shortcuts added since it was saved,** and a new one saved with Always Hidden off turns it off. Older profiles still only turn it on.
- **Export All includes scripts and shortcuts,** and a profile's preview lists everything it changes.
- **Undoing a new or duplicated profile keeps the profile you're on.** By @Belligerently in [#1487](https://github.com/thaw-app/Thaw/pull/1487).
- **Thaw's list of Spaces updates when a display connects or disconnects.**
- **Switching Spaces on a second display right after the first is no longer missed.**
- **A Space indicator that could not start is fully turned off,** so turning it on again starts clean.
- **Reset Thaw also forgets a Space choice made before macOS listed that Space.**
- **Profile previews show current item pictures** after the layout changes.
- **Spacing set with a thaw:// link is saved to your profile,** so applying it no longer puts the old spacing back.
- **thaw:// reports every per-display setting.** A disconnected display now lists its item size, spacing and Always Hidden only choice, and the Thaw Bar location lists all five places.
- **Use Template copies the Always Hidden only choice too.**
- **A profile applied as Thaw starts keeps its order** when some items show up late. By @Omoeba in [#1531](https://github.com/thaw-app/Thaw/pull/1531).
- **A profile action that arrives after that profile was removed no longer clears another profile’s display or Space association.** By @Belligerently in [#1555](https://github.com/thaw-app/Thaw/pull/1555).
- **Importing profiles no longer assigns one shortcut twice.** By @Belligerently in [#1556](https://github.com/thaw-app/Thaw/pull/1556).
- **Undoing a profile's deletion restores its apply shortcut,** unless another profile took it. By @Belligerently in [#1557](https://github.com/thaw-app/Thaw/pull/1557).
- **An apply shortcut you clear stays cleared through undo and redo.**
- **Profile previews no longer list display changes that won't happen.** By @Belligerently in [#1572](https://github.com/thaw-app/Thaw/pull/1572).
- **Reset all settings also clears menu bar looks saved for single Spaces.** By @Belligerently in [#1579](https://github.com/thaw-app/Thaw/pull/1579).

#### Search

- **With Compact search showing only its field, keys no longer act on a row you can't see.** The arrow keys move the cursor in the field.
- **A wrong letter no longer clears what you typed,** the arrow keys keep working after the menu bar changes, and recent items show once.
- **A failed move from search stays up** and is read aloud.
- **A row is listed once while its item is mid-move,** so the arrow keys don't stall on it.
- **Return and the arrow keys are left to a Japanese or Chinese input method** while it is composing text.
- **A rename ends when its item leaves the search results,** instead of blocking keys until Escape.
- **Tab reaches the search buttons** after the last section, and Shift-Tab before the first.
- **⌘E during a rename keeps the name you're typing,** without a beep. By @doublezz10 in [#1565](https://github.com/thaw-app/Thaw/pull/1565).
- **Search shortcuts no longer act on an item when the key is meant for another window.** By @Belligerently in [#1570](https://github.com/thaw-app/Thaw/pull/1570).
- **Search shows an item's new name at its next refresh.** By @Belligerently in [#1573](https://github.com/thaw-app/Thaw/pull/1573).

#### Settings

- **A search result that jumps to a row which isn't showing no longer flashes that row later.**
- **Hide the menu bar opens Displays on its Spaces tab.**
- **Each permission row has its own search target,** so the jump lands on the one you picked.
- **Log rotation rows are left out of search while diagnostic logging is off,** since the rows aren't there.
- **The Swap Bar stays off** after an upgrade from a version that called it the Transport Bar.
- **Simple Mode mentions double-clicking Thaw's icon only while that shortcut is on.**
- **Show Samples turns on as soon as a capture sample is saved.**
- **Buttons in Settings are all one height.** The button groups on About and Tools and the filled buttons were taller, and the buttons on Displays and the Thaw Bar page were smaller.
- **The Logs and Item list buttons in Tools no longer look turned off.**
- **About's update rows have the same separators as the other pages.**

#### Other

- **The widget icon is redrawn only when what it shows changes,** which cuts the Widgets module's memory and processor use.
- **With the Native hiding method, Thaw no longer watches every click and drag for a press on the clock.** Only Standard needs that.
- **Turning "Show release notes after an update" off keeps the window closed** after Thaw updates.
- **A Mac without a battery draws its widget icon in the menu bar's own ink** instead of as a fixed grey picture.
- **Reset Thaw also puts back the widgets switch, the recording alert position and Remember last search,** and forgets what it checked about your allowed apps.
- **The Widgets and Scripts windows open at full size.**
- **The capsule border comes back after the Mac wakes.**
- **Reduce Motion keeps short fades** and no longer pauses the notch panel.
- **Setup names the permission it's waiting for** and what you give up without Accessibility.
- **Diagnostic logs no longer warn on every layout pass.**
- **Reset Thaw no longer brings old item pictures back** when a window opens right after it.
- **Setup's checkmark bounces when you grant a permission,** not each time the page opens.
- **Turning diagnostic logging off no longer leaves a new log file open.**
- **Restarting Thaw keeps saved item pictures** it hadn't loaded yet.
- **Show Emoji & Symbols in Thaw's Input menu opens the viewer.** Reported by @Macador in [#1518](https://github.com/thaw-app/Thaw/issues/1518).
- **What's New opens on the version you have installed,** not the newest release.
- **Closing What's New or a Settings page no longer leaks a little memory each time.**
- **The Split shape shrinks back sooner after hiding.** Once the hidden icons were gone, the shape around the icons could stay stretched for a second or two with nothing in it. It now shrinks as soon as the menu bar has settled.
- **Zen Mode stays off when you turn it off during a screen share or call,** until the share or call ends. By @Belligerently in [#1577](https://github.com/thaw-app/Thaw/pull/1577).
- **The CPU widget no longer crashes after about 248 days of uptime.** By @Belligerently in [#1581](https://github.com/thaw-app/Thaw/pull/1581).

### Thanks

- @Omoeba stopped the test suite from resetting your Mac's menu bar spacing ([#1533](https://github.com/thaw-app/Thaw/pull/1533)).
- @elior-esh took on the November review in [#1529](https://github.com/thaw-app/Thaw/issues/1529). They documented every `thaw://` action and setting ([#1532](https://github.com/thaw-app/Thaw/pull/1532)), added tests for the Profiles pages, tips and widgets ([#1538](https://github.com/thaw-app/Thaw/pull/1538), [#1539](https://github.com/thaw-app/Thaw/pull/1539), [#1541](https://github.com/thaw-app/Thaw/pull/1541), [#1542](https://github.com/thaw-app/Thaw/pull/1542), [#1546](https://github.com/thaw-app/Thaw/pull/1546), [#1548](https://github.com/thaw-app/Thaw/pull/1548)) and tidied the code behind them ([#1544](https://github.com/thaw-app/Thaw/pull/1544), [#1545](https://github.com/thaw-app/Thaw/pull/1545)). They also fixed six weak tests ([#1550](https://github.com/thaw-app/Thaw/pull/1550)), moved the Layout list's checkbox sweep out of its page ([#1551](https://github.com/thaw-app/Thaw/pull/1551)), fuzzed a missing `thaw://` route ([#1552](https://github.com/thaw-app/Thaw/pull/1552)), ran each package's tests in CI ([#1553](https://github.com/thaw-app/Thaw/pull/1553)) and tested the Displays pages ([#1561](https://github.com/thaw-app/Thaw/pull/1561), [#1564](https://github.com/thaw-app/Thaw/pull/1564)).
- @doublezz10 added isolated previews for the Visibility settings and documented them ([#1567](https://github.com/thaw-app/Thaw/pull/1567), [#1568](https://github.com/thaw-app/Thaw/pull/1568)).
- @Belligerently made the accessibility read test independent of timing ([#1574](https://github.com/thaw-app/Thaw/pull/1574)) and tested the Settings pages ([#1582](https://github.com/thaw-app/Thaw/pull/1582), [#1584](https://github.com/thaw-app/Thaw/pull/1584), [#1586](https://github.com/thaw-app/Thaw/pull/1586), [#1587](https://github.com/thaw-app/Thaw/pull/1587)).

## [3.0.0-alpha.13] - 2026-11-05

**macOS 27 only · Build 124**

Scripts, Triggers and Widgets become modules you can switch on and off, and Settings is rebuilt on [ThawUI](https://github.com/thaw-app/ThawUI). Your settings, triggers, scripts and widget design carry over. By @diazdesandi.

### New

- **Modules.** Settings › Extras switches optional parts of Thaw on and off. A module that's off doesn't run and leaves the sidebar. Scripts, Triggers and Widgets come first, and each starts on if you already used it.

### Changed

#### Modules

- **Triggers, Scripts and Widgets run as small apps next to Thaw.** Open each from its page in Settings. The widget icon moved there from Experiments.
- **Profile switches don't wait for a "before switching" script** to finish before the layout changes. Scripts also run for the profile Thaw applies as it starts, and go with a profile you export or copy.

#### Thaw's icon

- **The cube in Thaw's icon is even.** Its top face no longer looks paler than its sides, and the shapes inside it share one flat cream.

#### Settings

- **A new sidebar.** Everyday pages come first, then your modules, then Extras, Privacy and Tools, with About last. The arrow keys move between pages.
- **Extras is a grid of cards,** each with the part's icon, what it does and its switch. Profiles can be turned off there too, and your saved profiles are kept.
- **Some pages moved.** Displays & Spaces is now Displays. Automation became Triggers and Scripts, with thaw:// app permissions on Privacy and switching profiles by display or Space on Profiles. Experiments is gone, and its features sit on the pages they belong to with an Alpha or Beta badge. Old links to these pages still open.
- **Theme: System, Light, Dark or Black,** for Settings and onboarding, in General › Language and theme. Black suits OLED displays and replaces "Black background in dark mode".
- **Fewer glass finishes.** The Effect menu has Glass, with a Tint switch, and a Liquid Glass section with Edge, Sheer, Dim, Invert and Dynamic Glass. Saved looks keep how they looked.
- **The Thaw Bar's own look has a Corners slider,** from square to round, instead of the Rounded corners switch.
- **Every Search style can rename and move items.** The styles are now Detailed, Compact and Large, and all three share the bottom bar: ⌘E renames, ⌘K shows actions and ⌘1 to ⌘3 move an item.
- **Hide items again is one menu** in Simple Mode and Visibility: Never, When I click elsewhere, When I switch apps or a delay.
- **One name for each thing.** Settings and menus now agree, and Alpha and Beta features carry a badge. Reset Positions is now Rebuild Saved Layout, Hide again after is Keep opened items in the menu bar for, and Open hidden items in the menu bar is Show clicked items in the menu bar.
- **The Thaw Bar's Location choices say where it opens,** and shortcuts have their own choice, When opened by a shortcut.
- **Displays has a Template tab** with the Thaw Bar and spacing settings for new displays.
- **Spacing has one warning at the top,** and Layout explains Apple's items in Known macOS 27 limitations.
- **The arrow keys step through What's New and Acknowledgements,** and permission icons line up.

### Fixed

- **App language shows System Default** when you haven't picked a language.
- **Layout and Search show the symbol of Bluetooth and other system items** that Thaw switched off, and one grey placeholder for items Thaw can't identify.
- **Screenshots no longer show the Finder menus you hid** on the desktop.
- **Notes in the layout editor's right-click menu are dimmed,** so they don't look like commands.
- **Links in the release notes open only over https,** and a Wi-Fi sign-in page can't replace your saved release notes.
- **Recording a shortcut stops when you leave its page,** and Shift-Escape cancels it.
- **The Settings window no longer shrinks** right after it opens.
- **App icons in the Thaw Bar match the size** of the item pictures beside them.
- **A cancelled click no longer waits** for the pointer to stop.
- **Items with a blank name get their picture taken.**
- **Thaw's Time Machine icon keeps updating** when Time Machine stops answering.
- **Layout picks up new items when macOS leaves out Thaw's own icon,** and QQ and WeChat keep one item each as their unread count changes. Reported by @Mujun05 in [#1449](https://github.com/thaw-app/Thaw/issues/1449) and fixed in [#1450](https://github.com/thaw-app/Thaw/pull/1450).
- **Applying a profile keeps your menu bar spacing,** at startup and when you change Space or Focus. Fixed by @Omoeba in [#1451](https://github.com/thaw-app/Thaw/pull/1451).
- **Thaw waits for the menu bar to settle before moving items,** while you log in and when the menu bar moves to another display. Fixed by @camguillory in [#1452](https://github.com/thaw-app/Thaw/pull/1452).
- **Capture Hidden Items no longer lists a kept picture as missing** when macOS rebuilds the menu bar. Fixed by @Belligerently in [#1448](https://github.com/thaw-app/Thaw/pull/1448).
- **Option-right-click on empty menu bar space opens Thaw's menu.** On macOS 27.2 a plain right-click there opens Apple's menu instead.

## [3.0.0-beta.6] - 2026-11-03

**macOS 27 only · Build 123**

Fixes for beta 5, two small additions and an alpha setting for the Thaw Bar.

> [!NOTE]
> **On a macOS version before 27.2?**
>
> This beta may have problems there. Some are already known, such as the macOS 27.0.1 full-screen bug; see [Known macOS 27 limitations](https://github.com/thaw-app/Thaw/blob/development/FREQUENT_ISSUES.md#known-macos-27-limitations). If Thaw got slower or less responsive after you updated and it isn't listed there, please [open an issue](https://github.com/thaw-app/Thaw/issues/new/choose) with your macOS version and a diagnostic log.

### New

- **Show on hover works on Thaw's icon too.** Rest the pointer on Thaw's icon and your hidden items appear, as they do over an empty part of the menu bar. A click on the icon right after they appear keeps them open. Suggested by @daniilsys in [#1431](https://github.com/thaw-app/Thaw/issues/1431).
- **Choose how large items are in the Thaw Bar** (alpha). Settings › Thaw Bar has an Item size slider for each display, from 60% to 100% of the items' size in the menu bar. Smaller sizes fit more items in a row. The menu bar, Layout and search keep their sizes, and 100%, the default, looks as before. Requested by @mannycastaneda in [#1388](https://github.com/thaw-app/Thaw/issues/1388).
- **A list of every file Thaw keeps.** [Where Thaw keeps its files](https://github.com/thaw-app/Thaw/blob/development/docs/FILE_LOCATIONS.md) says what each one holds and which you can copy to another Mac or keep in a dotfiles repo. Requested by @pikeas in [#1363](https://github.com/thaw-app/Thaw/issues/1363).

### Changed

- **Turning the Thaw Bar on or off is clearer.** Settings › Thaw Bar asks where to show hidden items: In the menu bar, In the Thaw Bar, or Always in the menu bar. The text below it says whether the Thaw Bar is on, and the preview's button reads Turn On & Open.
- **Capture Hidden Items leaves good pictures alone.** It now retakes only pictures that are missing or too small to be an icon, since each item it shows on the menu bar is another chance at a worse picture. Hold Option when you click it to retake every picture. It also waits for an icon to hold still a little longer before taking its picture, and keeps the picture it has over a new one where the icon is drawn much smaller, as it is while it grows back in. With Native hiding it no longer skips items that macOS moves after showing them: it waits for them where they end up. It leaves out Bluetooth, Wi-Fi and the other items Thaw hides by switching them off in Control Center, since showing them for a picture never draws them, so a capture is quicker.
- **Stable and beta updates reach Macs in stages.** Thaw offers a new version to a few Macs at a time, so a bad update can be stopped before it reaches everyone. Your Mac can get it up to two days after it comes out, and checking for updates yourself finds it right away.
- **Pull requests get a security review from Strix,** an AI security testing tool, when they open. It adds to the checks we already run, and maintainers decide what to fix. The [security assurance case](https://github.com/thaw-app/Thaw/blob/development/docs/ASSURANCE_CASE.md#7-evidence-pointers) lists it with the rest.

### Fixed

- **One click on empty menu bar space opens or closes the Thaw Bar once.** A single click could open the bar and close it straight away, or close it and open it again, so the click seemed to do nothing. Double-clicking for Always Hidden items works as before. Reported by @RonenMars in [#1440](https://github.com/thaw-app/Thaw/issues/1440).
- **Pictures of hidden items are no longer cut off.** Thaw took the picture while revealed icons could still be sliding into place. It now waits until they stop moving, for up to a second more.
- **Capture Hidden Items no longer saves cut-off pictures while Settings is open.** Thaw kept refreshing pictures of the menu bar in the background while Capture Hidden Items showed hidden items one at a time, and could take a picture of one as it slid into place. Those refreshes now wait until Capture Hidden Items is done.
- **Capture Hidden Items counts only what it captured.** The count included older pictures kept after a failed try. It now counts new pictures only, leaves out items with nothing to capture, and names the rest as having no new picture.
- **Capture Hidden Items gets pictures of apps hidden with Native hiding.** Thaw measured such an icon where it sat while hidden, then turned the picture down because the icon had moved. If an icon moves after Thaw measured it, Thaw now measures it again in its new place. The Thaw Bar and Layout take their pictures the same way and get the fix too.
- **Hidden items whose app Thaw couldn't identify open again.** macOS can list a hidden item without the app that owns it, and every way Thaw opens an item needs that app, so clicking one from the Thaw Bar or Search did nothing and the pointer disappeared for a moment. Thaw now finds the app from the app ID stored with the item. Reported in [#1119](https://github.com/thaw-app/Thaw/issues/1119).
- **Hidden items keep their pictures.** Thaw hides Bluetooth, Wi-Fi and Sound by turning off their Control Center modules, so it can't show them again to take a new picture. A picture taken before you hid one was thrown away after 10 minutes, and the item showed a placeholder. Pictures of hidden items now last until Thaw has been closed for a week.
- **Bluetooth and other system items show their own symbol when Thaw has no picture of them.** Thaw hides Bluetooth, Wi-Fi and Sound by switching them off, so it can't photograph one it has no picture of yet. Instead of a generic placeholder, each now shows its own symbol until Thaw has a picture.
- **Hidden icons no longer shuffle each time you show them with Native hiding.** macOS puts the apps back where it remembers them, and Thaw tried to move each one, which macOS ignored. Thaw now leaves them where macOS puts them. It also stops retrying any icon macOS refused to move until something changes, such as your layout or display.
- **Visible icons, Thaw's own included, no longer disappear after you put something in Hidden.** The Always Hidden divider could end up among your visible icons, and everything left of it was hidden. Thaw now moves the divider back left of your Hidden items. Reported by @DoNotResuscitate in [#1329](https://github.com/thaw-app/Thaw/issues/1329).
- **iStat Menus Weather and Time items keep their place.** Thaw tells iStat items apart by their titles. The Weather title changes with the conditions, and the Time title changes between AM and PM and every month. Each change made Thaw treat the item as new, so it snapped back after you moved it. Thaw now leaves those words out when it names the item. An item with your connected devices in its title, such as Battery, can still lose its place. Reported by @crimsonsunset in [#1445](https://github.com/thaw-app/Thaw/issues/1445).
- **An app hidden with Native hiding stays hidden after you move it back.** Moving an app's icon out of Hidden and back could leave some of its items in Visible. The app doesn't draw them, so Layout doesn't show them, but they kept the whole app in the menu bar. Moving an app's icon between sections now takes those items along. If an app is stuck in the menu bar this way, move its icon to Visible and back to Hidden.
- **Thaw's widget keeps its place.** Thaw named the widget by its readings, so each change in battery or Wi-Fi strength made it a new item. A drop next to it could land somewhere else, and its position wasn't kept. The widget now has a fixed name, and its saved position carries over.
- **Notion Calendar keeps its place.** Its menu bar item shows the next event and the minutes left, such as "Standup · 13 m left", and has no title between events. Each change made it a new item. Thaw now treats every Notion Calendar title as the same item.

## [3.0.0-beta.5] - 2026-11-01

**macOS 27 only · Build 122**

> [!NOTE]
> **Contributing is easier now**
>
> [AGENTS.md](https://github.com/thaw-app/Thaw/blob/development/AGENTS.md) tells AI coding agents, and the people using them, how to contribute to Thaw. [CODING_STANDARDS.md](https://github.com/thaw-app/Thaw/blob/development/docs/CODING_STANDARDS.md) says how code and text are written here. Read both before you open a pull request, whether you write the change yourself or with an agent.
>
> If an AI helps with your change, see the [AI-assisted contributions](https://github.com/thaw-app/.github/blob/main/.github/CONTRIBUTING.md#ai-assisted-contributions) section of our contribution guidelines first: you stay responsible for the change and must be able to explain it, and the tool's terms have to let you contribute its output.

> [!IMPORTANT]
> **On the Alpha channel? Read this before the next update.**
>
> Alpha 13 reworks a lot of Thaw, including Settings zoom and the new modules for scripts, triggers and widgets, and it's likely to crash more than usual.
>
> To skip it for now, go to Settings › About and set Update channel to Beta. You'll stay on beta 5 and can switch back when you're ready. If you'd like to help test, stay on Alpha, and please send logs from any crashes.

This beta has every fix from alpha.11, alpha.12 and the alpha.12.1 hotfix. Most of them keep menu bar items where you put them, or tighten which apps can use thaw:// links.

### New

- **Capture hidden items on request.** Settings › Layout has a button, next to Pop Out Editor, that takes new pictures of your Hidden and Always Hidden items and says which ones it couldn't get. It also works with the Native hiding method, where icons can move while it runs. By @diazdesandi. Related: [#1437](https://github.com/thaw-app/Thaw/issues/1437).
- You can skip menu bar visibility recovery when a removed app blocks it. Thaw keeps the recovery records as backups and leaves Native hiding off.
- **Settings can use a pure black background in dark mode.** Turn on "Black background in dark mode" in General if you have an OLED display. Light mode looks the same as before, and the sidebar, toolbar and rows keep their glass.

### Changed

- **The buttons in Appearance > Advanced and the Click, Hover and Scroll switches in Visibility match the rest of Settings.** In [#1429](https://github.com/thaw-app/Thaw/pull/1429).
- **Thaw no longer moves your pointer to reorder menu bar items.** When macOS declines a move, the item stays where it is. Before, Thaw dragged it with a simulated mouse drag, which could leave the pointer or the item stuck. By @camguillory in [#1418](https://github.com/thaw-app/Thaw/pull/1418).
- **thaw:// links are stricter about who they trust.** A sender's developer team counts only when Apple vouches for it. An app signed some other way is approved by its own signature, so it can't claim a trusted team. Replies go only to the app that asked, checked by its signature. Before, any app that handled the same link could receive them. In Reduced Mode, thaw://hide-app and thaw://show-app need an app you allowed, since they change which apps stay hidden. thaw://toggle-hidden still works for anyone.
- **The known macOS 27 limitations are in the Hiding section now,** behind an info button next to the hiding method, instead of a card at the top of Layout.
- **thaw://proxy-press needs settings access and an app you allowed,** like thaw://set, since it presses another app's menu bar item.
- **thaw://toggle-thawbar needs settings access,** like thaw://set and thaw://toggle, since it saves a setting.
- **thaw://dump-items needs settings access, and reports back only to the app that asked.** It no longer opens web links.
- **An imported profile arrives with "Ask before restarting" on,** and Thaw refuses a file with more than 100 profiles.
- **thawctl get says it can't return a value** instead of sending a request whose reply goes nowhere. Read settings from the ThawCtl app or your own app's callback.
- **One "Hidden items" picker replaces the "Use Thaw Bar" and "Always show hidden items" switches.** Choose On click, Thaw Bar or Always shown for each display and for the global template. Your saved choice carries over, and thaw://set works as before.

### Fixed

- **Thaw no longer tries to move or hide tray icons listed as `explorer.exe`,** which come from Windows apps in CrossOver and Wine. macOS reports no app identity for them, and hiding depends on one, so Layout keeps them in Visible. With the Standard hiding method, macOS may not draw them at all. Reported by @promarcel in [#1310](https://github.com/thaw-app/Thaw/issues/1310).
- **Opening the Thaw Bar or Layout no longer keeps revealing an item that failed to capture.** It gets another try after a short wait, or when you click Capture Hidden Items. In [#1429](https://github.com/thaw-app/Thaw/pull/1429).
- **Turning off Replace Control Center items gives Focus and the other Control Center items back.** With New Items set to Hidden, Thaw filed each replacement there as a new icon. Turning the option off then left the original in Hidden too, so while Thaw ran, Focus stayed off the bar and its System Settings switch stayed off. A replacement now stays where the original was, and turning the option off puts the original back. Reported by @RonenMars in [#1435](https://github.com/thaw-app/Thaw/issues/1435).
- **No darker strip beside the notch while Thaw takes pictures of hidden icons.** The cover over that part of the bar painted Thaw's tint even with no menu bar shape, where the bar itself doesn't show it. Reported by @ztm-njau in [#1438](https://github.com/thaw-app/Thaw/issues/1438).
- **Two Live Activities from one app keep their pictures.** They share a name, so Thaw couldn't tell them apart and erased the picture on every refresh. It now tells them apart by position. In [#1429](https://github.com/thaw-app/Thaw/pull/1429).
- **Taking pictures of menu bar items no longer captures your whole display.** Thaw now reads only the menu bar's own window, which should stop protected video from blacking out while Settings or the Thaw Bar is open. It captures the display only if it can't read that window, and these captures run only in Thaw's separate capture helper. Related: [#1413](https://github.com/thaw-app/Thaw/issues/1413). In [#1429](https://github.com/thaw-app/Thaw/pull/1429).
- **Thaw no longer keeps a picture of what's behind the menu bar.** Instead of refreshing one on a timer, it takes one only when it's about to show hidden items to photograph them, and drops it when the cover goes away. Related: [#1413](https://github.com/thaw-app/Thaw/issues/1413). In [#1429](https://github.com/thaw-app/Thaw/pull/1429).

#### Menu bar order

- **Control Center controls you pinned to the menu bar stay where macOS puts them.** Thaw counted a pinned control such as Screenshot, Timer or Calculator as a Visible item it could move. macOS places those controls itself, so each time you showed your hidden items Thaw shuffled the icons around them for a few seconds and then gave up. Thaw now leaves them to macOS, and Layout says so if you try to move one.
- **Icons Thaw can't read in time stay where they are.** When an app answered Thaw too slowly, its icons were moved next to Thaw's icon, out of Hidden or Always Hidden, and sometimes past Thaw's icon.
- **Icons from an app that is slow to start at login keep their section.** Until the app answers on time, its icons arrive under a placeholder name, and Thaw placed them in Visible as new items. OneDrive calls every icon "OneDrive" until its accounts load, so with Native hiding the whole app showed even when you had hidden it. Thaw now waits for a slow app to answer, and gives each OneDrive icon, left to right, the account you saved it under. Once OneDrive names its accounts, Thaw uses those names. Reported by @michaeljauk in [#1416](https://github.com/thaw-app/Thaw/issues/1416).
- **An icon that publishes no name of its own, like Stats' Disk icon, can be moved again.** Thaw tied it to an old entry left behind by Thaw itself, so it stayed at the far end of the bar and pulled the app's other icons after it.
- **Droppy's menu bar icon can be moved while its player is showing.** Thaw saved the move under an entry macOS doesn't use for that icon, so the icon snapped back.
- **Dragging an item across the Hidden divider moves only that item.** The neighbours the drop pushed along used to change section too, and the item you dragged could stay behind when macOS renewed it during the drag. Fixed by @camguillory in [#1411](https://github.com/thaw-app/Thaw/pull/1411).
- **After a display change, Thaw leaves your items alone while it reads the Hidden divider on the wrong side of the Clock.** It used to move them into Hidden, or save that order as yours. Fixed by @camguillory in [#1407](https://github.com/thaw-app/Thaw/pull/1407).
- Items moved to Hidden by automatic overflow remain available in Layout and the Thaw Bar when Native hiding removes them from the menu bar.
- **Your saved menu bar order holds when icons go missing or overflow.** An icon that briefly disappears keeps its place, icons behind the overflow arrows keep their order while you edit Visible, Always Hidden keeps its items while it's turned off, and items a profile doesn't mention stay where they were.
- **Focus, Sound and other items macOS shows only some of the time go back to their place in your layout when they reappear,** instead of staying where macOS put them. This was one way the Visible order drifted during the day in Automatic arrangement. Reported by @michaeljauk in [#1410](https://github.com/thaw-app/Thaw/issues/1410).
- **Thaw can put your Visible order back when the bar has an item your layout doesn't name yet,** such as Now Playing. That item stays where it is, and the others return to your order. Before, Thaw gave up after three tries. Reported by @michaeljauk in [#1410](https://github.com/thaw-app/Thaw/issues/1410).
- **You can move items to the right of Siri on macOS 27.** macOS doesn't pin Siri, so Thaw no longer treats it as fixed or moves it back to the end.
- **Dragging an item inside Hidden keeps your Always Hidden items in Always Hidden** while that section is turned off.
- **Dropping a Visible item back where it was keeps the saved place of Visible items that are off screen** at that moment.
- **Clock, Control Center and other system items you put in Hidden stay there** after you switch away from Standard hiding and back. Thaw used to forget their place the first time it checked the bar with Standard hiding off.
- **Moving an item no longer pushes its neighbours into Hidden or Always Hidden,** and no longer moves the item you dropped it next to when two items shared a position.
- **Thaw can restore your Visible order after every item in front of the Hidden divider has moved across it.** Before, some items got no place and stayed where they were.

#### Menu bar and appearance

- **The menu bar shape hides when Mission Control opens** and returns when it closes. Fixed by @Belligerently in [#1425](https://github.com/thaw-app/Thaw/pull/1425).
- **Opening a hidden item no longer keeps an auto-hiding menu bar on screen.** Thaw shows the item before pressing it. Fixed by @cnicc in [#1409](https://github.com/thaw-app/Thaw/pull/1409).
- **An app that Native hiding keeps off the menu bar shows its app icon in the Thaw Bar and Layout.** Before, they showed a generic window shape, and Thaw revealed the hidden item to take its picture. Reported by @lucifercraig12345-create in [#1424](https://github.com/thaw-app/Thaw/issues/1424). Fixed by @camguillory in [#1408](https://github.com/thaw-app/Thaw/pull/1408).
- **The Right margin works with the Split shape.** The right half now ends that far from the screen edge, like the left half does with the Left margin. Before, the slider did nothing, and the right half ended close to the Clock's text. Reported by @jaimefordham in [#1412](https://github.com/thaw-app/Thaw/issues/1412).
- **Thaw stays responsive when the app in front stops answering.** When Thaw reads where that app's menus end, it now stops waiting after a moment.
- **Thaw no longer quits when a group folder's icon briefly has no window.** On macOS 27 that happens after the menu bar rearranges, and Thaw read the placeholder number macOS gives such an icon as a window ID. Reported by @perlytiara in [#1397](https://github.com/thaw-app/Thaw/issues/1397).
- **Timed rehide hides the section again even if you don't move the pointer** after showing it with a shortcut or a click.
- **A system item's stand-in turned off while it was starting no longer keeps running.**
- **The Thaw Bar draws an app's icon at menu bar size** when it has no picture of the item yet, instead of nearly twice the height of the icons around it on a notched display. Reported by @eisaias2000 in [#1401](https://github.com/thaw-app/Thaw/issues/1401).
- **Search lists the same items as Layout,** including hidden items macOS isn't drawing at the moment, and no longer lists items from apps you quit.
- **The screen recording indicator no longer blinks on and off during full-screen video.** Thaw re-read the strip behind the menu bar every 20 seconds, which macOS counts as recording the video. It now skips that while the bar is hidden, and reads again only when a window under the bar moved. Reported by @edhinnig in [#1413](https://github.com/thaw-app/Thaw/issues/1413).

#### Profiles and icons

- **Updating all of a profile's settings and layout keeps its pre/post scripts.** Fixed by @Belligerently in [#1423](https://github.com/thaw-app/Thaw/pull/1423).
- **A profile whose saved file is missing can be removed from the list.** Fixed by @Belligerently in [#1420](https://github.com/thaw-app/Thaw/pull/1420).
- **A large picture chosen as an item's icon is saved at icon size.** Before, Thaw kept the whole picture in its settings.
- **A shortcut with an impossible key code no longer makes Thaw quit,** when a profile with one is applied or at the next launch. Thaw skips that shortcut.
- **Another app can't switch your profile by pretending a Focus started or ended.** Thaw checks the Focus state itself before it switches.
- **Applying a profile no longer restarts menu bar apps without asking.** With spacing set to ask first, the Profiles pane asks, and a profile applied from the menu, a shortcut, Shortcuts, a link, a Focus or a Space saves its spacing for when the apps next start.
- **The profile preview warns that applying will restart menu bar apps** when the profile has its own spacing for the display you're on.
- **The profile preview shows when a profile only reorders items in a section,** instead of saying nothing would change.
- **When a Focus ends, Thaw switches to the current Space's profile** if it has one, as it does at launch, rather than the display's.
- **A Focus profile stays on when Thaw can't read the Focus state.** Only the system reporting that the Focus ended switches back.

#### thaw:// links and thawctl

- **Relaunch Now can't run commands hidden in the name of the folder Thaw is in.**
- **An app you allowed to use thaw:// links is checked by its own signature,** so another app can't borrow the permission by using the same name. An app allowed without a signing team is asked again when its code changes.
- **thawctl set accepts the key=value form its help shows,** such as `thawctl set showOnHover=true`.
- **An app you add by hand under Automation can use thaw:// links.** It's pinned to its own signature, like an app you allow from the prompt, instead of being listed but always refused.
- **`thaw://move-item` answers `notApplied` when the menu bar doesn't take a move to Visible.** It used to answer `moved` once the order was saved. Reported by @michaeljauk in [#1410](https://github.com/thaw-app/Thaw/issues/1410).

#### Recovery and translations

- Restored translations for menu bar controls, appearance, overflow and Zen Mode that had fallen back to English after labels or punctuation changed.
- The recovery warning no longer reports every failed restore as an unreadable Control Center setting.

#### Updates

- **Switching between Alpha and Beta checks for updates right away.** When Settings ran as a separate app, Thaw waited for its next daily check, so you had to press Check for Updates.

### Known issues

- **On macOS 27.0.1, videos in a browser can't go full screen, and the menu bar can stay on screen over full-screen apps.** This is a macOS 27 bug, not one in Thaw. Quitting MenuBarAgent in Activity Monitor fixes it until it comes back. Reported by @deadcoder0904 in [#1404](https://github.com/thaw-app/Thaw/issues/1404).

## [3.0.0-alpha.12.1] - 2026-10-30

**macOS 27 only · Build 120**

A hotfix for alpha.12. Nothing else changed.

### Fixed

- **Control Center controls you pinned to the menu bar stay where macOS puts them.** Thaw counted a pinned control such as Screenshot, Timer or Calculator as a Visible item it could move. macOS places those controls itself, so each time you showed your hidden items Thaw shuffled the icons around them for a few seconds and then gave up. Thaw now leaves them alone, and Layout tells you to hold ⌘ and drag the control in the menu bar instead.

## [3.0.0-alpha.12] - 2026-10-30

**macOS 27 only · Build 119**

> [!NOTE]
> **Contributing is easier now**
>
> [AGENTS.md](https://github.com/thaw-app/Thaw/blob/development/AGENTS.md) tells AI coding agents, and the people using them, how to contribute to Thaw. [CODING_STANDARDS.md](https://github.com/thaw-app/Thaw/blob/development/docs/CODING_STANDARDS.md) says how code and text are written here. Read both before you open a pull request, whether you write the change yourself or with an agent.
>
> If an AI helps with your change, see the [AI-assisted contributions](https://github.com/thaw-app/.github/blob/main/.github/CONTRIBUTING.md#ai-assisted-contributions) section of our contribution guidelines first: you stay responsible for the change and must be able to explain it, and the tool's terms have to let you contribute its output.

Most of these fixes keep menu bar items where you put them when an app answers Thaw slowly or renames its icon. The rest tighten who thaw:// links answer to.

### Changed

- **Thaw no longer moves your pointer to reorder menu bar items.** When macOS declines a move, the item stays where it is. Before, Thaw dragged it with a simulated mouse drag, which could leave the pointer or the item stuck. By @camguillory in [#1418](https://github.com/thaw-app/Thaw/pull/1418).
- **thaw:// links are stricter about who they trust.** A sender's developer team counts only when Apple vouches for it. An app signed some other way is approved by its own signature, so it can't claim a trusted team. Replies go only to the app that asked, checked by its signature. Before, any app that handled the same link could receive them. In Reduced Mode, thaw://hide-app and thaw://show-app need an app you allowed, since they change which apps stay hidden. thaw://toggle-hidden still works for anyone.
- **The known macOS 27 limitations are in the Hiding section now,** behind an info button next to the hiding method, instead of a card at the top of Layout.

### Fixed

#### Menu bar order

- **Icons Thaw can't read in time stay where they are.** When an app answered Thaw too slowly, its icons were moved next to Thaw's icon, out of Hidden or Always Hidden, and sometimes past Thaw's icon.
- **Icons from an app that is slow to start at login keep their section.** Until the app answers on time, its icons arrive under a placeholder name, and Thaw placed them in Visible as new items. OneDrive calls every icon "OneDrive" until its accounts load, so with Native hiding the whole app showed even when you had hidden it. Thaw now waits for a slow app to answer, and gives each OneDrive icon, left to right, the account you saved it under. Once OneDrive names its accounts, Thaw uses those names. Reported by @michaeljauk in [#1416](https://github.com/thaw-app/Thaw/issues/1416).
- **An icon that publishes no name of its own, like Stats' Disk icon, can be moved again.** Thaw tied it to an old entry left behind by Thaw itself, so it stayed at the far end of the bar and pulled the app's other icons after it.
- **Droppy's menu bar icon can be moved while its player is showing.** Thaw saved the move under an entry macOS doesn't use for that icon, so the icon snapped back.
- **Dragging an item across the Hidden divider moves only that item.** The neighbours the drop pushed along used to change section too, and the item you dragged could stay behind when macOS renewed it during the drag. Fixed by @camguillory in [#1411](https://github.com/thaw-app/Thaw/pull/1411).
- **After a display change, Thaw leaves your items alone while it reads the Hidden divider on the wrong side of the Clock.** It used to move them into Hidden, or save that order as yours. Fixed by @camguillory in [#1407](https://github.com/thaw-app/Thaw/pull/1407).

#### Menu bar and appearance

- **The menu bar shape hides when Mission Control opens** and returns when it closes. Fixed by @Belligerently in [#1425](https://github.com/thaw-app/Thaw/pull/1425).
- **Opening a hidden item no longer keeps an auto-hiding menu bar on screen.** Thaw shows the item before pressing it. Fixed by @cnicc in [#1409](https://github.com/thaw-app/Thaw/pull/1409).
- **An app that Native hiding keeps off the menu bar shows its app icon in the Thaw Bar and Layout.** Before, they showed a generic window shape, and Thaw revealed the hidden item to take its picture. Reported by @lucifercraig12345-create in [#1424](https://github.com/thaw-app/Thaw/issues/1424). Fixed by @camguillory in [#1408](https://github.com/thaw-app/Thaw/pull/1408).
- **The Right margin works with the Split shape.** The right half now ends that far from the screen edge, like the left half does with the Left margin. Before, the slider did nothing, and the right half ended close to the Clock's text. Reported by @jaimefordham in [#1412](https://github.com/thaw-app/Thaw/issues/1412).
- **Thaw stays responsive when the app in front stops answering.** When Thaw reads where that app's menus end, it now stops waiting after a moment.

#### Profiles and icons

- **Updating all of a profile's settings and layout keeps its pre/post scripts.** Fixed by @Belligerently in [#1423](https://github.com/thaw-app/Thaw/pull/1423).
- **A profile whose saved file is missing can be removed from the list.** Fixed by @Belligerently in [#1420](https://github.com/thaw-app/Thaw/pull/1420).
- **A large picture chosen as an item's icon is saved at icon size.** Before, Thaw kept the whole picture in its settings.

#### Updates

- **Switching between Alpha and Beta checks for updates right away.** When Settings ran as a separate app, Thaw waited for its next daily check, so you had to press Check for Updates.

## [3.0.0-alpha.11] - 2026-10-28

**macOS 27 only · Build 118**

Most of the fixes in this release harden security, and they come from findings in a CodeRabbit deep scan.

### New

- You can skip menu bar visibility recovery when a removed app blocks it. Thaw keeps the recovery records as backups and leaves Native hiding off.
- **Settings can use a pure black background in dark mode.** Turn on "Black background in dark mode" in General if you have an OLED display. Light mode looks the same as before, and the sidebar, toolbar and rows keep their glass.

### Changed

- **thaw://proxy-press needs settings access and an app you allowed,** like thaw://set, since it presses another app's menu bar item.
- **thaw://toggle-thawbar needs settings access,** like thaw://set and thaw://toggle, since it saves a setting.
- **thaw://dump-items needs settings access, and reports back only to the app that asked.** It no longer opens web links.
- **An imported profile arrives with "Ask before restarting" on,** and Thaw refuses a file with more than 100 profiles.
- **thawctl get says it can't return a value** instead of sending a request whose reply goes nowhere. Read settings from the ThawCtl app or your own app's callback.
- **One "Hidden items" picker replaces the "Use Thaw Bar" and "Always show hidden items" switches.** Choose On click, Thaw Bar or Always shown for each display and for the global template. Your saved choice carries over, and thaw://set works as before.

### Fixed

- Restored translations for menu bar controls, appearance, overflow and Zen Mode that had fallen back to English after labels or punctuation changed.
- Items moved to Hidden by automatic overflow remain available in Layout and the Thaw Bar when Native hiding removes them from the menu bar.
- The recovery warning no longer reports every failed restore as an unreadable Control Center setting.
- **Thaw no longer quits when a group folder's icon briefly has no window.** On macOS 27 that happens after the menu bar rearranges, and Thaw read the placeholder number macOS gives such an icon as a window ID. Reported by @perlytiara in [#1397](https://github.com/thaw-app/Thaw/issues/1397).
- **Relaunch Now can't run commands hidden in the name of the folder Thaw is in.**
- **An app you allowed to use thaw:// links is checked by its own signature,** so another app can't borrow the permission by using the same name. An app allowed without a signing team is asked again when its code changes.
- **A shortcut with an impossible key code no longer makes Thaw quit,** when a profile with one is applied or at the next launch. Thaw skips that shortcut.
- **Another app can't switch your profile by pretending a Focus started or ended.** Thaw checks the Focus state itself before it switches.
- **Applying a profile no longer restarts menu bar apps without asking.** With spacing set to ask first, the Profiles pane asks, and a profile applied from the menu, a shortcut, Shortcuts, a link, a Focus or a Space saves its spacing for when the apps next start.
- **The profile preview warns that applying will restart menu bar apps** when the profile has its own spacing for the display you're on.
- **The profile preview shows when a profile only reorders items in a section,** instead of saying nothing would change.
- **Timed rehide hides the section again even if you don't move the pointer** after showing it with a shortcut or a click.
- **A system item's stand-in turned off while it was starting no longer keeps running.**
- **When a Focus ends, Thaw switches to the current Space's profile** if it has one, as it does at launch, rather than the display's.
- **thawctl set accepts the key=value form its help shows,** such as `thawctl set showOnHover=true`.
- **An app you add by hand under Automation can use thaw:// links.** It's pinned to its own signature, like an app you allow from the prompt, instead of being listed but always refused.
- **A Focus profile stays on when Thaw can't read the Focus state.** Only the system reporting that the Focus ended switches back.
- **Your saved menu bar order holds when icons go missing or overflow.** An icon that briefly disappears keeps its place, icons behind the overflow arrows keep their order while you edit Visible, Always Hidden keeps its items while it's turned off, and items a profile doesn't mention stay where they were.
- **The Thaw Bar draws an app's icon at menu bar size** when it has no picture of the item yet, instead of nearly twice the height of the icons around it on a notched display. Reported by @eisaias2000 in [#1401](https://github.com/thaw-app/Thaw/issues/1401).
- **Focus, Sound and other items macOS shows only some of the time go back to their place in your layout when they reappear,** instead of staying where macOS put them. This was one way the Visible order drifted during the day in Automatic arrangement. Reported by @michaeljauk in [#1410](https://github.com/thaw-app/Thaw/issues/1410).
- **Thaw can put your Visible order back when the bar has an item your layout doesn't name yet,** such as Now Playing. That item stays where it is, and the others return to your order. Before, Thaw gave up after three tries. Reported by @michaeljauk in [#1410](https://github.com/thaw-app/Thaw/issues/1410).
- **`thaw://move-item` answers `notApplied` when the menu bar doesn't take a move to Visible.** It used to answer `moved` once the order was saved. Reported by @michaeljauk in [#1410](https://github.com/thaw-app/Thaw/issues/1410).
- **You can move items to the right of Siri on macOS 27.** macOS doesn't pin Siri, so Thaw no longer treats it as fixed or moves it back to the end.
- **Search lists the same items as Layout,** including hidden items macOS isn't drawing at the moment, and no longer lists items from apps you quit.
- **Dragging an item inside Hidden keeps your Always Hidden items in Always Hidden** while that section is turned off.
- **Dropping a Visible item back where it was keeps the saved place of Visible items that are off screen** at that moment.
- **Clock, Control Center and other system items you put in Hidden stay there** after you switch away from Standard hiding and back. Thaw used to forget their place the first time it checked the bar with Standard hiding off.
- **Moving an item no longer pushes its neighbours into Hidden or Always Hidden,** and no longer moves the item you dropped it next to when two items shared a position.
- **Thaw can restore your Visible order after every item in front of the Hidden divider has moved across it.** Before, some items got no place and stayed where they were.
- **The screen recording indicator no longer blinks on and off during full-screen video.** Thaw re-read the strip behind the menu bar every 20 seconds, which macOS counts as recording the video. It now skips that while the bar is hidden, and reads again only when a window under the bar moved. Reported by @edhinnig in [#1413](https://github.com/thaw-app/Thaw/issues/1413).

### Known issues

- **On macOS 27.0.1, videos in a browser can't go full screen, and the menu bar can stay on screen over full-screen apps.** This is a macOS 27 bug, not one in Thaw. Quitting MenuBarAgent in Activity Monitor fixes it until it comes back. Reported by @deadcoder0904 in [#1404](https://github.com/thaw-app/Thaw/issues/1404).

## [2.2.0-beta.1] - 2026-10-27

**macOS 15 and 26 · Build 64**

### New

- Thaw 2 runs on macOS 15 Sequoia again. Its windows use a plain material there instead of Liquid Glass, and the menu bar's glass background and tint aren't offered.
- A General setting, Show Dock icon while Settings is open. Turn it off to keep Thaw out of the Dock and its recent apps when you open Settings and its other windows.

### Changed

- **Importing a profile doesn't turn on its scripts.** Scripts that run before or after the profile applies arrive switched off, and "Confirm before relaunching apps" arrives on. Turn them on in Profiles if you trust the file.
- **thaw://toggle-thawbar needs settings access,** like thaw://set and thaw://toggle, since it saves a setting.
- **Settings buttons look the same everywhere.** Main actions, other actions and buttons inside a row each have one style, and the update prompt and permission windows answer Return and Escape.
- **One choice where there were several.** Automatic updates in About is off, check only, or check and download. Spacing in Displays is one "When spacing changes" choice (ask first, restart menu bar apps right away, or wait until they restart), with "Save spacing to every profile" when it restarts without asking. Your settings carry over.
- **Search lists every section in menu bar order.** The order buttons and the per-section switches under Menu Bar Search are gone, along with their thaw:// keys.
- **Fewer switches in General and Advanced.** One "Double-click to open always-hidden section" switch covers the Thaw icon and the empty menu bar, and Option-click always opens that section. A ⌘-drag always shows every section, the secondary context menu always ends with Quit, and the Dock icon follows "Hide app menus when showing menu bar items" instead of a separate switch. The thaw:// keys for the removed switches are gone.

### Fixed

- On macOS 15, clicking a hidden item no longer makes the Thaw icon shake while the item stays hidden. Thanks to @edsonboldrini, who found the cause.
- On macOS 15, hidden items show their icons in the Thaw Bar, Layout and search.
- An app you allowed to change settings through thaw:// links is checked by its own signature, so another app can't borrow the permission by using the same name.
- With the menu bar set to hide automatically, an item opened from the Thaw Bar could stay in the visible section until its app was relaunched. It now goes back once the menu bar shows again.
- After Thaw moved an item, the Thaw Bar could keep showing it in its old section for several minutes.
- Rehiding an item while the mouse was moving could leave the pointer in the top-left corner of the screen, under the Apple menu.

## [2.1.0] - 2026-10-14
**macOS 26 only**

Hey, we have a website! The docs, the changelog and the roadmap are at [getthaw.app](https://www.getthaw.app).

The feature release for macOS 26 that 2.0.0 promised. Items can move on their own when something happens, related items stay together in groups, Zen Mode closes the whole menu bar with one hotkey, and Simple Mode fits Settings on one page. Screen Recording is now optional. Six betas led here, and most of what changed after the first one came from your reports. The beta entries below have the detail.

After you update:

1. Profiles, saved layouts and hotkeys carry over. There is nothing to redo.
2. Trigger conditions other than battery and power stay off until you switch them on under **Trigger Sources**.
3. If you'd rather Thaw never restarts apps for a spacing change, set **When applying spacing** to **Wait until next restart** in Settings > Displays.
4. With Homebrew, use the `thaw` cask. `thaw@beta` is Thaw 3, which needs macOS 27. [#1221](https://github.com/thaw-app/Thaw/issues/1221)
5. If something looks wrong, [open an issue](https://github.com/thaw-app/Thaw/issues).

### New

#### Triggers

- **Items move when something happens.** A trigger can react to battery level, power, an app, the network, a VPN, Wi-Fi, Bluetooth, an audio device, a display, a time, a Focus, a place, Energy Mode, heat, the camera or microphone, a script, or another icon changing. Conditions can be combined, and an action can be reversed. By @alvst in [#735](https://github.com/thaw-app/Thaw/issues/735) and [#965](https://github.com/thaw-app/Thaw/issues/965).
- **Icon-change triggers can be strict or loose.** Loose ignores tiny redraws, strict reacts to any change, and the editor shows the icon it compares against. [#1006](https://github.com/thaw-app/Thaw/issues/1006)
- **A trigger can follow an external drive**, so a drive's helper app shows while the drive is plugged in. Requested by @lucifercraig12345-create in [#1053](https://github.com/thaw-app/Thaw/issues/1053).

#### Layout

- **Groups keep related items together.** They move and hide as one, even across sections.
- **Spacers add a gap** of the width you choose, with an optional fill.
- **Sort a section A to Z** from its heading in Layout. [#936](https://github.com/thaw-app/Thaw/issues/936)
- **Layout opens in its own window**, and you can open an item straight from it. [#985](https://github.com/thaw-app/Thaw/issues/985)
- **Opened items can stay a while.** An item you open from search or the Thaw Bar can stay up to 30 seconds after its menu closes. Set it under Settings > General > After revealing. [#342](https://github.com/thaw-app/Thaw/issues/342)

#### Modes and profiles

- **Zen Mode** closes every section with one hotkey. Hovering, automatic reveals and blinking icons can't open them until you turn it off.
- **Simple Mode** shows Settings as one page. Switch it off to get everything back.
- **A profile can follow a Space**, the way it already follows a display, and each Space can have its own menu bar look.

#### Appearance

- **The Thaw Bar has its own shape, tint and border.** Requested by @kn666 in [#248](https://github.com/thaw-app/Thaw/issues/248).
- **A new wallpaper re-tints the menu bar right away**, and the adaptive gradient uses the wallpaper's main colours instead of one average.

#### Smaller things

- **Blinking icons can show themselves.** An item that asks for attention briefly opens its section. Off by default, under Advanced.
- **A hotkey for automatic rehiding.** By @nightah in [#665](https://github.com/thaw-app/Thaw/issues/665).
- **Thaw can stay out of the Dock** while you show and hide items. Turn on "Hide Dock icon when toggling the menu bar" in General. [#1128](https://github.com/thaw-app/Thaw/issues/1128)
- **Remove a display you no longer use** from the Per Display list. [#1054](https://github.com/thaw-app/Thaw/issues/1054)
- **A Tools pane** gathers the troubleshooting helpers.
- **Logs are easier to send.** Diagnostic logs rotate on their own, by @nk-tedo-001 in [#974](https://github.com/thaw-app/Thaw/issues/974). When an automatic move fails, Thaw saves a report you can attach to an issue. [#994](https://github.com/thaw-app/Thaw/issues/994)

### Changed

- **Screen Recording is optional.** An item Thaw can't capture shows as its app's icon, so the Thaw Bar, Layout and search work without the permission. Turn on "Show app icons instead of live previews" and the recording indicator goes away. [#1051](https://github.com/thaw-app/Thaw/issues/1051)
- **Thaw stays out of your way while it moves items.** It waits until you stop using the mouse and keyboard, leaves the pointer where you put it, and stops instead of trying the same move again and again. Your own drags always go through.
- **Thaw asks before every automatic app restart** when "Confirm before relaunching apps" is on, not only after a display change. [#1098](https://github.com/thaw-app/Thaw/issues/1098)
- **Hidden icons refresh as often as the slider says.** By @camguillory in [#942](https://github.com/thaw-app/Thaw/issues/942).
- **Displays has one Per display section** instead of a block for each display, and marks displays with their own settings as Custom. [#1045](https://github.com/thaw-app/Thaw/issues/1045)
- **"Dev Mode Flags" is now "Trigger Sources".**
- **Search, About and the welcome screens follow your text size.**
- **More of Thaw is translated**, Russian most of all. Help at [crowdin.com/project/thaw](https://crowdin.com/project/thaw).

### Fixed

#### Spacing

- **Changing the spacing no longer makes Spotlight disappear** until you restart the Mac. Fixed by @commanderk33n in [#720](https://github.com/thaw-app/Thaw/issues/720).
- **Changing the spacing no longer quits system services** that can't be started again, and an app that says no to quitting is left running. Reported by @wiper2 in [#1070](https://github.com/thaw-app/Thaw/issues/1070).
- **The spacing prompt stays away after you cancel it**, and "Don't ask again" sticks. [#1180](https://github.com/thaw-app/Thaw/issues/1180)

#### Order and moving

- **Applying a profile no longer pushes your visible items into Hidden.** Reported by @nk-tedo-001 in [#1027](https://github.com/thaw-app/Thaw/issues/1027).
- **Reordering items in Hidden works again.** [#1074](https://github.com/thaw-app/Thaw/issues/1074), [#1102](https://github.com/thaw-app/Thaw/issues/1102), [#1133](https://github.com/thaw-app/Thaw/issues/1133)
- **Items you drop into Always Hidden stay there.** [#1190](https://github.com/thaw-app/Thaw/issues/1190)
- **New apps land at the "New items" spot**, not next to the Thaw icon. [#1069](https://github.com/thaw-app/Thaw/issues/1069)
- **A revealed item shows on the right side of the arrow.** [#1035](https://github.com/thaw-app/Thaw/issues/1035)
- **A move right after an app updates no longer snaps back.** Reported by @Chamiu in [#1058](https://github.com/thaw-app/Thaw/issues/1058).
- **The iPhone Mirroring Live Activity can be moved.** Reported by @mi3suuu.
- **The Thaw icon stays put when you reconnect a display** on a Mac with a notch.
- **An item no longer gets stuck in one place** after a rehide fails, and duplicate Control Center items on non-English Macs are cleaned up. Reported by @balaji-dutt in [#1079](https://github.com/thaw-app/Thaw/issues/1079) and [#1080](https://github.com/thaw-app/Thaw/issues/1080).
- **Thaw no longer freezes its item list** because of a window left behind by an earlier Thaw. [#1032](https://github.com/thaw-app/Thaw/issues/1032)

#### Menu bar and Thaw Bar

- **Clicking a menu like File no longer opens Hidden** in apps such as Firefox. [#1028](https://github.com/thaw-app/Thaw/issues/1028)
- **Scrolling on the Thaw icon opens Hidden.** [#1073](https://github.com/thaw-app/Thaw/issues/1073)
- **A quit app no longer leaves an icon in the Thaw Bar.** [#1149](https://github.com/thaw-app/Thaw/issues/1149)
- **The Thaw Bar shows the right icons on every display**, light or dark, and keeps them. [#1065](https://github.com/thaw-app/Thaw/issues/1065), [#1046](https://github.com/thaw-app/Thaw/issues/1046)
- **No empty gap at launch** when the Thaw icon is switched off. [#1043](https://github.com/thaw-app/Thaw/issues/1043)
- **Clicking one of Apple's own items opens its menu.**
- **Thaw no longer acts on a menu bar macOS never finished drawing.** Reported by @ppocass in [#1060](https://github.com/thaw-app/Thaw/issues/1060).

#### Settings and search

- **The search panel takes your first keystroke.** [#969](https://github.com/thaw-app/Thaw/issues/969)
- **Typing in the Settings search no longer freezes Thaw**, and adding a spacer no longer crashes it. Reported by @lucifercraig12345-create in [#1055](https://github.com/thaw-app/Thaw/issues/1055) and [#1056](https://github.com/thaw-app/Thaw/issues/1056).
- **The Smart rehide delay can be seen and changed.** [#1049](https://github.com/thaw-app/Thaw/issues/1049)

#### Memory and speed

- **Thaw's memory grows more slowly over days of uptime.** It redraws only what changed and stops capturing while your displays sleep. If you still see it grow, please comment on [#1129](https://github.com/thaw-app/Thaw/issues/1129).
- **Icons refresh without slowing Thaw down**, and a blink trigger watches only its own items.

## [3.0.0-beta.4] - 2026-10-26

**macOS 27 only · Build 117**

> [!IMPORTANT]
> **On macOS 27.0.1, don't ⌘-drag the microphone or screen recording indicator while it's showing.**
>
> macOS's own menu bar process gets stuck redrawing it and restarts a minute later, with or without Thaw running, and the menu bar can come back in a different order. macOS 27.2 doesn't have this problem, so updating macOS is the fix. Reported by Keylag.

### New

- **Profiles can keep your layout changes.** Each profile has a Layout section in Settings > Profiles. "Keep layout changes in this profile", on by default, saves your icon moves to the active profile. "Apply again when Thaw starts", off by default, puts the profile's saved layout back at every start instead. Suggested by Keylag. By @diazdesandi.
- **About links to Floe,** the launcher from the same team. By @diazdesandi.
- **Experimental: four more glass finishes.** Appearance offers Invert, Edge, Sheer and Dim next to Regular and Clear. Edge, Sheer and Dim follow the shade macOS gives your menu bar icons, so dark icons sit on light glass and light icons on dark glass. A finish macOS doesn't support falls back to the standard glass. By @diazdesandi.
- **More section divider styles.** Besides None and Chevron, Settings > Layout > Section divider style offers Line, Dot, Slash and Custom, which draws an image you choose, like a custom Thaw icon. By @diazdesandi.
- **Thaw offers to show apps an older version hid.** Earlier betas could leave an app switched off in System Settings > Menu Bar with no record, which looks the same as an app you switched off yourself. Once, when Settings opens, Thaw lists those apps with nothing selected, and shows only the ones you pick. By @diazdesandi.

### Changed

- **What's New lists Stable, Beta and Alpha releases separately.** It opens on the channel you're on, and the Experiments link at the bottom is gone. By @diazdesandi.
- **Main buttons and checkboxes are see-through gold,** with dark or light text to match, in place of solid gold with a black label. That covers Continue, Done, Apply and the other main buttons, and the checkboxes in onboarding, Layout and the update prompt. By @diazdesandi.
- **Shape corners go from square to round on a slider.** In Settings > Appearance, Corners replaces the Round and Square choice, so the shape can be anything in between. Looks you saved keep their ends. By @diazdesandi.
- **The menu bar shape is picked from tabs.** In Settings > Appearance, None, Full, Split and Notch are tabs like the others in Settings, and what the selected shape does is written below them. By @diazdesandi.
- **About is simpler.** The version, build and commit are on one line next to the copy button. The update channel and automatic updates are pills instead of menus, What's New, Report a Bug and ⋯ sit together in one bar, and Floe moved into the ⋯ menu. By @diazdesandi.
- **Short choices are pills.** Item arrangement, the hiding method, the Thaw Bar's arrangement, and the border style and width in Appearance are pills you click instead of menus. By @diazdesandi.
- **Buttons in Settings and What's New are capsules,** like the glass buttons in macOS's own apps, instead of rounded rectangles. By @diazdesandi.
- **The permissions window looks like the welcome screens.** When a permission goes missing, the window that asks for it again is laid out like onboarding, with its cards two to a row. By @diazdesandi.
- **Appearance says when macOS's menu bar background covers your look.** If "Show menu bar background" is on in System Settings > Menu Bar, Appearance says so and opens that page, in place of a note that always showed. By @diazdesandi.
- **Selected rows look the same everywhere.** The Swap Bar's buttons use the same see-through gold as the search results, and the gold follows Reduce Transparency and Increase Contrast. By @diazdesandi.
- **The search panel and Settings search use the sidebar's headings.** Groups of results have the same small uppercase names as the sidebar's groups. By @diazdesandi.
- **The sidebar is reorganized.** Thaw's everyday pages come first, from General to Shortcuts, then Profiles, Automation and Experiments under a small Modules heading, then Privacy and Troubleshooting under Manage, and About last. The selected page has a see-through gold fill, and the arrow keys move between pages. The sidebar can't be customized anymore, so every page stays in the same place and pages you had hidden are back. By @diazdesandi.
- **Shortcuts are split into tabs:** Visibility, Menu Bar Items, Layout, Thaw Bar and, once you've saved a profile, Profiles. By @diazdesandi.
- **Layout shows one list at a time.** Under the bars, tabs switch between Options, Groups, Spacers and Apple's Items. Spacers are no longer folded away, Replace Control Center items has its own tab, and settings you rarely change, such as the hiding method, are under Options. Searching for one of them opens its tab. Suggested by Keylag on Discord. By @diazdesandi.
- **Appearance and What's New use the same tabs.** In Appearance, Light and Dark are pills and the fills inside and behind the shape are tabs, so one fill shows at a time. What's New switches between Stable, Beta and Alpha with tabs. By @diazdesandi.
- **Thaw Bar, Displays and Troubleshooting have tabs too.** Thaw Bar keeps its preview on top, with tabs for this display, the look and the options for all displays. Displays has Spacing, Spaces and Wide Displays, and Troubleshooting has Diagnostics, Repair and Reset. A search result opens the tab that holds it. By @diazdesandi.
- **The welcome screens replay from the ⋯ menu on About,** instead of Troubleshooting. By @diazdesandi.
- **Simple Mode fits on one page.** It shows a preview of your sections, which you can turn off, then a few settings: launch at login, item arrangement, when items hide again, the Always Hidden section, the shortcut and automatic updates. Everything else keeps working and stays in the full window. By @diazdesandi.
- **The profile menu left the Settings toolbar.** Switch profiles from Profiles, the Thaw menu or a shortcut. By @diazdesandi.
- **Profiles shows one profile at a time.** Pick a profile in the list to see its shortcut, display, Space and Focus, and what applying it would change, on the page instead of in a sheet. Switching profiles by display or Space moved here from Automation. By @diazdesandi.
- **Two hiding methods instead of three.** Standard now does what Everything did: it also hides Clock, Control Center and Siri when you put them in a hidden section. If you used Standard, those three now move with your other icons when Thaw puts your order back. By @diazdesandi.
- **Native hiding is no longer marked beta,** and Replace Control Center items now is. By @diazdesandi.
- **Thaw handles a display change in one pass.** When you plug in, unplug or rearrange displays, Thaw waits for the screens to settle, then updates spacing, switches to the display's profile, shows hidden items you always show, and takes new icon pictures, once each. On a newly connected display, those hidden items appear about 12 seconds later, once macOS has finished laying out the menu bar. By @diazdesandi.

### Fixed

- **Your layout survives a restart or logout when a profile switches by display or Space.** Starting Thaw applied that profile again and moved icons back to where the profile had them, such as an item you had dragged into Always Hidden. Thaw now keeps the menu bar as you left it when the same profile is still active. Reported by Keylag. Fixed by @diazdesandi.
- **A ⌘-drag into another section sticks the first time.** Thaw could put the dragged icon back in its old section a few seconds after you dropped it, so you had to drag it again. By @diazdesandi.
- **Hidden items go away again quickly after Settings opens.** Opening Settings briefly shows hidden items to take pictures of their icons. With many apps running, some, such as Stats, could stay on the bar for over 15 seconds. They now go away within about 3 seconds. By @diazdesandi.
- **Right-clicking a hidden item in the Thaw Bar opens its menu without showing the item,** when the app supports it, and a menu that opens a little late is no longer opened a second time. By @diazdesandi.
- **Thaw won't click a menu bar item it can't place.** Right before a click it checks the item's fresh position, and skips it if macOS has the item parked off the bar mid-rearrange, so the click can't land on a neighbor. Thaw also pauses if it starts clicking far more than a person would. By @diazdesandi.
- **⌘-dragging the screen recording, camera or FaceTime indicator no longer scrambles the menu bar.** Thaw used to open every section for the drag, even though these items can't go into one. Dragging an app's icon still opens them, except with the Native hiding method. By @diazdesandi.
- **Thaw leaves the screen sharing indicator wherever you drop it.** It treated the indicator as one of the items fixed next to the Clock, so after you ⌘-dragged it elsewhere, Thaw rearranged the rest of the bar around it. By @diazdesandi.
- **With the Native hiding method, Thaw no longer switches hidden apps on and off to take pictures of their icons,** and a ⌘-drag no longer switches them all back on. Each switch made macOS rebuild the menu bar, so icons jumped around, and the pictures were thrown away anyway. Hidden items keep the picture taken while they were shown. By @diazdesandi.
- **With the Native hiding method, opening and closing a section quickly no longer makes macOS redraw the menu bar over and over.** Each open or close switches the hidden apps on or off in macOS's list, and macOS lays out the whole bar each time. Thaw now waits a moment between changes, sending only the latest, and holds them for a few seconds after macOS's menu bar process restarts. Reported by Keylag. Fixed by @diazdesandi.
- **The menu bar no longer flickers when an app starts in the background.** An app that launches every few minutes, such as a helper or a scheduled sync, made the whole bar redraw each time it started. Now each app causes at most one redraw per session. By @diazdesandi.
- **Hidden items no longer flash into the menu bar while Thaw takes pictures of their icons,** such as when Settings or the Thaw Bar opens. Thaw covers that part of the bar with a picture of how it looked, kept current with what is behind the bar. By @diazdesandi.
- **Thaw uses less memory when other apps read its menus.** While no Thaw window is open, Thaw removes its unused Window menu, so launchers and accessibility tools that read app menus no longer make Thaw use extra memory. By @diazdesandi.
- **Layout says why Native hiding didn't start.** When you choose Native and it can't start, the picker goes back to Standard as before, and now the reason shows under it. Reported by @gigecogary in [#1368](https://github.com/thaw-app/Thaw/issues/1368). Fixed by @diazdesandi.
- **Alpha builds get betas too.** Builds on the Alpha channel only looked for alphas, so they never offered beta.3. Now the next beta reaches you without changing the channel. Reported by @bondskin in [#1366](https://github.com/thaw-app/Thaw/issues/1366). Fixed by @diazdesandi.
- **The Time Machine item is named Time Machine,** not Item-0, in tooltips, search and Layout. Reported by @Macador in [#1333](https://github.com/thaw-app/Thaw/issues/1333). Fixed by @diazdesandi.
- **Clicking Thaw's icon at the very top of the screen closes the Thaw Bar.** On macOS 27 the icon sits a few points below the top edge, so a click above it reopened the Thaw Bar instead of closing it, and counted as a click on an empty part of the menu bar. Reported by @n0tishaan in [#1335](https://github.com/thaw-app/Thaw/issues/1335). Fixed by @diazdesandi.
- **No more typing hitches with Thaw's icon turned off.** Thaw kept re-adding its hidden icon every minute, and its memory grew each time. Reported by @TianfeiXu in [#1369](https://github.com/thaw-app/Thaw/issues/1369). Fixed by @diazdesandi.
- **No discolored band when Notification Center opens.** A Clock click or the Notification Center shortcut no longer paints a cover over the bar, which showed as a strip of the wrong color. Reported by @jmstacey in [#1337](https://github.com/thaw-app/Thaw/issues/1337). Fixed by @diazdesandi.
- **Thaw keeps your sections after a relaunch in Manual arrangement.** It used to move items you had placed in Layout, often all of them to Visible. Reported by @felixkaiser in [#1367](https://github.com/thaw-app/Thaw/issues/1367). Fixed by @diazdesandi.
- **A new app's icon goes where the New Items placeholder is.** Moving New Items to Hidden or Always Hidden in Layout had no effect, and new apps' icons always showed up in Visible. Now they land in that section, next to the item the placeholder sits beside. Reported by @nickawilliams in [#1370](https://github.com/thaw-app/Thaw/issues/1370). Fixed by @diazdesandi.
- **Replaced Control Center items are the right size in Layout's preview.** With Replace Control Center items on, Thaw's own Focus, AirDrop and other items drew bigger in the preview than the rest, though the menu bar was fine. Reported by Keylag on Discord. Fixed by @diazdesandi.
- **The popped-out Layout editor takes a drop anywhere in a row.** Like the Layout bars in Settings, it no longer needs the drop near the icons. Reported by Keylag on Discord. Fixed by @diazdesandi.
- **The Thaw Bar stays closed when Zen Mode ends.** With Always show hidden items on and the Thaw Bar off, leaving Zen Mode, such as when screen sharing stops, could open the Thaw Bar. The hidden items now come back in the menu bar. Reported by Keylag on Discord. Fixed by @diazdesandi.
- **Automatic update checks run without opening Settings.** Thaw only started checking for updates once Settings had been opened, so it could go days without looking. With Check for updates automatically on, it now checks once a day from launch, and with notifications off, the update window shows itself. Reported by Keylag on Discord. Fixed by @diazdesandi.
- **The menu bar shape hides during Mission Control again.** On macOS 27 an empty outline of your Appearance shape stayed across the top of the screen while Mission Control was open. Reported by @fateoffuriou in [#1359](https://github.com/orgs/thaw-app/discussions/1359). Fixed by @diazdesandi.
- **Hidden icons in Layout match the Visible ones.** macOS draws each menu bar icon in black or white to suit the wallpaper behind it, so hidden icons could show up black next to white visible ones. Layout and the pop-out editor draw one-color icons in the row's own ink. By @diazdesandi.
- **The Rules result in Settings search is translated.** Its description showed in English whatever your language. By @diazdesandi.
- **Hover waits while ⌘ is held.** Hidden items don't show or hide during a ⌘-drag, so the bar doesn't rearrange while you move an icon. By @diazdesandi.
- **Hover shows hidden items again after a click in empty menu bar space.** The click paused hover until the section was next hidden, so if you only reveal by hovering, hover stayed off until Thaw restarted. Hover comes back as soon as the pointer leaves the menu bar. By @diazdesandi.
- **With Native hiding, Layout says which hidden icons stay in the menu bar.** macOS shows or hides an app as a whole, and with Native hiding an app stays visible while any of its icons is in Visible. Layout marks its Hidden and Always Hidden icons as shown with the app's other items, offers to move them together, and no longer dims Visible icons that are on the bar. Reported by @felixkaiser in [#1367](https://github.com/thaw-app/Thaw/issues/1367). Fixed by @diazdesandi.
- **A ⌘-drag in Manual arrangement only changes the sections of the icons it moves.** After a drag, Thaw read every icon's stored position, and in Manual those are often out of date, so icons you didn't touch could change sections. Switching to Manual keeps the sections you set in Layout too. By @diazdesandi.
- **Apps whose menu bar icon macOS lists but doesn't describe show up in Layout.** Some apps, such as ZeroTier, draw an icon that Thaw's scan couldn't see, so it never appeared in Layout or the Thaw Bar. Thaw now picks up an app's icon from the menu bar itself when the app shows one icon and describes none. By @diazdesandi.
- **Only one copy of Thaw runs at a time.** Opening a second copy, such as a test build next to the release, used to start a second menu bar manager fighting the first. Thaw asks which copy to keep. By @diazdesandi.
- **Apps you switched off in System Settings > Menu Bar stay off when Thaw restarts.** If such an app was also in Thaw's Hidden section, restarting Thaw switched it back on, with either hiding method. Thaw now only switches on apps it switched off itself, and if it can't read its record of them, it asks before setting that record aside instead of guessing. Reported by @Snowman833 in [#1367](https://github.com/thaw-app/Thaw/issues/1367). Fixed by @diazdesandi.
- **One app is no longer listed many times in Hidden or Always Hidden.** When an app changed an icon's name, Thaw kept the old name as one more icon of that app. Reported by @felixkaiser in [#1367](https://github.com/thaw-app/Thaw/issues/1367). Fixed by @diazdesandi.
- **VoiceOver and other accessibility tools no longer crash Thaw on About.** Reading the version line sent Thaw into a loop asking itself for the same label, until it crashed. By @diazdesandi.
- **Icons keep their pictures when a menu bar item changes width.** When an item such as a network traffic meter grew or shrank, Thaw threw away its picture and the pictures of every icon to its right in Layout and the Thaw Bar until the next capture. Now it keeps the last picture and takes a new one once the icons settle. By @diazdesandi.
- **Settings no longer blinks when a page moves to the app.** With Settings running in its own process, opening a page such as Layout closed the window about a second before the app's own Settings window appeared. Now the window stays until the new one is in front. By @diazdesandi.
- **Always show hidden items follows the menu bar to another display right away.** When the active menu bar moved to another display, hidden items could take up to a second to show there. By @diazdesandi.
- **Thaw changes nothing when it can't read its record of the apps it hid.** Layout locks the hiding method, says why and offers to set the record aside, then starts Native hiding again once you confirm. Restore Missing Items opens in that case too and lists every app switched off in System Settings, so you pick which ones to show. By @diazdesandi.
- **Native hiding no longer drops back to Standard when it can't find macOS's list of apps.** Thaw now tells a missing list from one it can't read, and starts a new one. Reported by Let that sink in (neverthelessyo) on Discord. Fixed by @diazdesandi.
- **Thaw puts your layout back within seconds of launch.** With two or more hidden apps not running yet, it waited a full minute first. By @diazdesandi.
- **Hidden icons keep their pictures after a relaunch.** Layout and the Thaw Bar showed app icons for hidden items until you revealed them again. By @diazdesandi.
- **After a Mac restart, apps that start slowly keep their section.** Their icon could come back in Visible, and with Native hiding stay on the menu bar. By @diazdesandi.
- **Opening a section shows your icons in their saved order.** Thaw skipped putting the order back before most reveals, so a divider could sit in the wrong place and Hidden icons could open in Always Hidden. By @diazdesandi.
- **Connecting a display no longer relaunches your menu bar apps,** including when it switches to a profile with different spacing. The new spacing is saved, and apps use it the next time they start, or right away with Reapply Spacing. By @diazdesandi.
- **A display's profile is applied once when you connect it.** It ran a second time after the menu bar settled. By @diazdesandi.
- **Order and hiding work with a display below or beside your main one.** Thaw took that display's menu bar for icons parked off the bar and kept moving them, and clicks, hints and tooltips could land in the wrong place. Reported by @joaofrgomes in [#1367](https://github.com/thaw-app/Thaw/issues/1367). Fixed by @diazdesandi.
- **Quick ⌘-drags inside Visible stick.** Thaw could put the icons back in the saved order, which takes a few seconds to catch up. The order also holds after a profile apply or a layout reset. By @diazdesandi.
- **Dropping an icon at the far left of Hidden keeps it in Hidden.** It could land in Always Hidden, a section you couldn't see during the drag. By @diazdesandi.
- **Section names are translated in Layout, VoiceOver and move errors.** Reported by @SakuraWang6 in [#1382](https://github.com/thaw-app/Thaw/issues/1382). Fixed by @SakuraWang6 and @diazdesandi.
- **With a Focus filter on, Thaw keeps your layout at launch.** It applied the profile that was active when you quit again, undoing your changes. By @diazdesandi.
- **Layout changes are saved to the right profile.** If no profile matched at launch, a later display or Space switch could save your current arrangement into the profile it switched to. By @diazdesandi.
- **Right-clicking a hidden item no longer slows down its next left click.** By @diazdesandi.
- **Hidden items stay hidden while Thaw takes their pictures on a crowded menu bar.** With many apps running, the cover over the bar could go away before the pictures were done. By @diazdesandi.
- **Each display's menu bar shape takes a new picture only when its own bar changes.** Any display's color change made every display retake one, and turning a shade-following finish back on kept the old shade. By @diazdesandi.
- **Icons you ⌘-drag with a section open keep their new order.** They snapped back about a second after the section closed, and the old order came back after a relaunch. By @camguillory.
- **Clicking the top of a fullscreen app no longer opens hidden items or the Thaw Bar** when another display shows its menu bar. By @camguillory.
- **No blank band over the menu bar when the Thaw Bar opens** with an app whose icon is turned off in its own settings. Thaw kept showing that app's empty item to take its picture, which covered the app menus for about four seconds. By @camguillory.
- **Unplugging a display no longer scrambles your icons.** Thaw put your order back while macOS was still laying out the bar, then saved the scrambled order. It now waits for the bar to go quiet first. By @camguillory.
- **Moving an icon into Visible no longer pauses for an app that's gone.** If your saved order named an app that was removed or changed its identifier, such as Floe, Thaw waited three seconds for it on every move. By @diazdesandi.
- **On a MacBook with a notch, hidden items that don't fit open in the Thaw Bar.** Thaw counted the space left of the notch as room for icons, but macOS never puts them there. So it showed Hidden in the menu bar, and macOS tucked the rest behind ». By @diazdesandi.
- **The Thaw Bar leaves out apps you switched off in System Settings › Menu Bar.** macOS never draws them, but the Thaw Bar listed them with their app icons. Apps that Native hiding switched off still show. Reported in [#1260](https://github.com/thaw-app/Thaw/issues/1260). Fixed by @diazdesandi.
- **"Move items that don't fit into Hidden" moves the icons behind macOS's arrows.** On macOS 27.0.1 those icons weren't counted as missing from the bar, so Thaw thought everything fit and left them behind the arrows. They now go to Hidden and open from the Thaw Bar. By @diazdesandi.
- **Icons that only macOS draws get the right position with several displays.** Thaw could place such an icon on another display's bar or below the bar, so it couldn't take its picture or click it. By @diazdesandi.
- **Moving the menu bar to another display switches that display's profile and spacing again.** With displays that keep the same arrangement, Thaw kept the previous display's profile and spacing. By @diazdesandi.

### Known issues

- **On macOS 27.0.1, ⌘-dragging the microphone or screen recording indicator makes macOS's menu bar process restart** about a minute later, with or without Thaw. Afterwards some icons can come back out of order; dragging them into place on the menu bar fixes it. The app doing the recording can crash too; OBS did in one report. A Control Center control such as Timers can stay missing after the restart; opening Edit Controls brings it back. macOS 27.2 doesn't have this problem. Reported by Keylag.
- **With about 240 apps running, Thaw can't read the whole menu bar in time,** so icons can go missing from Layout for a moment or come back in a different order. Reported by @joaofrgomes in [#1367](https://github.com/thaw-app/Thaw/issues/1367).
- **Zoom and some other apps can't be hidden with the Native hiding method,** because macOS's list in System Settings > Menu Bar has no entry for them. They stay on the menu bar.

## [3.0.0-beta.3] - 2026-10-19

**macOS 27 only · Build 116**

This beta has every fix from alpha.8, alpha.9 and alpha.10. The docs, the changelog and the roadmap are now at [getthaw.app](https://www.getthaw.app).

After you update:

1. Open Settings > Layout and look at **Hiding method**. Your earlier choice carries over.
2. **Replace Control Center items** in Layout is one switch now, with a checkbox for each item. Your earlier choices carry over.
3. If something looks wrong, [open an issue](https://github.com/thaw-app/Thaw/issues).

### New

- **Thaw's Time Machine icon shows backups.** It spins while a backup runs, and its menu shows how far along the backup is. Choose Show Only While Backing Up in that menu to keep the icon out of the menu bar until a backup starts. Suggested by jak1mo on Discord. By @diazdesandi.
- **Show every item on wide displays.** Settings > Displays & Spaces > Wide displays keeps hidden items in the menu bar on any display at least as wide as you choose. By @diazdesandi.
- **Choose which Apple items to replace.** When Replace Control Center items is on in Layout, each item has its own checkbox: Focus, AirDrop, Now Playing, Fast User Switching, Time Machine and the Input menu. Uncheck one to keep Apple's own item. What you replaced before stays replaced. By @diazdesandi.
- **Choose how items are hidden in one place.** Layout has a Hiding method picker. Native keeps Live Activities, the camera indicator and Apple's own items on the menu bar. Standard hides any app's items. Everything also hides Clock, Control Center and Siri. By @diazdesandi.
- **Move several items at once in Layout.** Command-click or Shift-click icons to select them, then drag one of them, or right-click to move them all to another section. By @diazdesandi.
- **Layout shows where a drag will land.** It also marks items that macOS takes off the menu bar on its own, such as Home pinned from Control Center. By @diazdesandi.
- **Restart the menu bar from Settings.** Troubleshooting has a Restart Menu Bar button for when the menu bar gets stuck. Your layout is kept. By @diazdesandi.
- **Moving an item from its menu tells you where it went.** This works from the Thaw Bar and from search. By @diazdesandi.
- **Move items with a thaw:// link.** `thaw://move-item` puts items into a section the same way a drop in Layout does. You approve each app that uses it. By @diazdesandi.
- **Experimental: use Thaw without Accessibility.** Choose "Continue without Accessibility" in the permissions window. By @diazdesandi.
- **Experimental: arrange your layout in its own window.** Click Pop Out Editor in Layout. By @diazdesandi.

### Removed

- **Thaw Bar Only is gone.** Items you kept there are now ordinary Hidden items. By @diazdesandi.
- **Troubleshooting no longer has Reset Control Center or Quit and Clear Cache.** On macOS 27, Reset Control Center also erased your choices in System Settings > Menu Bar. Restore Missing Items brings items back without deleting anything. Thaw now clears its saved item pictures after every update, which is what Quit and Clear Cache did. By @diazdesandi.


### Changed

- **The last welcome screen shows its cards two to a row,** so each demo and caption has room. By @diazdesandi.
- **Some settings moved.** One switch replaces Apple's items, Spaces is part of Displays, Triggers are under Automation, and automatic updates is one choice, shown in About and in Privacy. Thaw has no analytics and no tracking; see [What Thaw sends over the network](https://www.getthaw.app/docs/thaw/network). By @diazdesandi.
- **An imported profile's scripts stay off until you turn them on.** Applying a profile from a file used to run the scripts it named. By @diazdesandi.
- **Thaw reads the menu bar faster,** and does less while the menu bar sits idle. By @diazdesandi.

### Fixed: crashes

- **Thaw no longer crashes at launch when macOS lists an app twice.** Reported by @nebiros in [#1330](https://github.com/thaw-app/Thaw/issues/1330). Fixed by @diazdesandi.
- **Thaw no longer crashes when an app sends a malformed accessibility reply.** Reported by @nebiros in [#1330](https://github.com/thaw-app/Thaw/issues/1330). Fixed by @diazdesandi, on accessibility code by @camguillory.
- **Thaw no longer crashes while the Thaw Bar opens and closes.** Fixed by @camguillory in [#1294](https://github.com/thaw-app/Thaw/pull/1294).
- **Thaw no longer crashes after running for a long time.** Fixed by @diazdesandi.

### Fixed: hiding and sections

- **"Always show hidden items" follows the menu bar.** When the menu bar moves to another display, hidden items show or hide for that display right away. By @diazdesandi.
- **New items go to the section you chose.** With New Items set to Hidden or Always Hidden, they used to stay in Visible. Fixed by @diazdesandi.
- **Thaw notices when you ⌘-drag an item to another section,** and opens the sections while you drag so there is room to drop between the dividers. Reported by Keylag and mrleblanc101 on Discord. Fixed by @diazdesandi.
- **Hidden items stay hidden in Manual arrangement when an app starts.** Reported by @promonteiro89 in [#1357](https://github.com/thaw-app/Thaw/issues/1357). Fixed by @diazdesandi.
- **A hidden app stays hidden when it adds an icon.** The new icon joins the app's other icons in Hidden. Fixed by @diazdesandi.
- **Turning on Always Hidden no longer moves your items into it.** Fixed by @diazdesandi.
- **Zen Mode stops hover from showing hidden items until you turn Zen Mode off.** Fixed by @diazdesandi.
- **"Always show hidden items" stays on** for a display, and moving the pointer to another display no longer shows or hides them. Fixed by @malash.
- **Clicking a revealed item opens it after a restart.** Fixed by @diazdesandi.
- **An item you open from search or the Thaw Bar hides again** when another app keeps a pop-up window open. Fixed by @camguillory in [#1284](https://github.com/thaw-app/Thaw/pull/1284).
- **Native hiding stays selected** after a launch where it couldn't start. Reported by Keylag on Discord. Fixed by @diazdesandi.
- **Thaw leaves Clock, Control Center, Live Activities and the camera indicator where macOS puts them.** Fixed by @diazdesandi.
- **Items go back to Visible even while macOS is hiding one of them on its own.** Fixed by @camguillory in [#1316](https://github.com/thaw-app/Thaw/pull/1316).

### Fixed: order and moving

- **Items you move stay put when Thaw restarts or a display changes.** With a profile active, Thaw used to apply the profile's layout again and undo your moves. Reported in [#1314](https://github.com/thaw-app/Thaw/issues/1314). Fixed by @diazdesandi.
- **Thaw no longer undoes a ⌘-drag a moment after you make it.** Fixed by @diazdesandi.
- **Your order survives unlocking the Mac while displays reconnect.** Fixed by @camguillory in [#1267](https://github.com/thaw-app/Thaw/pull/1267).
- **Items land where you drop them more often,** including in a hidden section, next to one of Apple's items and on a display above your main one. When macOS ignores a move, Thaw drags the icon itself sooner. Fixed by @diazdesandi and @camguillory in [#1292](https://github.com/thaw-app/Thaw/pull/1292).
- **An app with several icons, such as Droppy, keeps each one where you put it,** and Thaw no longer keeps rearranging the bar around them. Fixed by @diazdesandi.
- **Showing hidden items no longer moves items that are already in place.** Fixed by @diazdesandi.
- **Thaw no longer saves a half-finished order as your layout.** It waits for the menu bar to settle first. Fixed by @diazdesandi.
- **Thaw stops rearranging the menu bar on its own while you use it,** and pauses if it keeps rearranging. Fixed by @diazdesandi.
- **Two apps that share a saved position no longer swap places after a restart.** Fixed by @diazdesandi.
- **Thaw can no longer wipe macOS's saved menu bar order** when it can't read that file. Fixed by @diazdesandi.
- **Thaw waits for the menu bar to settle after you rearrange your displays,** as it does when you plug one in. Fixed by @diazdesandi.
- **Icons that appear a minute or more after you log in get sorted.** Fixed by @diazdesandi.
- **You can move items pinned from Control Center,** and Thaw's stand-ins for Apple's items stay where you put them. Reported by mrleblanc101 on Discord. Fixed by @diazdesandi.
- **"Move to" works in Manual arrangement,** and the other icons hold still while an item moves. Fixed by @diazdesandi and @camguillory in [#1295](https://github.com/thaw-app/Thaw/pull/1295).

### Fixed: icons, the Thaw Bar and appearance

- **Icons no longer turn into app icons** when a capture is interrupted, when you switch displays or when Thaw's capture helper restarts. Reported by @mrleblanc101, @ShashankKarpal and @psyrendust in [#1087](https://github.com/thaw-app/Thaw/issues/1087). Fixed by @diazdesandi and @camguillory.
- **Icons show up sooner,** most of all for an app you just opened on a Mac with many apps running. Fixed by @diazdesandi.
- **Opening the Thaw Bar no longer flashes your hidden items** in the menu bar when Screen Recording is off. Reported by EPIC Cy. Fixed by @diazdesandi.
- **Thaw's icon shows up at launch, and stays put on a display to the left of your main one.** Fixed by @diazdesandi and @camguillory in [#1286](https://github.com/thaw-app/Thaw/pull/1286).
- **The tint and shape move out of the way in every full-screen app.** Reported by @Parakeet709 in [#1229](https://github.com/thaw-app/Thaw/issues/1229). Fixed by @diazdesandi.
- **The split shape stays on when an app has a long menu,** and covers hidden icons that macOS still draws. Reported by @Bluto-Nixon in [#1324](https://github.com/thaw-app/Thaw/issues/1324) and @jon-hotaisle in [#1061](https://github.com/thaw-app/Thaw/issues/1061). Fixed by @diazdesandi.
- **Liquid and Dynamic glass reach the Thaw Bar's corners.** Reported by Etsef Zale on Discord. Fixed by @diazdesandi.
- **Layout's bars widen with the Settings window,** and show items behind macOS's overflow arrow in your order. Reported by @ylluminate in [#1277](https://github.com/thaw-app/Thaw/issues/1277). Fixed by @camguillory in [#1283](https://github.com/thaw-app/Thaw/pull/1283) and [#1285](https://github.com/thaw-app/Thaw/pull/1285).
- **Thaw's memory use no longer grows while it reads what is behind the menu bar.** Fixed by @diazdesandi.

### Fixed: profiles, spacing and Settings

- **Applying a profile no longer restarts your menu bar apps without asking.** Fixed by @diazdesandi.
- **Switching profiles no longer turns off Always Hidden.** Fixed by @diazdesandi.
- **"Don't ask again" sticks when you click Cancel** in the spacing prompt. Reported and first fixed by @django23 in [#1319](https://github.com/thaw-app/Thaw/issues/1319) and [#1320](https://github.com/thaw-app/Thaw/pull/1320).
- **Thaw's actions work** from Shortcuts, Spotlight and Control Center. Fixed by @diazdesandi.
- **"Reset saved item positions" resets them,** and resets wait for a move in progress to finish. Fixed by @camguillory in [#1269](https://github.com/thaw-app/Thaw/pull/1269) and [#1296](https://github.com/thaw-app/Thaw/pull/1296).
- **Settings search no longer lists settings that are gone,** and finds five shortcuts it missed. Each welcome card opens the pane it describes, and What's New links to the releases page. Fixed by @diazdesandi.

### Known issues

- **The Game Mode indicator can't be hidden.** It stays on the menu bar whichever section it is in.
- **Home and other items pinned from Control Center leave the menu bar while Hidden is closed**, if you use Standard or Everything. Layout marks them. Thaw can't keep them on the bar.
- **Siri doesn't run Thaw's actions when you ask by voice.** The same actions work from Shortcuts and Spotlight.
- **On some Macs, clicks in Settings land below the control.** Reported in [#1265](https://github.com/thaw-app/Thaw/issues/1265) and [#1244](https://github.com/thaw-app/Thaw/issues/1244). If it happens to you, [send us a log](https://www.getthaw.app/docs/thaw/frequent-issues#before-you-file-a-bug).


## [3.0.0-alpha.10] - 2026-10-18

**macOS 27 only · Build 115**

### New

- **Moving an item from its menu says how it went.** After a move from the Thaw Bar or search, a short message says where the item went, or that it didn't move. By @diazdesandi.
- **Move items with a thaw:// link.** `thaw://move-item` puts one or more items into Visible, Hidden or Always Hidden, optionally right after another item, the same way a drop in Layout does. Apps need your approval in Automation first. See docs/URI_SCHEMES.md. By @diazdesandi.
- **Restart the menu bar from Settings.** Tools › Troubleshooting has a Restart Menu Bar button for when the menu bar gets stuck, for example on top of full-screen apps. Your layout is kept, and Thaw relaunches afterward. By @diazdesandi.
- **Move several items at once in Layout.** Command-click or Shift-click icons to select them, then drag any of them or right-click to move them all to another section in one go. Press Escape or click an empty spot to clear the selection. By @diazdesandi.

### Removed

- **Thaw Bar Only is gone.** It was already switched off, and its launcher icon, shortcut and stand-in icons went with it. Items you kept there are ordinary Hidden items. By @diazdesandi.

### Changed

- **A move macOS ignores falls back sooner.** When macOS doesn't act on a move, Thaw starts dragging the icon after 0.7 seconds instead of 1.2. By @diazdesandi.

#### Settings

- **Tools lists the resets before your layout backups.** Layout backups moved to the bottom of the page, so Troubleshooting and Reset come first. By @diazdesandi.
- **Troubleshooting has two fewer buttons.** "Reset Control Center" is gone: on macOS 27 it also erased your choices in System Settings > Menu Bar, and "Restore Missing Items" brings items back without deleting anything. "Quit and Clear Cache" is gone too: saved item pictures are now thrown away after every update, which is what that button was for. By @diazdesandi.
- **Search lists every section in menu bar order.** The order buttons and the per-section switches under Menu bar search are gone. By @diazdesandi.
- **Privacy has no Turn Everything Off button.** It switched off the two rows above it; turn those off directly. By @diazdesandi.
- **Allow an app for thaw:// links by choosing it.** Automation > Other apps > Choose App… opens a file picker instead of asking for a bundle ID. By @diazdesandi.
- **Automation is one short page.** Each row says what's set right now. Display and Space switching open in a sheet, and a script's timeout and on/off switch are in its ⋯ menu. By @diazdesandi.
- **Simple Mode has an All Settings button** in the toolbar, so you don't have to find Simple Mode in the ⋯ menu to leave it. By @diazdesandi.
- **"Show an item when its icon changes" moved to Visibility and lost its cooldown slider.** The same item can show itself again after 45 seconds, the old default. By @diazdesandi.
- **Spaces is part of Displays.** The page is now Displays & Spaces, with This Space and All Spaces below the display settings. Links and searches for Spaces open it. By @diazdesandi.
- **Triggers moved to Automation.** They're under "When an app runs", and links to Triggers open Automation. By @diazdesandi.
- **One choice for how a spacing change applies.** "When spacing changes" asks first, restarts menu bar apps right away, or waits until they restart. It replaces a picker and a switch and keeps what you had set. "Save spacing to every profile" is a switch now too. By @diazdesandi.
- **The spacing sliders fill out from Default,** so you can see whether you made spacing tighter or wider. By @diazdesandi.
- **The buttons in triggers and the Recovery window match the rest of Settings.** By @diazdesandi.
- **The Nightly update channel is called Alpha,** matching the version numbers it delivers. You stay on it. By @diazdesandi.

### Fixed

- **The tint and shape step aside in every full-screen app.** With the menu bar set to stay shown, they slid down onto the app's toolbar, or covered the menu bar items. Reported by @Parakeet709 in [#1229](https://github.com/thaw-app/Thaw/issues/1229). By @diazdesandi.
- **Switching profiles no longer turns off Always Hidden or "Move items that don't fit into Hidden".** A profile saved before you turned them on switched them back off whenever a display or Space changed. A profile can still turn Always Hidden on. By @diazdesandi.
- **Zen Mode keeps hover from revealing hidden items until you turn it off.** The lock came undone the next time a section hid, so Zen Mode seemed to do nothing. By @diazdesandi.
- **"Always show hidden items" stays on.** On a display where it's turned on, hidden items no longer hide again after a few seconds, and moving the pointer to another display no longer shows or hides them. By @malash.
- **Moving an item lands where you put it more often.** Before it moves an icon, Thaw checks that the icons around the new spot haven't moved, and it reads every saved position back from macOS. A move that didn't stick switches to dragging right away instead of waiting. By @diazdesandi.
- **Showing hidden items no longer reshuffles the visible ones.** When a hidden item had ended up among your visible items, showing the hidden section also rewrote the position of every visible item, which could move icons like Wi-Fi. By @diazdesandi.
- **Moving an item into a hidden section sticks.** Thaw waited for the icon to move while its section was hidden, gave up, and after two tries stopped saving its position. It now saves the position right away, and the icon takes it the next time the section is shown. By @diazdesandi.
- **An app with several icons keeps each one where you put it.** One of Droppy's icons could be saved under an entry macOS doesn't use, so it slid back into Hidden. By @diazdesandi.
- **A ⌘-drag isn't undone by Thaw's next write.** macOS saves every icon's position the moment a drag ends, and Thaw could overwrite that with what it had read just before. Thaw now leaves alone any position that changed since it last looked. By @diazdesandi.
- **Repairs no longer swap icons that were already in order,** and hidden items moved back beside a divider keep the order you set instead of coming back reversed. By @diazdesandi.
- **Thaw leaves Clock, Control Center, Live Activities and the camera indicator to macOS,** which places them itself, instead of saving positions macOS ignores. By @diazdesandi.
- **Two apps with the same saved position no longer swap places after a restart.** macOS breaks the tie by which app started first; Thaw now gives them their own positions when it rewrites that part of the menu bar. By @diazdesandi.
- **A failed save can no longer wipe macOS's saved menu bar positions.** When that file couldn't be read, Thaw wrote a new one in its place and lost every other item's position. Now it leaves the file alone. By @diazdesandi.
- **Turning on Always Hidden no longer sweeps your items into it.** Its divider could appear on the wrong side of the Hidden divider and stay there, and the next ⌘-drag then moved every item past it into Always Hidden. Thaw now puts the dividers back in order and ignores them while they are out of order. By @diazdesandi.
- **Items you move stay put when Thaw restarts or a display changes.** With a profile active, Thaw re-applied that profile's layout after every launch, display change and app restart, undoing anything you had moved since. It now applies a profile only when it switches to it. Reported in [#1314](https://github.com/thaw-app/Thaw/issues/1314). By @diazdesandi.
- **Showing Hidden no longer shuffles items that are already in place.** With Always Hidden on, Thaw judged Hidden items against Always Hidden's divider while that section was closed, where macOS leaves the divider beside the Hidden one. It then moved every Hidden item, one by one, to where it already was. By @diazdesandi.
- **Showing a hidden section no longer rewrites positions that are already right.** Thaw rewrote the spacing of every item in the section each time it was shown, which made macOS lay the bar out again. It now leaves them alone when they're already in order. By @diazdesandi.
- **A passing jumble no longer becomes your layout.** Thaw saved the live order every few seconds, including the moment after a wake, a display change or an app adding an icon, and then kept putting that order back. It now waits until the menu bar has been settled for twelve seconds, which outlasts the rewrite macOS makes ten seconds after an icon appears. By @diazdesandi.
- **An app with several icons no longer sets off a chain of repairs.** When macOS didn't move one of them, Thaw counted it as a failure, tried again on every reveal and re-spaced the items around it. When it can't tell whether a move worked, because the app has another icon or an item came or went meanwhile, Thaw now leaves that icon alone for a while. By @diazdesandi.
- **Thaw stops rearranging the menu bar on its own if its repairs keep going.** When automatic passes write more than four times in 30 seconds while you're not using the menu bar, they pause for a minute. Using the menu bar ends the pause. By @diazdesandi.
- **Thaw no longer puts its dividers back in order while hiding is changing.** macOS holds the menu bar's order still while it hides or shows items and for a few seconds after, so a fix written then was wasted or set off another one. Thaw now waits until the menu bar has settled. By @diazdesandi.
- **Using the menu bar stops Thaw's background tidying.** Starting a ⌘-drag, opening an item from the Thaw Bar, search or a hint, or showing a hidden section now calls off any automatic repair Thaw had planned, instead of letting it run on a menu bar you just changed. A layout you're looking at while a section is shown is also never saved as your order. By @diazdesandi.
- **Rearranging your displays is handled like plugging one in.** Thaw used to wait for the menu bar to settle only when the number of displays changed. Swapping a display, moving one in System Settings or picking another main display now gets the same wait, and Thaw doesn't save the order while an icon is still at the screen's left edge or above the menu bar. By @diazdesandi.
- **Hidden items stay hidden in Manual arrangement when an app starts.** Each time an app with a menu bar icon launched or restarted, or a display changed, Thaw read every item's section from where macOS had last placed it, which could move all your Hidden items back into Visible. It now does that only once, when Thaw itself starts. Reported by @promonteiro89 in [#1357](https://github.com/thaw-app/Thaw/issues/1357). By @diazdesandi.
- **Icons that turn up late after login get sorted.** Some apps add their menu bar icons a minute or more after you log in, and Thaw could miss them until something else changed. It now takes a quick look 20, 40, 60 and 90 seconds after it starts, and only does anything if the set of icons changed. By @diazdesandi.

## [3.0.0-alpha.9] - 2026-10-14
**macOS 27 only · Build 114**

Hey, we have a website! The docs, the changelog and the roadmap are at [getthaw.app](https://www.getthaw.app).

This build fixes bugs and tidies Settings. Features stay frozen for one more release.

After you update:

1. Open Settings > Layout. **Replace Control Center items** is one switch there now, and your earlier choices carry over.
2. Not sure which build to be on? See [Versions and update channels](https://www.getthaw.app/docs/thaw/versions#pick-an-update-channel).
3. If something looks wrong, [open an issue](https://github.com/thaw-app/Thaw/issues).

### Changed

#### Under the hood

- **Thaw looks for macOS's overflow arrow less often on an external display.** Once a minute there, where it looked every 12 seconds. A built-in display keeps that pace. By @diazdesandi.
- **Thaw has one dependency fewer.** It reads accessibility through its own code now, so the AXSwift6 package is gone. By @camguillory in [#1263](https://github.com/thaw-app/Thaw/pull/1263).

#### Settings

- **One switch replaces Apple's items.** Replace Control Center items in Layout also covers Time Machine and the Input Menu. Experiments had three switches for this. By @diazdesandi.
- **The macOS 27 limitations notice names Apple's own items.** It says which ones macOS hides or refuses to hide. By @diazdesandi.
- **The toolbar menu holds only what has no pane.** Show Descriptions, About, What's New and Check for Updates each have a row in a pane. Customize Sidebar is hidden in Simple Mode, where it did nothing. By @diazdesandi.
- **Automatic updates is one choice**, shown in About and in Privacy. Thaw has no analytics and no tracking; see [What Thaw sends over the network](https://www.getthaw.app/docs/thaw/network). By @diazdesandi.
- **The Always Hidden gesture reads as a sentence.** The row looked like a setting with nothing to change. By @diazdesandi.
- **Menu Bar Layout Access and Control Center App List say a relaunch may be needed.** [Permissions](https://www.getthaw.app/docs/thaw/permissions#menu-bar-layout-access) says what each one is for. By @diazdesandi.

### Fixed

#### Crashes

- **Thaw no longer crashes at launch when macOS lists an app twice.** It could crash again on every relaunch. Reported by @nebiros in [#1330](https://github.com/thaw-app/Thaw/issues/1330). Fixed by @diazdesandi.
- **Thaw no longer crashes when an app gives a malformed answer to an accessibility read.** It was rare and could happen whenever Thaw read the menu bar. Reported by @nebiros in [#1330](https://github.com/thaw-app/Thaw/issues/1330). Fixed by @diazdesandi, on accessibility code by @camguillory from [#1263](https://github.com/thaw-app/Thaw/pull/1263).

#### Icons in Layout and the Thaw Bar

- **Icons no longer turn into app icons when a capture is interrupted.** Narrow icons lost their picture until the next capture. Reported by @mrleblanc101, @ShashankKarpal and @psyrendust in [#1087](https://github.com/thaw-app/Thaw/issues/1087). Fixed by @diazdesandi.
- **A newly opened app's items show up sooner on a Mac with many apps running.** Thaw asked the new app last and often ran out of time. Found with a test app from @zhang-stephen in [#1087](https://github.com/thaw-app/Thaw/issues/1087). Fixed by @diazdesandi.
- **Opening the Thaw Bar no longer flashes your hidden items on the menu bar** when Screen Recording is off. [Screen Recording](https://www.getthaw.app/docs/thaw/permissions#screen-recording) is optional. Reported by EPIC Cy. Fixed by @diazdesandi.

#### Appearance

- **The split shape stays on with a long app menu.** When an app's menus reached your items, the items lost their border and tint. Reported by @Bluto-Nixon in [#1324](https://github.com/thaw-app/Thaw/issues/1324) and @jon-hotaisle in [#1061](https://github.com/thaw-app/Thaw/issues/1061). Fixed by @diazdesandi.
- **The appearance no longer covers the top of a fullscreen app.** The tint could reach well below the menu bar. Reported by @Parakeet709 in [#1229](https://github.com/thaw-app/Thaw/issues/1229). Fixed by @diazdesandi.
- **Thaw's memory no longer grows as it reads what is behind the menu bar.** Fixed by @diazdesandi.
- **The shape covers hidden icons macOS still draws.** When an app has icons in both Visible and Hidden, macOS keeps all of them on the bar, and the hidden ones sat outside the shape. Fixed by @diazdesandi.

#### Hiding and clicks

- **A click on a revealed item opens it after a restart.** When Thaw started at login with your other apps, a click on some hidden items closed the Hidden section again. Fixed by @diazdesandi.
- **A hidden app stays hidden when it adds an icon.** macOS 27 hides an app as a whole, so one new icon in Visible brought the app's other icons back. A new icon now joins them in Hidden. Fixed by @diazdesandi.

#### Order and moving

- **Items return to Visible while macOS is hiding one of them.** One item macOS hid on its own kept the others on the hidden side. Fixed by @camguillory in [#1316](https://github.com/thaw-app/Thaw/pull/1316).

#### Settings

- **"Don't ask again" sticks when you click Cancel** in the spacing prompt. A display change no longer asks and no longer relaunches apps. Reported and first fixed by @django23 in [#1319](https://github.com/thaw-app/Thaw/issues/1319) and [#1320](https://github.com/thaw-app/Thaw/pull/1320).
- **Each onboarding card opens the pane it describes.** Find anything and Reveal opened General, Thaw Bar opened Displays and Rules opened Automation. Fixed by @diazdesandi.
- **Settings search matches the panes.** It listed three things that no longer exist and missed five shortcuts: Swap, Open an item by letter, Reveal the menu bar, Zen Mode and Show Layout. Fixed by @diazdesandi.
- **Thaw stays quiet in the system log while Settings is open.** Fixed by @diazdesandi.
- **Full changelog in What's New opens the releases page.** It opened the repository's front page. Suggested by Keylag on Discord. Fixed by @diazdesandi.
- **Numbered steps in What's New are a list again.** They ran together into one paragraph. Fixed by @diazdesandi.

### Known issues

- **The Game Mode indicator can't be hidden.** The alpha.8 notes said it could be moved and hidden, but it stays on the menu bar.
- **Home and other pinned Control Center items leave the menu bar while Hidden is closed**, if you use Standard or Everything. Layout marks them. Thaw cannot keep them on the bar.
- **Siri does not run Thaw's actions when you ask by voice.** On macOS 27 it answers with a description or says it cannot search in Thaw. The same actions work from Shortcuts and Spotlight.
- **Clicks in Settings land below the control on some Macs.** Reported by @n0tishaan in [#1265](https://github.com/thaw-app/Thaw/issues/1265) and @Mudflapper in [#1244](https://github.com/thaw-app/Thaw/issues/1244). We could not reproduce it. If it happens to you, [send us a log](https://www.getthaw.app/docs/thaw/frequent-issues#before-you-file-a-bug) from this build.

## [3.0.0-alpha.8] - 2026-10-11
**macOS 27 only · Build 113**

This build is mostly bug fixes. Features are frozen for the next two releases, which will only fix bugs.

After you update:

1. Open Settings > Layout and look at **Hiding method**. Your earlier choice carries over.
2. If Thaw's icon is missing, open Settings. A warning takes you to System Settings > Menu Bar.
3. If something looks wrong, [open an issue](https://github.com/thaw-app/Thaw/issues).

### New

- **Choose how items are hidden in one place.** Layout has a Hiding method picker. Native keeps Live Activities, the camera indicator and Apple's own items on the menu bar. Standard hides any app's items. Everything also hides Clock, Control Center and Siri. It replaces a switch in General and one in Layout. Prompted by Probert on Discord, who could no longer hide Control Center after updating. By @diazdesandi.
- **Move and hide the Game Mode indicator.** Spotted in a screenshot from mrleblanc101 on Discord. By @diazdesandi.
- **Layout marks items macOS removes on its own.** With Standard or Everything, macOS takes items you pinned from Control Center, such as Home, off the menu bar while other icons are hidden. Their tiles now carry a badge that says so. By @diazdesandi.
- **Layout shows where a drag will land.** A line in your accent color marks the spot while you drag an item, or a group inside its own section. By @diazdesandi.
- **Experimental: use Thaw without Accessibility.** Choose "Continue without Accessibility" in the permissions window. You pick whole apps to hide from Thaw's menu, and a click on its icon shows or hides them. Arranging items, the Thaw Bar and search need Accessibility. By @diazdesandi.
- **Experimental: arrange your layout in its own window.** Settings > Layout has a Pop Out Editor button under the bars. The window has one row per section, and you drag items inside a row or from one row to another. Item menus, keyboard moves and spacers are still only in Settings > Layout. By @diazdesandi.

### Changed

- **An imported profile's scripts are switched off until you turn them on.** Applying a profile from a file used to run the scripts it named. They still come in with the profile, so you can read the path first. By @diazdesandi.
- **Thaw changes the menu bar's order one step at a time**, and what you ask for goes first. By @diazdesandi.
- **The "out of reach" warning in Layout lists fewer apps and says what to do.** It leaves out apps you switched off in System Settings > Menu Bar and apps with no menu bar item right now. If an app's icon is missing too, quit and reopen that app. Otherwise relaunch Thaw; the button now says so. Reported by Andrew (andrwmai) on Discord, whose switched-off apps were listed on every launch. By @camguillory in [#1272](https://github.com/thaw-app/Thaw/pull/1272).
- **Thaw reads the menu bar faster**, most of all when one of your apps is slow to answer. By @diazdesandi.
- **A drop in Layout reaches the menu bar sooner on a Mac with many apps running.** Thaw used to read every app's items again around each move, which could take several seconds. By @diazdesandi.
- **Thaw does less while the menu bar sits idle**, if you use a tint, border or shadow. By @diazdesandi.
- **Layout shows one warning at a time**, the most serious first. Its tips wait while something is broken. By @diazdesandi.
- **No more alert at launch offering Native hiding.** The Hiding method picker explains both where you choose. By @diazdesandi.
- **Hiding method explanations are two short lines each:** what a method keeps or hides, then what it costs. By @diazdesandi.
- **"Allow hiding Apple's own menu bar items" is now the Everything method**, so Layout has one control for hiding, not two. By @diazdesandi.
- **General says what hiding the Thaw icon does.** The section dividers shrink with it, and the note tells you what to do if items land in the wrong section. By @diazdesandi.

### Fixed

#### Hiding and sections

- **New items go to the section you chose.** With New Items set to Hidden or Always Hidden, they used to stay in Visible. Fixed by @diazdesandi.
- **Thaw records a ⌘-drag between sections.** Found in a log from Keylag on Discord. Fixed by @diazdesandi.
- **A ⌘-drag opens the sections**, so you have room to drop between the dividers. Reported by mrleblanc101 on Discord. Fixed by @diazdesandi.
- **Native hiding stays chosen** after a launch where it could not start. It used to switch itself off. Reported by Keylag on Discord. Fixed by @diazdesandi.
- **Thaw stops moving Home on every reveal.** It happened with the Thaw icon hidden. Fixed by @diazdesandi.
- **A Live Activity shows in Layout and stays where macOS puts it.** Thaw used to try to move and hide it, which took the cursor for a few seconds and ended in an error. Its icon now shows too. Fixed by @diazdesandi.
- **Hidden items go back sooner after you open Notification Center from the Clock.** With a widget on the desktop, Thaw kept them out longer than it needed to. Fixed by @diazdesandi.
- **An item you open from search or the Thaw Bar hides again while another app keeps a pop-up window open.** It used to stay on the menu bar until you relaunched Thaw. Fixed by @camguillory in [#1284](https://github.com/thaw-app/Thaw/pull/1284).

#### Order and moving

- **Your order survives an unlock while displays reconnect.** Visible icons used to come back reversed, and some changed section. Fixed by @camguillory in [#1267](https://github.com/thaw-app/Thaw/pull/1267).
- **Thaw keeps applying your layout.** It could stop until you relaunched. Fixed by @diazdesandi.
- **You can move items pinned from Control Center**, such as Home or a second Control Center. Reported by mrleblanc101 on Discord. Fixed by @diazdesandi.
- **Stand-ins for Apple's items stay where you put them** after a relaunch, and they pick up a spacing change. Fixed by @diazdesandi.
- **Moves start on a Mac with many apps running.** Fixed by @diazdesandi.
- **Layout shows items folded behind macOS's overflow arrow in your order.** The Visible bar used to show them in the order macOS stacked them. Fixed by @camguillory in [#1285](https://github.com/thaw-app/Thaw/pull/1285).
- **With Native hiding, an item you move lands where you dropped it.** It could jump to the far end of the menu bar. Fixed by @diazdesandi.
- **Moves work on a display above your main one.** Layout used to report "Reorder move failed". Fixed by @camguillory in [#1292](https://github.com/thaw-app/Thaw/pull/1292).
- **The menu bar holds still while an item is moving.** Opening the Thaw Bar or Layout could shift the other items under it. Fixed by @camguillory in [#1295](https://github.com/thaw-app/Thaw/pull/1295).
- **A group that macOS will not move no longer keeps Layout dimmed.** Thaw used to keep retrying. It now stops after one try and tells you. Fixed by @diazdesandi.
- **Moving one of Droppy's three icons no longer leaves the other two in Hidden.** Fixed by @diazdesandi.
- **An item you drop beside one of Apple's items lands where you dropped it.** It could land one place short, and Thaw then took the cursor to finish the move. Fixed by @diazdesandi.

#### Thaw's icon, the Thaw Bar and Tools

- **Thaw stops trying to bring its icon back while macOS has it switched off.** The warning also shows in Layout, and when the Thaw icon is hidden. Fixed by @diazdesandi.
- **Thaw's icon shows up at launch on Macs where it sometimes did not.** Fixed by @diazdesandi.
- **Thaw's icon stays on a display to the left of your main one**, and the menu bar stops shuffling around it. Fixed by @camguillory in [#1286](https://github.com/thaw-app/Thaw/pull/1286).
- **Liquid and Dynamic glass reach the Thaw Bar's corners.** They fell short with square corners, in vertical and grid layouts, and on notched displays. Reported by Etsef Zale on Discord. Fixed by @diazdesandi.
- **"Reset saved item positions" resets them on macOS 27.** Fixed by @camguillory in [#1269](https://github.com/thaw-app/Thaw/pull/1269).
- **Resetting Control Center, resetting positions and restoring a backup wait for a move to finish.** Fixed by @camguillory in [#1296](https://github.com/thaw-app/Thaw/pull/1296).

#### Smaller things

- **Icons in Layout and the Thaw Bar show up sooner.** Thaw used to wait five to seven seconds for some of them. Fixed by @diazdesandi.
- **"Move to" works in Manual arrangement**, from an item's menu, from search and from the Thaw Bar. Fixed by @diazdesandi.
- **Thaw keeps its item icons while none of its windows is open**, so they don't load again. Fixed by @diazdesandi.
- **A reveal no longer waits behind Thaw's own repairs.** Fixed by @diazdesandi.
- **A display change still restores your layout** when the spacing check has nothing to apply. Fixed by @camguillory in [#1268](https://github.com/thaw-app/Thaw/pull/1268).
- **Layout's bars widen with the Settings window**, so long sections need less scrolling on a large display. Reported by @ylluminate in [#1277](https://github.com/thaw-app/Thaw/issues/1277). Fixed by @camguillory in [#1283](https://github.com/thaw-app/Thaw/pull/1283).
- **Hidden items no longer make Thaw read the menu bar three times.** A check counted where macOS parks them and failed on most reads. Fixed by @camguillory in [#1270](https://github.com/thaw-app/Thaw/pull/1270).
- **Icons still load when Thaw's capture helper restarts** while two captures are running. Fixed by @camguillory in [#1271](https://github.com/thaw-app/Thaw/pull/1271).
- **Icons stay as they are when you switch displays.** With two displays, thin icons and items behind the overflow arrow used to turn into app icons. Fixed by @camguillory in [#1293](https://github.com/thaw-app/Thaw/pull/1293).
- **Thaw no longer crashes while the Thaw Bar opens and closes.** Fixed by @camguillory in [#1294](https://github.com/thaw-app/Thaw/pull/1294).
- **Thaw should no longer crash after running for a long time.** We saw it once, after about ninety minutes. Fixed by @diazdesandi.

#### Shortcuts, Spotlight and Control Center

- **Thaw's actions work.** Run from Shortcuts, Spotlight or a Control Center control, they used to do nothing. Fixed by @diazdesandi.

### Known issues

- **Home and other pinned Control Center items leave the menu bar while Hidden is closed**, if you use Standard or Everything. Layout marks them. Thaw cannot keep them on the bar.
- **Siri does not run Thaw's actions when you ask by voice.** On macOS 27 it answers with a description or says it cannot search in Thaw. The same actions work from Shortcuts and Spotlight.
- **Clicks in Settings land below the control on some Macs.** Reported by @n0tishaan in [#1265](https://github.com/thaw-app/Thaw/issues/1265) and @Mudflapper in [#1244](https://github.com/thaw-app/Thaw/issues/1244). This build logs the Settings window's size to help us find the cause.

## [3.0.0-beta.2] - 2026-10-07
**macOS 27 only · Build 112**

### New

- **Triggers can show items while an app runs**, even in the background. When it quits, they go back to your saved layout. Added by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Launchers can open menu bar items and apply profiles** through `thaw://` URLs. Floe works without setup. Added by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Restore missing menu bar items**, in Troubleshooting, brings back stuck items and keeps your saved layout. Added by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Gradients can run at any angle.** A new slider in Appearance sets it. Gradients you already use look the same. Suggested by Danilo Carvalho (danmnesiac) on Discord. Added by @diazdesandi.
- **Layout shows when macOS won't let an icon follow its section.** A badge on the item explains why. Added by @camguillory in [#1254](https://github.com/thaw-app/Thaw/pull/1254).

### Changed

- **Automatic overflow is off by default.** If you set it yourself, your choice stays. By @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **A gold app icon** and a matching accent color. By @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **About has a new layout**, a sidebar entry and a Credits page. By @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Release notes and Credits use the same text sizes as Settings.** By @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Menu bar history is gone**, with its click history and unused-item suggestions. Thaw clears the recorded history on launch. Layout backups and hidden items are unaffected. By @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).

### Fixed

#### Missing icons and search

- **Thaw says when macOS is blocking its icon.** A warning under "Show Thaw icon" points you to System Settings > Menu Bar. Reported by @promonteiro89 in [#1232](https://github.com/thaw-app/Thaw/issues/1232). Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Thaw warns when apps it hid are still hidden** after a launch where it couldn't show them again. The warning in General opens Tools, where you can restore them. Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Items show in the menu bar again with the Thaw Bar turned off.** The bar could show only the section markers. Reported by @daschles in [#1228](https://github.com/thaw-app/Thaw/issues/1228). Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Menu bar search keeps the keyboard** after a search with no matches, and when you open it again. Reported by Jam and krossen6 on Discord. Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).

#### Items and previews

- **Layout previews follow each item's current position.** Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Simple Mode previews stay up to date.** Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Amphetamine, Rectangle and OneDrive stay hidden** across title changes and restarts. Reported by Mason_Boom and xX-Mordran-Xx on Discord. Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Items parked off the menu bar no longer count toward overflow.** Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Clock, Control Center and Siri stay in view** with Live Activities and the camera indicator shown. Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).

#### Appearance, Thaw Bar and Displays

- **Appearance detects a menu bar that hides automatically.** Reported by @lyramsr in [#1217](https://github.com/thaw-app/Thaw/issues/1217). Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Split pills cover status items on secondary displays.** Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Clicking Thaw's icon after it moves** no longer closes and reopens the Thaw Bar. Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **The Thaw Bar no longer turns gray with black icons** when "Thaw Bar own look" is off. Reported by @scsyc in [#1222](https://github.com/thaw-app/Thaw/issues/1222). Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **"When applying spacing" is back in Displays.** "Wait until next restart" saves the spacing without relaunching apps. Reported by @netheremp in [#1230](https://github.com/thaw-app/Thaw/issues/1230). Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).

#### Moving and arranging

- **Moves work while another app is slow to respond.** One busy app, such as Google Drive in the middle of a sync, used to block every move. Fixed by @camguillory in [#1233](https://github.com/thaw-app/Thaw/pull/1233).
- **Reordering in Layout works with the Thaw icon hidden.** Drops used to save the order without moving anything. Fixed by @camguillory in [#1234](https://github.com/thaw-app/Thaw/pull/1234).
- **Dragging one Stats item moves only that item.** After updating, you may need to place your Stats items once more. Fixed by @camguillory in [#1235](https://github.com/thaw-app/Thaw/pull/1235).
- **A second display no longer scrambles your saved order.** Items used to jump to the end of the menu bar after a reveal. Fixed by @camguillory in [#1241](https://github.com/thaw-app/Thaw/pull/1241).
- **Some items no longer take seconds to move.** Thaw drags them right away. Fixed by @camguillory in [#1251](https://github.com/thaw-app/Thaw/pull/1251).

#### Saved order and Manual arrangement

- **A new or temporary icon no longer scrambles your order.** When an item arrives, Thaw keeps the order you saved. Reported by HiroMike on Discord. Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).
- **Layout works in Manual arrangement.** You can drag, sort and use the keyboard there to move items between sections. Reported by HiroMike on Discord. Fixed by @diazdesandi in [#1223](https://github.com/thaw-app/Thaw/pull/1223).

#### Icons in Layout and the Thaw Bar

- **Stats icons show up** where they used to be blank or out of date. Fixed by @camguillory in [#1236](https://github.com/thaw-app/Thaw/pull/1236).
- **Items that report an oversized icon appear in Thaw.** You can now show, hide and move them. Fixed by @camguillory in [#1240](https://github.com/thaw-app/Thaw/pull/1240).
- **Layout keeps real icons while you work in another app.** They used to turn into app icons after 30 seconds. Fixed by @camguillory in [#1246](https://github.com/thaw-app/Thaw/pull/1246).
- **Icons next to a hidden Thaw icon keep their real look.** Fixed by @camguillory in [#1247](https://github.com/thaw-app/Thaw/pull/1247) and [#1252](https://github.com/thaw-app/Thaw/pull/1252).
- **Icons with their own background keep it**, such as Krisp's white square. Fixed by @camguillory in [#1264](https://github.com/thaw-app/Thaw/pull/1264).

#### Several displays and a full menu bar

- **Icons load sooner in Layout with several displays.** They could take about 19 seconds and show app icons in the meantime. Fixed by @camguillory in [#1248](https://github.com/thaw-app/Thaw/pull/1248).
- **Thaw recognizes the menu bar's overflow arrow in every language.** On non-English systems Thaw could save it as an app's icon, and opening the Thaw Bar made icons blink. Fixed by @camguillory in [#1257](https://github.com/thaw-app/Thaw/pull/1257).
- **Clicks in empty menu bar space work on a full notched bar.** Right-clicking opens Thaw's menu there, and click, hover and scroll show your items. Fixed by @camguillory in [#1258](https://github.com/thaw-app/Thaw/pull/1258).
- **The Thaw Bar shows real icons when the menu bar is full**, where it used to show an app icon for every item. Fixed by @camguillory in [#1259](https://github.com/thaw-app/Thaw/pull/1259).
- **A Thaw Bar opened at the pointer stays put.** It used to jump across the screen when you moved the mouse over an item. Fixed by @camguillory in [#1249](https://github.com/thaw-app/Thaw/pull/1249).

#### Menus and permissions

- **Menus opened from the Thaw Bar appear at their icon.** They could open at the top-left corner of the screen. Reported by @steermomo in [#1225](https://github.com/thaw-app/Thaw/issues/1225) and confirmed by @daschles. Fixed by @diazdesandi.
- **System Settings no longer opens behind the Screen Recording prompt.** Thaw waits for your answer first. Fixed by @camguillory in [#1243](https://github.com/thaw-app/Thaw/pull/1243).

## [3.0.0-beta.1] - 2026-10-02
**macOS 27 only · Build 111 · First beta**

> [!IMPORTANT]
> **This is the first 3.0.0 beta.**
>
> Beta is the default update channel. Choose Beta or Nightly in About Thaw, from the ⋯ menu in Settings.

> [!NOTE]
> **Updating from alpha 7**
>
> Alpha 7 couldn't find beta 1 because its updater only checked the alpha channel. We've fixed the update feed, so Check for Updates can now offer beta 1 without a manual download. The app itself hasn't changed.
>
> After updating, choose **Beta** in About Thaw to receive later betas. If you previously selected Alpha/Nightly, that choice carries over and excludes later beta releases. This update requires macOS 27; nothing changes for macOS 26 users.

> [!NOTE]
> **Missing a fix?**
>
> If your issue isn't fixed in this build, comment on it. Thank you to everyone who sent logs, recordings and crash reports.

> [!NOTE]
> **A leaner Thaw**
>
> We're trimming, tidying and improving the interface over the next betas. If something feels cluttered, confusing or missing, tell us on GitHub or Discord. Help is appreciated.

> [!TIP]
> **The short version**
>
> **What's new**
> - New option to show Live Activities and the camera indicator while apps are hidden.
> - Folders, opening items by letter, and rounded screen corners.
> - Pick the icon Thaw shows for any item.
> - Open hidden items in the menu bar, under their own icon.
> - One menu for every item, and fewer settings.
>
> **What's fixed**
> - Settings no longer crashes on notched MacBooks, or at 110% zoom.
> - Passwords' menu bar key can move to Hidden.
> - "Who arranges items" is now Item arrangement, and says what it does.
> - Thaw no longer reorders the menu bar around its own icons, or when it runs out of room.
> - The camera and microphone indicators stay in view with the Live Activities option on.
> - Fast User Switching, AirDrop, Focus and Now Playing stay reachable.
> - macOS's » button works again on notched MacBooks.

Thanks to your support, Thaw is now part of the Vercel Open Source Program.

[![Vercel OSS Program](https://vercel.com/oss/program-badge-2026.svg)](https://vercel.com/open-source-program)

### New

#### Folders, letters and corners

- **Folders.** Right-click an item group and choose Show as a Folder. Each folder can have its own icon and color.
- **Open an item by letter** with a shortcut from Settings > Shortcuts.
- **Rounded screen corners** in Settings > Appearance.

#### Icons and menus

- **Thaw uses the app's own icon** where it has no picture of an item. Reported by @mrleblanc101 in [#1087](https://github.com/thaw-app/Thaw/issues/1087).
- **Choose Icon…** picks any image the app ships, or a file of your own. Requested by @Snowman833 in [#912](https://github.com/thaw-app/Thaw/issues/912).
- **One menu for every item** in Layout, search and the Thaw Bar.

#### Show Live Activities and the camera indicator

- **A new option in Settings > General** keeps Live Activities and the camera and microphone indicators on the menu bar while apps are hidden, and stops hidden items from flashing when Notification Center opens.
- **It's in beta and off by default.** Thaw offers it once at launch and asks for access to one file.
- **The camera and microphone indicator stays in Visible.** It could land among hidden items and stay out of sight.
- **An app Control Center doesn't know stays on the bar** instead of switching the option back to the usual hiding, which hid the indicators again.

#### Open hidden items in the menu bar

- **Open hidden items in the menu bar**, in Settings > Thaw Bar, shows a hidden item in the menu bar and opens its menu under the icon, from the Thaw Bar, search or a shortcut. Off, the menu opens without the icon, as before.
- **An app that ignores the click** still opens without its icon.

### Apple's items Thaw can't hide

Switches in Settings > Experiments swap these for Thaw icons you can move or hide.

- **New: Replace Input Menu**, with your keyboard layouts.
- **Fast User Switching, AirDrop, Focus and Now Playing are replaced wherever they sit.** Reported by @joaofrgomes in [#1196](https://github.com/thaw-app/Thaw/issues/1196).
- **Replacement icons look right** and survive a relaunch.

### Settings

- **Update channels.** Choose Beta or Nightly in About Thaw, from the ⋯ menu in Settings.
- **An update's notes open in What's New** before you install.
- **Item arrangement** says what Automatic and Manual do. Reported by @KyNorthstar in [#1212](https://github.com/thaw-app/Thaw/issues/1212).
- **Dashed and dotted borders** in Appearance.
- **Fewer settings.** Anything you changed still applies.
- **Tidier pages**, buttons and sidebar: one shorter list, a subtitle under each pane title, and Swap, Zen Mode and About in the toolbar's menu.
- **Roomier Layout pane.** Each section's bar gets its own card at full width, with its name above it.

### Fixed

- **Settings no longer crashes** on notched MacBooks or at 110% zoom. Reported by @ifangxiang and @NickBenthem in [#1194](https://github.com/thaw-app/Thaw/issues/1194).
- **Thaw no longer reorders the menu bar around its own icons.**
- **Unplugging a display no longer quits menu bar apps.** A different spacing on each display used to relaunch every app with a menu bar item, Chrome included. The new spacing now applies the next time those apps launch, or at once with Reapply Spacing. [#1215](https://github.com/thaw-app/Thaw/issues/1215)
- **A full menu bar stays in order.** When macOS has no room to draw some Visible items, Thaw moves the extra ones to Hidden instead of rearranging the bar again and again.
- **Apps with more than one icon stay where you put them.**
- **Items keep their section** when you reorder Hidden or Always Hidden in Layout.
- **The menu bar is no longer covered** while Thaw updates item pictures.
- **Thaw waits while the screen is locked** instead of updating pictures and positions against the lock screen.
- **Apple's items keep their pictures** on taller notched menu bars.
- **The menu bar background follows reveals at once**, on the right display.
- **The Thaw Bar stays put** when the Thaw icon is turned off.
- **A divider you ⌘-drag stays where you put it**, and the items it passes change section with it.
- **Manual arrangement keeps sections in step with the menu bar.** Drag an item past a divider to change its section; Layout no longer moves items Thaw can't.
- **Hover reveals close again** a second after the pointer leaves the menu bar, instead of waiting for a click.
- **The Thaw Bar captures only missing pictures** when it opens, instead of revealing the whole section.
- **Hidden items open reliably**, and open in the Thaw Bar when the menu bar is full. Reported by @Kodiak-01 in [#1115](https://github.com/thaw-app/Thaw/issues/1115).
- **macOS's » button works** on notched MacBooks. Reported by @joaofrgomes in [#1195](https://github.com/thaw-app/Thaw/issues/1195).
- **Passwords' menu bar key can move to Hidden.** [#1205](https://github.com/thaw-app/Thaw/issues/1205)
- **Siri stays put** when you move other items.
- **An app's items stay together**, and Layout says when one is hidden with its app.
- **Items hidden beside the notch come back** on a wider display. Reported by @shaneoreilly in [#1106](https://github.com/thaw-app/Thaw/issues/1106).
- **Wide items keep their picture.** Reported by @thomast8 in [#1204](https://github.com/thaw-app/Thaw/issues/1204).
- **Item pictures survive a relaunch** and no longer pick up specks from busy wallpapers.
- **Other apps stay in the background** while Settings is open. Reported by @joaofrgomes in [#1197](https://github.com/thaw-app/Thaw/issues/1197).
- **Clicks near the clock in full-screen apps** no longer open Notification Center. Reported by @apaeffgen in [#1191](https://github.com/thaw-app/Thaw/issues/1191).
- **Thaw is faster**: the accessibility helper starts, and swaps and reveals do less work.

### Known issues

- **"Broadcast Message … NSAccessibilityException" in every Terminal window.** An older app whose menu bar item uses AppKit's legacy status-item API throws when Thaw reads the item, and macOS broadcasts the error to all terminals. To find the app, run `log show --last 10m --style compact --predicate 'eventMessage CONTAINS "NSAccessibilityException"'` while it happens; the process name in each line is the app. Quitting or updating that app stops the messages. [#1214](https://github.com/thaw-app/Thaw/issues/1214)

### Still under investigation

- **Thaw may not stay the frontmost app.** Tell us if it still happens. [#1167](https://github.com/thaw-app/Thaw/issues/1167)
- **Uneven gaps after a spacing change.** [#1126](https://github.com/thaw-app/Thaw/issues/1126)
- **Webcam and microphone controls can be hard to reach.** [#1174](https://github.com/thaw-app/Thaw/issues/1174)
- **Item positions with a right-to-left language.** [#1063](https://github.com/thaw-app/Thaw/issues/1063)

### Thank you

- @KyNorthstar, the Item arrangement wording ([#1212](https://github.com/thaw-app/Thaw/issues/1212))
- @ifangxiang and @NickBenthem, the Settings crash ([#1194](https://github.com/thaw-app/Thaw/issues/1194))
- @joaofrgomes, the » button, Typeface and Fast User Switching ([#1195](https://github.com/thaw-app/Thaw/issues/1195), [#1196](https://github.com/thaw-app/Thaw/issues/1196), [#1197](https://github.com/thaw-app/Thaw/issues/1197))
- @shaneoreilly, @Kodiak-01 and @thomast8, hidden and wide items ([#1106](https://github.com/thaw-app/Thaw/issues/1106), [#1115](https://github.com/thaw-app/Thaw/issues/1115), [#1204](https://github.com/thaw-app/Thaw/issues/1204))
- @mrleblanc101 and @Snowman833, item icons ([#1087](https://github.com/thaw-app/Thaw/issues/1087), [#912](https://github.com/thaw-app/Thaw/issues/912))
- @apaeffgen, Notification Center ([#1191](https://github.com/thaw-app/Thaw/issues/1191))
- lyly and influx on Discord, missing items and live wallpapers
- Andrew, ꩜ツ iamnotacat ツ꩜, xX-Mordran-Xx, Kristian Kruse, katlaland and Fofer on Discord, testing, logs and reports across many issues

## [2.1.0-beta.6] - 2026-10-01
**macOS 26 only · Build 62**

Thaw stops rearranging your menu bar in a loop, drops into Always Hidden stay put, and macOS 27 users are pointed at the right update channel.

### New

- **Opened items can stay a while after their menu closes.** A hidden item you open from search or the Thaw Bar went back as soon as its menu closed, so one click in the wrong place sent it away and you had to find it again. "Hide opened items again after" (Settings > General > After revealing) keeps it in the menu bar for up to 30 seconds after the menu closes. It starts at 0 seconds, which works as before. [#342](https://github.com/thaw-app/Thaw/issues/342)
- **Thaw pauses its own moves when they go wrong.** When the menu bar kept putting an item back, Thaw could drag it again and again, so your icons shuffled around. Failed moves also kept hiding the pointer while Thaw retried. Thaw now notices both and pauses its automatic moves for a minute, and longer if it happens again. Your own drags always go through, and a drag that lands ends the pause.

### Fixed

1. **Items dropped into Always Hidden stay there.** When Always Hidden held only a Control Center item whose app Thaw couldn't identify, a dragged item landed off-screen and jumped back to the visible section. Layout now places the drop at the edge of the section, and no longer lets you drag that Control Center item while it's parked out of sight. [#1190](https://github.com/thaw-app/Thaw/issues/1190)
2. **The Thaw icon stays put after reconnecting a display on a notched Mac.** While macOS briefly reported Control Center in the wrong place, Thaw could restore your saved layout against that position and move the Thaw icon far to the left. It now waits for the menu bar to settle first.

### Updates

- **The macOS 27 notice sends you to beta updates.** If you run this version on macOS 27, the notice now says support comes through the alpha and beta channels, and its button switches you to beta updates. Until the first 3.0 beta is out, the beta channel on macOS 27 also offers the 3.0 alphas, so there's always a build that runs. Nothing changes on macOS 26.
- **Under the hood.** A large cleanup: shorter code comments, less unused code, and the biggest source files split up. None of it should change how Thaw behaves. If something does, please report it.

## [3.0.0-alpha.7] - 2026-09-25

**macOS 27 only · Build 108 · Beta candidate**

> [!IMPORTANT]
> **This is a beta candidate.**
>
> If nothing serious turns up in this build, it becomes 3.0.0-beta. Please report anything that looks like a regression from alpha.6.

> [!NOTE]
> **Missing a fix?**
>
> If an issue you reported is not fixed in this build, comment on it and tell us. Where a fix came from a report, it names that report. Thank you to everyone who sent logs, recordings and screenshots, on GitHub and on Discord.

> [!TIP]
> **The short version**
>
> **What's new**
> - Stand-ins for Apple items Thaw can't hide, Time Machine included (Settings > Experiments).
> - Swap answers instantly, and Layout and the Thaw Bar work from the keyboard.
> - A redesigned Appearance pane whose glass and colors can follow your system settings, and a Thaw Bar preview that shows the bar on your desktop.
> - Layout points out items behind the notch and items you don't use.
> - Settings use one name for each thing, and every problem message says what to do.
>
> **What's fixed**
> - Clicking the clock no longer flashes your hidden items, and the blue screen-recording dot is gone.
> - A click on the menu bar reveals hidden items right away.
> - A second display works like the first, and on a notched MacBook the Thaw icon no longer gets stuck under the notch.
> - Bluetooth and Wi-Fi hide and reveal like other items, and System Settings switches no longer stay off.
> - Apps that put a count or a date in their menu bar item stay where you put them.
>
> **What's coming in the beta**
> - Fewer settings: some become default behavior, and experiments graduate or go.
> - Dragging an Apple item Thaw can't hide into Hidden puts a stand-in there for you.
> - Command-Z undoes a mouse drag in Layout.
> - Next up: the scripts feature from Thaw 2.1.0.
>
> The full plan is under "What's next for 3.0.0-beta" below.

### New

#### Stand-ins for Apple items Thaw can't hide (Experiments)

macOS 27 won't let Thaw hide some Apple items, and it removes others completely while they sit in Hidden. These experiments put a Thaw icon in their place. It does the original's main job, and you can hide and order it like any other item. Find them in Settings > Experiments.

- **Time Machine can be hidden now.** Turn on "Replace Time Machine" and Thaw swaps Apple's icon for its own, in the same spot. Its menu has Back Up Now, Browse Time Machine Backups and Time Machine Settings. Reported by @nullsin in [#1153](https://github.com/thaw-app/Thaw/issues/1153).
- **Focus stays reachable while it's hidden.** macOS removes Focus from the bar when it sits in Hidden. The stand-in shows which Focus is on, using that Focus's symbol when macOS lets apps draw it. Reported by @jmstacey in [#1124](https://github.com/thaw-app/Thaw/issues/1124).
- **The Focus stand-in asks for one folder, not Full Disk Access.** The first time, its menu offers "Allow Access to Focus…". Pick the DB folder it shows, and it reads your Focus status from then on. It can show the active Focus but can't switch modes; its menu links to Focus settings for that.
- **AirDrop stays reachable while it's hidden.** Its stand-in opens AirDrop and AirDrop settings.
- **Now Playing stays reachable while it's hidden.** Its stand-in has Play/Pause, Next Track and Previous Track. macOS keeps the track name private to its own apps, so the stand-in can't show what's playing.
- **Fast User Switching stays reachable while it's hidden.** Its stand-in shows your name and offers Lock Screen, Login Window and Users & Groups settings.
- **Getting the original back is one drag.** Move a stand-in to Visible and the Apple item returns in its place. Quitting Thaw, or turning the switch off, always puts every original back.

#### Swapping

- **Swap answers the moment you press it.** It used to wait until every item had been dragged back into its own order, 10 to 40 seconds by one reporter's count, before the Swap button worked again. The groups now trade places immediately and the ordering finishes in the background.
- **Two quick swaps land where they started.** A second swap now works from where the first one was headed, not from a half-finished bar.
- **A click on the Thaw icon can swap.** A new setting, off by default, makes a plain click on the icon swap Visible and Hidden. Option-click, double-click and right-click keep their usual actions.

#### Layout from the keyboard

- **Tab moves into the Layout editor's rows.** Items show the standard focus ring. Left and Right move between items, Up and Down between sections.
- **Home and End jump to either end.** Command-Left and Command-Right do the same.
- **Option-arrow keys move the focused item.** Option-Left and Option-Right move it one place. Option-Up and Option-Down, or Command-1, 2 and 3, move it to another section.
- **Space or Return opens the item's inspector.** Control-Return or Shift-F10 opens its menu.
- **Command-Z undoes a keyboard move.** Mouse drags can't be undone yet.
- **VoiceOver announces every move** and gains Move left and Move right actions.

#### Undo for profiles

- **Command-Z undoes profile changes.** That covers creating, duplicating, renaming, deleting and Save Current. Shift-Command-Z redoes.
- **A deleted profile comes back exactly as it was.** It returns to its place in the list with its display and Space links, and it's active again if it was before.
- **Undoing a Save Current doesn't touch your menu bar.** It restores the profile's saved contents only. Saving to all profiles undoes in one step.
- **The delete confirmation now says you can undo it.**

#### Small helpers

- **Items behind the notch are pointed out.** On a notched MacBook, the Layout pane names the items the notch covers and moves them to Hidden in one click, where they open from the Thaw Bar. Close the hint and it stays away for a month.
- **Items you don't use are pointed out.** With the "Menu bar history" experiment on, the Layout pane suggests moving items you haven't clicked in 30 days to Hidden, and the item inspector shows when each item was last clicked.
- **The Thaw menu shows how many items each section holds**, so you know before opening it.
- **The Thaw Bar works from the keyboard.** Open it with its keyboard shortcut, move with the arrow keys, and press Return or Space to click the highlighted item.

### Settings

- **Settings opens on the macOS 27.2 beta.** Opening Settings, or checking for updates, crashed every time. The crash was inside macOS's own sidebar list, so on 27.2 the sidebar is built a different way; the gaps between its groups are a little wider there. Reported by @Mudflapper, @lucifercraig12345-create and @MHX792 in [#1153](https://github.com/thaw-app/Thaw/issues/1153).
- **"What Thaw sees" shows your menu bar again.** Capture Now in Settings > Privacy always said nothing was captured and blamed the Screen Recording permission. Reported by crazyJosh on Discord.
- **The Settings toolbar works like Xcode's.** Back and forward move through the panes you've visited, with Command-[ and Command-].
- **The active profile sits in the middle of the toolbar**, with the same switch and Manage Profiles options it had in the sidebar.
- **Swap, Zen Mode and Edit Layout are in the toolbar**, with Swap and Zen Mode showing whether they're on.
- **The About page reads like a Mac About window.** Icon, name, a one-line description, then the version, build and commit.
- **Version details can be selected and copied.** Copy Info puts the name, version, build, commit and your macOS version on the clipboard, ready for a bug report.
- **Update settings are one picker.** Choose Off, Check only, or Check and download.
- **The Layout editor uses the whole window width.** Widening Settings gives the item rows more room instead of empty margins. Requested by @djbclark in [#1166](https://github.com/thaw-app/Thaw/issues/1166).
- **The Appearance pane starts with the shape.** Pick it from drawings of a menu bar, then fill the shape and the bar behind it. Ends and margins are one row each, controls that do nothing for the current style are hidden, and Light/Dark, per-Space looks and Reset sit together under Advanced.
- **One name for each thing.** Hidden and Always Hidden, Layout, Thaw Bar, Swap Bar, Zen Mode and keyboard shortcut read the same everywhere, and settings no longer show internal terms like "menu bar agent" or "layout table".
- **Every problem message says what to do.** Missing permissions come with a Grant Access button, an empty Thaw Bar offers Open Layout, a refused Swap says why, and a taken keyboard shortcut says how to pick another.
- **Settings panes read in order.** Tools ends with its reset, Automation leads with everyday options, Experiments is grouped by topic, and options that do nothing in the current state are hidden.
- **The three Thaw menus use the same words** for the same commands, with ellipses where a window opens.
- **Lists of apps and settings read naturally in every language** ("A, B and C").
- **The Thaw Bar's look moved to the Thaw Bar pane**, under its preview, so the Appearance pane is only about the menu bar.
- **The Thaw Bar preview shows the real bar on your desktop.** Settings > Thaw Bar draws it centered on the top of your wallpaper, the part the real bar sits over, instead of a strip across the pane. It's one menu bar tall with the real bar's padding, and each icon is drawn exactly as the Layout editor draws it.
- **The control panel opens as a popover (Experiments).** The panel that replaces Thaw's menu opens under the Thaw icon with the system arrow. Esc, a click elsewhere, or a second click on the icon closes it.

### The clock and Notification Center

- **Clicking the clock no longer flashes your hidden items.** Thaw has to lift its hiding for about a second so the click can reach macOS, and every hidden item used to show for that second. Thaw now covers that part of the bar with what's behind it, so the bar looks unchanged. Reported by @volcbs in [#1181](https://github.com/thaw-app/Thaw/issues/1181).
- **Notification Center opens as soon as you click.** The bar used to stay open on a fixed two-second timer. It now follows Notification Center itself, opening and closing. Reported by @jmstacey in [#1152](https://github.com/thaw-app/Thaw/issues/1152) and by siren on Discord.
- **Clicks just below the clock reach the app underneath.** A click near the top-right corner of a maximized window could land on the clock. Clicks are now matched to the menu bar only. Reported by @MetzgerHund in [#1171](https://github.com/thaw-app/Thaw/issues/1171).
- **Thaw leaves your layout alone while Notification Center opens.** It no longer tries to repair item positions during that second.

### Showing and hiding

- **The blue recording dot is gone.** Showing or hiding items could briefly light macOS's screen-recording indicator, because Thaw took a screenshot of the bar first. Nothing Thaw draws over the bar takes a screenshot now. Asked about by @rtheodoro in [#1161](https://github.com/thaw-app/Thaw/issues/1161).
- **A click on empty menu bar space reveals hidden items right away.** It used to wait for a fresh picture of the bar, about 420 ms on one Mac. It now takes about 70 ms, as fast as a scroll. Reported by a tester on a notched MacBook.
- **The first click reveals even with double-click for Always Hidden on.** Thaw used to wait out the double-click interval first. A second click still reveals Always Hidden on top.
- **Items hide again after a reveal when another app keeps a small window open.** A dock-preview app's floating window was mistaken for an open menu, so Thaw waited forever and icons piled up. Reported by @Dominik-esb in [#1158](https://github.com/thaw-app/Thaw/issues/1158).
- **Apps that change their title keep their place.** An unread count, a date or a live value in the menu bar used to make Thaw treat the item as new every time it changed, and move it. Thaw now learns which apps do this. Reported by @afrazkhan in [#973](https://github.com/thaw-app/Thaw/issues/973) and by @Vicjjh (WeChat) in [#1125](https://github.com/thaw-app/Thaw/issues/1125).
- **Dato keeps one identity whatever date format you pick**, including day-number-only formats. Reported by @Nisgrak in [#1175](https://github.com/thaw-app/Thaw/issues/1175).
- **The Timer can be placed like other system items.** It was missing from Thaw's list of macOS items. Reported by @lucifercraig12345-create in [#1143](https://github.com/thaw-app/Thaw/issues/1143).
- **Icons stay put during a reveal.** For a moment during a reveal, macOS republishes its own items without names, and Thaw could write positions for the wrong item. Icons, Thaw's own included, then wandered around the bar.
- **Thaw no longer misses the first click or keyboard shortcut after it starts listening for one.** It could switch on a moment before it was ready, so the first one went unanswered.
- **The Layout pane says what happens to Control Center items in Hidden.** macOS switches them off rather than hiding them, and the pane now explains that.

### Bluetooth, Wi-Fi and other Control Center items

- **Bluetooth and Wi-Fi hide like other items.** They used to be hidden by switching them off under System Settings > Menu Bar, so they vanished from the bar, didn't come back when you revealed Hidden, and couldn't be moved. Thaw now hides them the same way it hides Sound: they show when you reveal Hidden, and System Settings is left alone. If an earlier build left one switched off, Thaw turns it back on at launch. Reported by Probert on Discord.
- **Thaw no longer leaves Fast User Switching switched off in System Settings.** macOS gives Thaw only one way to hide it, and AirDrop, Focus and Now Playing: turning off their switch under Menu Bar. Thaw turned them back on when it quit, but only after a normal quit. After a crash or a force quit they stayed off, and the next launch took "off" for your own choice, so they never came back. Thaw now saves the original settings before changing anything and puts them back on the next launch. Reported by Probert on Discord.
- **"Move items that don't fit into Hidden" leaves AirDrop, Focus, Now Playing and Fast User Switching alone.** A crowded bar could push one into Hidden and so switch it off in System Settings, without you asking.
- **The item inspector says what hiding a Control Center item does.** Open one in the Layout editor to see that Hidden turns off its System Settings switch, and that Thaw turns it back on when you move it to Visible or quit.

### The Thaw icon

- **Right-clicking the Thaw icon works over a full-screen app.** It used to do nothing there.
- **The Thaw icon comes back even when macOS leaves the dividers out of order.**
- **The Thaw icon and the dividers make their way out from under the notch.** When the bar was full, the notch could cover them. Thaw only checked for an icon pushed off the bar, not one under the notch, so nothing brought it back. With "Move items that don't fit into Hidden" on, Thaw now hides more items until the icon shows. Once it's visible, nothing moves back until an app adds or removes an item. Reported by a tester on a notched MacBook on Discord.
- **A lost Thaw icon is no longer put back under the notch.** When Thaw put its icon back on the bar, it could place it next to an item hidden by the notch.

### Two displays

- **Hovering, clicking and right-clicking work on the second display.** macOS 27 shows the same items on every menu bar but reports their positions for only one of them, so Thaw was checking the pointer against the wrong spots. Reported by @majn4-hub in [#1159](https://github.com/thaw-app/Thaw/issues/1159).
- **Other apps' menus open on the second display**, such as BenQ Display Pilot 2's. Reported by @jmstacey in [#1138](https://github.com/thaw-app/Thaw/issues/1138).
- **Thaw's right-click menu stays open on the second display** instead of flashing and closing. Reported by @jmstacey in [#1137](https://github.com/thaw-app/Thaw/issues/1137).
- **The spacing prompt stops coming back.** Around sleep and wake the active display flickered, and each flicker asked again about a change you'd already declined. Reported by @hamishC0 in [#1180](https://github.com/thaw-app/Thaw/issues/1180).

### Menu bar appearance

- **Glass can match the system.** Choose "Match System" under Effect and Thaw's glass follows Liquid Glass in System Settings > Appearance, the way the Dock does: Regular while it's Tinted, Clear while it's Clear.
- **Colors can follow your accent color.** Turn on "Accent" next to a fill or glass tint color, in Appearance or the Thaw Bar's look, and it changes whenever you change the accent color in System Settings.
- **Appearance tells you when Reduce Transparency hides your look.** macOS draws the menu bar solid while it's on, so the pane now says so and links to the setting, instead of changes seeming to do nothing.
- **Your menu bar look follows you to every desktop.** The tint and shape only showed on the desktop where Thaw started. Reported by @etibes303 in [#1139](https://github.com/thaw-app/Thaw/issues/1139).
- **The shape keeps up with the icons.** When an app added or removed an item on its own, the shape's edge lagged behind for up to eight seconds. It now moves with the icons.
- **The shape appears with the icons during a reveal.** It used to trail them by about a fifth of a second.
- **The shape reaches Control Center and the clock on large notched screens.** At high scaled resolutions on a notched MacBook, Wi-Fi, Control Center and the clock dropped out of Thaw's view. The Split shape stopped short and those items were missing from Layout. Reported by @CoolJosh0221 in [#1081](https://github.com/thaw-app/Thaw/issues/1081) and by crazyJosh on Discord, confirmed by xX-Mordran-Xx.
- **The Split shape still reaches the right edge when macOS doesn't report its own items' positions.**
- **The tint and shape step aside in full screen.** Watching a video full screen used to leave them painted across the top of the display.
- **The Thaw Bar's border follows its rounded corners.** It used to leave dark slivers at the top.
- **Icons in the Thaw Bar are readable on any wallpaper.** Thaw copies each icon from the menu bar, in the menu bar's ink, so on a light wallpaper they came out dark on the Thaw Bar's dark background. Single-color icons now take the Thaw Bar's own ink. Color icons, like a network graph, keep their colors.

### Icons in the Thaw Bar and Layout

- **Hidden items show their own icon, not a neighbor's.** An item could end up with the icon of the item next to it, usually Thaw's, so a whole row showed copies of one icon. Those icons are captured again. Reported by @Vicjjh in [#1125](https://github.com/thaw-app/Thaw/issues/1125) and by Sal on Discord.
- **Items in Always Hidden show their real icons** instead of app icons. Reported by Sal on Discord.
- **Icons read correctly on a solid menu bar.** With Reduce Transparency, Increase Contrast or a full-screen app, Thaw threw real icons away and showed app icons instead. Reported by @MHX792 in [#1153](https://github.com/thaw-app/Thaw/issues/1153).
- **Items that overlap another item keep their icon** instead of switching to the app icon.
- **The Layout editor's notch marker and new-items badge match the icons beside them** on a tinted menu bar. They ignored the tint and could pick the opposite ink.
- **More items find a real icon.** When the first way of capturing an icon fails, Thaw now tries two more before using the app icon.

### Keyboard and VoiceOver

- **Every slider works from the keyboard.** Tab to it and use the arrow keys.
- **Esc closes the Thaw Bar** and the Customize Sidebar sheet, and Return presses Done in the Layout and Appearance popovers.
- **Reduce Motion stops Thaw Bar icons from growing on hover.**
- **Durations read correctly in every language**, "1 second" included, where some settings said "1 seconds".
- **VoiceOver can click Thaw Bar items**, names the group handle in Layout and opens its menu, and says which section each item is in.
- **Warnings stay readable on yellow and orange**, and the notch marker is drawn at full strength with Increase Contrast.

### Speed and stability

- **A frozen app can't freeze your mouse and keyboard.** Some pointer and click checks asked other apps about their menu bar items and waited for an answer. One unresponsive app could hold up every click and key press on the Mac. Those checks now run in Thaw's helper.
- **Thaw's helpers are on by default.**
- **Thaw no longer changes other apps' settings for Always Hidden items.** An unfinished feature ran even though its switch was off, and wrote into those apps' own menu bar settings. It now stays off, and Thaw puts back anything it changed.
- **A `thaw://` link can no longer move items on your menu bar.** A developer test was reachable from any app through a link, with no permission prompt. We removed it.
- **A helper started too early is replaced.** At login, Thaw's accessibility helper could start before macOS had granted it access, and it stayed shut out for the whole session. Thaw now replaces it with a fresh one, waiting a little longer each time, and keeps trying every ten minutes in case you grant access later.
- **A helper that keeps quitting is left alone.** If something on your Mac keeps closing Thaw's accessibility helper, Thaw stops restarting it after a few tries and reads the menu bar itself, and the log says how the helper ended.
- **A click cancelled at the wrong moment can no longer leave Thaw waiting.** If a click on a menu bar item was cancelled before it had started, Thaw could wait for it indefinitely instead of giving up.
- **Updates install reliably on macOS 27.** Thaw's updater now includes the fix for delta updates on macOS 27.
- **Dependencies updated:** Sparkle 2.10.0 (the update fix above, and no more leaked temporary files when a delta update fails) and swift-subprocess 1.0.0, its first stable release.
- **Two actions at once no longer undo each other.** A click queued behind a long move could let two moves run together for the rest of the session.
- **Switching profiles quickly no longer leaves apps closed.** A second switch during the first one's app restart used to stop the restart halfway.
- **Automation sees your settings' real values.** Several settings that are on by default read as off to scripts and Shortcuts until you changed them once.
- **thawctl lists only the settings it can change.**
- **Launch at login uses macOS's own login items.**

### Try the new things

- **Stand-ins:** open Settings > Experiments. Turn on "Replace Time Machine", or "Replace Control Center items while hidden" for Focus, AirDrop, Now Playing and Fast User Switching. Then move those items into Hidden.
- **Swap from the icon:** search Settings for "swap" and turn on the Thaw icon option.
- **Keyboard layout editing:** open Layout, press Tab until an item is focused, then use the arrow keys. Hold Option to move the item.
- **Profile undo:** change a profile, then press Command-Z while Settings is open.
- **Thaw Bar keyboard:** open the Thaw Bar with its keyboard shortcut, then use the arrow keys and Return.
- **System glass and accent color:** in Appearance, choose "Match System" under Effect, or turn on "Accent" next to a color.

### Still under investigation

- **Thaw may not stay the frontmost app.** This build logs every activation change to find out why. Reported by @jimbobbibong-max in [#1167](https://github.com/thaw-app/Thaw/issues/1167).
- **Several items from one app still hide and show together**, such as Stats' network and CPU items. Reported by @Vicjjh in [#1125](https://github.com/thaw-app/Thaw/issues/1125).
- **Uneven gaps after a spacing change.** Reported by @woofingcough in [#1126](https://github.com/thaw-app/Thaw/issues/1126).
- **Webcam and microphone controls can be hard to reach while Thaw runs.** Reported by @colemickens in [#1174](https://github.com/thaw-app/Thaw/issues/1174).
- **After logging in, Thaw can miss some apps' menu bar items until it's relaunched.** They then sit outside your menu bar look and don't hide. The Layout pane now names those apps and offers a Relaunch button, and the log records why each app's items are missing. If it happens to you, send a log before relaunching.
- **Item positions can be wrong with a right-to-left system language**, such as Arabic or Hebrew. [#1063](https://github.com/thaw-app/Thaw/issues/1063)
- **Timer has no stand-in yet.** Thaw can't remove Apple's Timer, so there is no switch for it.

### What's next for 3.0.0-beta

This is the plan as it stands, not a promise, and your reports decide the order. Open bugs are listed under "Still under investigation" above.

- **Fewer switches.** Thaw has grown a lot of settings. For the beta we're going through every one: some become default behavior, some move under Advanced, and some go away. Experiments either graduate or get removed.
- **Stand-ins without a switch.** When you drag an Apple item Thaw can't hide into Hidden, Thaw should put a stand-in there for you.
- **Undo for drags.** Command-Z will undo mouse moves in Layout, the way it already undoes keyboard moves.
- **Scripts, next.** The scripts feature from Thaw 2.1.0 is the next thing coming to 3.0.

#### Blocked by macOS 27, looking for workarounds

These run into limits in macOS 27 itself (see the macOS 27 limitations in the Layout pane). We're actively looking for ways around them, but can't promise them for the beta.

- **Separate items from the same app.** macOS 27 hides and shows an app's items together, so Stats' network item can't yet go in Hidden while its CPU item stays in Visible. [#1125](https://github.com/thaw-app/Thaw/issues/1125)
- **Even spacing.** Each app adds its own padding around its items, so the same spacing setting can still leave uneven gaps. [#1126](https://github.com/thaw-app/Thaw/issues/1126)
- **The Shortcuts item.** macOS 27 can hide it at launch, and Thaw can't bring it back yet. Reported by @gzebadua in [#1154](https://github.com/thaw-app/Thaw/issues/1154).
- **A Timer stand-in.** Thaw can't remove Apple's Timer, so it can't put one of its own in its place.

#### Further out

These come after the beta is solid. We intend to build them, but none of them has a date yet.

- **Rounded screen corners**, carried over from the 2.x roadmap.
- **An Alfred workflow** you can install, on top of the `thaw://` links that already work with Alfred.
- **iCloud sync** for profiles, appearance and preferences between your Macs. Anything tied to one Mac's displays stays local.
- **Item hints.** Press a shortcut, every menu bar item gets a letter, type the letter to click it.
- **Import your setup from another menu bar manager**, so switching to Thaw doesn't mean starting over.
- **Isolation mode.** Show just one item for a while, with everything else out of the way. Requested by @RyloRiz in [#970](https://github.com/thaw-app/Thaw/issues/970).
- **Custom icons.** Give any menu bar item an icon of your choosing, without changing the app. Requested by @Snowman833 in [#912](https://github.com/thaw-app/Thaw/issues/912).

If something matters more to you than what's here, say so on GitHub or Discord.

### Thank you

These people reported what's fixed above, or tested the fixes:

- @afrazkhan, changing titles ([#973](https://github.com/thaw-app/Thaw/issues/973))
- @CoolJosh0221, the notched display ([#1081](https://github.com/thaw-app/Thaw/issues/1081))
- @jmstacey, Focus, both second-display menus and Notification Center ([#1124](https://github.com/thaw-app/Thaw/issues/1124), [#1137](https://github.com/thaw-app/Thaw/issues/1137), [#1138](https://github.com/thaw-app/Thaw/issues/1138), [#1152](https://github.com/thaw-app/Thaw/issues/1152))
- @Vicjjh, WeChat and borrowed icons ([#1125](https://github.com/thaw-app/Thaw/issues/1125))
- @etibes303, the look on other desktops ([#1139](https://github.com/thaw-app/Thaw/issues/1139))
- @lucifercraig12345-create, the Timer ([#1143](https://github.com/thaw-app/Thaw/issues/1143))
- @MHX792, @nullsin and @Mudflapper, solid bars, Time Machine and the Settings crash ([#1153](https://github.com/thaw-app/Thaw/issues/1153))
- @Dominik-esb, auto-rehide ([#1158](https://github.com/thaw-app/Thaw/issues/1158))
- @majn4-hub, second-display positions ([#1159](https://github.com/thaw-app/Thaw/issues/1159))
- @rtheodoro, the blue dot ([#1161](https://github.com/thaw-app/Thaw/issues/1161))
- @djbclark, the full-width Layout editor ([#1166](https://github.com/thaw-app/Thaw/issues/1166))
- @MetzgerHund, clicks below the clock ([#1171](https://github.com/thaw-app/Thaw/issues/1171))
- @Nisgrak, Dato ([#1175](https://github.com/thaw-app/Thaw/issues/1175))
- @hamishC0, the spacing prompt ([#1180](https://github.com/thaw-app/Thaw/issues/1180))
- @volcbs, the clock flash ([#1181](https://github.com/thaw-app/Thaw/issues/1181))
- Sal on Discord, icons in the Thaw Bar and Always Hidden
- siren on Discord, slow clock clicks
- crazyJosh and xX-Mordran-Xx on Discord, the notched display and What Thaw sees
- Kristian Kruse on Discord, hiding Wi-Fi and Bluetooth
- Probert on Discord, Bluetooth, Wi-Fi and Fast User Switching

## [2.1.0-beta.5] - 2026-09-25

**macOS 26 only · Build 61**

> [!IMPORTANT]
> **This is the last beta before the release candidate.**
>
> The next 2.1.0 build is the release candidate. If something looks wrong in this one, please report it now.

A bug-fix release. Thaw stops relaunching your menu bar apps without asking, and fixes the new-item and app-menu bugs beta.4 left behind.

### Fixed

1. **The spacing prompt stops coming back after Cancel.** Waking the Mac, changing resolution, or a display dropping out for a moment could look like a display change, so Thaw asked to relaunch apps for a spacing that was already right. Cancel now counts for that display, and a display that briefly goes missing is no longer treated as a change. Moving to another display still asks. [#1180](https://github.com/thaw-app/Thaw/issues/1180)
2. **"Confirm before relaunching apps" covers every automatic relaunch.** It only applied to display changes. Connecting a display for the first time, switching profiles (by hand or automatically), and changing spacing through a Settings URL all relaunched apps without asking. They ask now. If you decline during a profile switch, the rest of the profile still applies. Changes you confirm in Settings > Displays don't ask twice. [#1098](https://github.com/thaw-app/Thaw/issues/1098)
3. **New items land at the "New items" placeholder.** The beta.4 fix only covered new items with no placeholder set. When the Thaw icon sat at the right end of the visible section, where it usually is, a new app was placed past it and ended up next to the Thaw icon. It now stays at the placeholder. [#1069](https://github.com/thaw-app/Thaw/issues/1069)
4. **Clicking an app menu no longer opens the hidden section.** In some apps, Firefox among them, clicking a menu title like File opened the hidden section as if you had clicked empty menu bar space. Since 2.0.0 Thaw trusted the menu positions each app reports, and these apps report positions that aren't on screen. Thaw now falls back to where the menus actually are. [#1028](https://github.com/thaw-app/Thaw/issues/1028)
5. **Fewer menu bar writes and screen captures.** Every show and hide rewrote Thaw's icons, even when nothing had changed. On macOS 26 each of those writes holds on to memory until Thaw quits. Thaw now writes only what changed, and with an adaptive tint it stops capturing the screen while your displays sleep. Both should slow the memory growth some of you see after days of uptime. If Activity Monitor still shows Thaw growing, please add a comment to [#1129](https://github.com/thaw-app/Thaw/issues/1129).

### Updates

- **The beta channel offers 2.1 updates again.** The beta update feed was built from the 3.0 alpha builds, so some of you stayed on beta.2. From this release, 2.1 installs on the beta channel get 2.1 updates. [#1170](https://github.com/thaw-app/Thaw/issues/1170)
- **"Dev Mode Flags" is now "Trigger Sources".** The switches that add conditions to the Triggers pane had a name that made them look like debugging tools, and the Triggers pane sent you to "Developer settings", which isn't in the sidebar. The pane and every pointer to it now say Trigger Sources.
- **Search, About and onboarding follow your text size.** They used fixed point sizes, so the macOS text size setting didn't reach them. Trigger cards and the layout bar also use the same 16pt corners as the rest of Settings.
- **Sparkle 2.10.0 and AXSwift6 0.5.2.** The update framework and the accessibility library Thaw uses are on their latest versions.

### Correction to beta.4

The beta.4 notes gave the wrong name for the app-icon setting. It's **Settings > Layout > Advanced layout controls > Show app icons instead of live previews**. Turning it on stops Thaw capturing the menu bar, which removes the screen-recording indicator. [#1051](https://github.com/thaw-app/Thaw/issues/1051)

## [3.0.0-alpha.6] - 2026-09-21

**macOS 27 only · Build 106**

> [!NOTE]
> **Missing a fix?**
>
> If an issue you reported is not fixed in this build, comment on it and tell us. We had a wave of new reports and duplicates and lost track of some.

> [!TIP]
> **iStat Menus and Little Snitch**
>
> Thaw and iStat Menus work well together since iStat Menus 7.5.1. For Little Snitch, turn on **Security → Allow GUI Scripting access to Little Snitch**.

### Expected behavior and current limits

- **Several items from one app:** some apps' menu bar items cannot be hidden independently with the current macOS 27 mechanism. An item you put in Hidden can stay visible when another item from the same app is in Visible. [#1125](https://github.com/thaw-app/Thaw/issues/1125)
- **App icons instead of menu bar previews:** when Thaw has no usable capture, including when Screen Recording permission is off, it shows the item's app icon instead of leaving a hole. That fallback is on purpose. If an item still disappears completely, report it. [#1119](https://github.com/thaw-app/Thaw/issues/1119)
- **Spacing changes:** applying spacing can restart menu bar apps so they pick up the new value. Each app adds its own padding, so the same setting does not always produce the same gaps. [#1126](https://github.com/thaw-app/Thaw/issues/1126)
- **macOS-pinned items stay where they are:** Clock, Control Center and Siri cannot be moved. The macOS items toggle covers only those three.
- **The Layout editor does not reorder under Manual arrangement:** a drag there is refused with a warning instead of overwriting the order you saved by hand.
- **Live Activities:** macOS 27 hides some Live Activity items and gives Thaw no way to bring them back on demand. This is a system limitation, not a setting. [#1095](https://github.com/thaw-app/Thaw/issues/1095)
- **Shortcuts and the Focus icon:** macOS 27 can hide the Shortcuts item, and the Focus icon may not be visible to Thaw at all, so Thaw cannot manage either one. [#1105](https://github.com/thaw-app/Thaw/issues/1105), [#1124](https://github.com/thaw-app/Thaw/issues/1124)

### New

- **Swap bar:** one press trades your shown and hidden items, and the next trades them back, each group keeping its own order. It is a real layout change, so it survives a relaunch. The bar sits under the menu bar on the display your pointer is on, with the swap beside the active profile, the section toggles, and zen mode. Thaw's right-click menu, a hotkey, or a Shortcuts action reach the same swap. Turn it on with "Show Swap bar".
- **Panel instead of the status menu (Alpha):** right-click Thaw's icon to get a panel of controls instead of a menu of text. It shows the sections, zen mode, the active profile, and the Swap bar. Everything else stays in the menu, which comes back when this is off.
- **macOS 27 limits in the Layout pane:** the pane opens with a list of what macOS 27 does not let Thaw do, and keeps it behind an info button after you dismiss it.
- **Glow warning:** Thaw tells you when Glow is also managing the menu bar. Two apps hiding the same items fight each other, and Thaw cannot win that quietly.
- **Reorder circuit breaker:** when automatic reordering starts looping, Thaw stops, waits longer on each repeat, and a single manual move clears it.
- **System item toggle scoped to macOS items:** the show/hide toggle now covers Clock, Control Center and Siri only, the items macOS pins.

### Fixed

- **Supporting text and warning pills are readable in light mode.** Both use ink that meets contrast instead of the dimmed grey.
- **The settings panes got a consistency pass.** Panes that had no title now have one, buttons that do the same thing look the same and sit in the same place, and error alerts name what failed.
- **The Displays pane leads with the display selector**, and its Customized label reflects the whole configuration rather than one setting.
- **The Thaw Bar pane opens on the real-spacing preview**, and the panel no longer shows two sets of controls for the same thing.
- **Missing dividers explain themselves.** The empty state says Thaw is placing the dividers and only sends you to System Settings if they stay missing.
- **Thaw no longer reopens the last Settings pane at launch**, and a crash loop no longer stacks Troubleshooting windows.
- **A Core Foundation result that is not an array or a dictionary no longer crashes the app.** Five bridging sites are checked before use.
- **A Manual-arrangement reorder is refused with a warning** instead of silently overwriting the order you saved.
- **A missing capture no longer leaves a blank slot.** An item with no app icon and no capture, such as a concealed Apple module, now falls back to a substitute glyph instead of an empty cell.
- **Right-clicking an item in the Thaw Bar opens its menu again.** Alpha 6 sent the right click through the move path, so an item macOS would not let Thaw move never got a context menu.
- **A failed menu bar capture falls back to the app icon** instead of leaving the slot blank or black.
- **A reveal whose menu bar capture fails no longer pegs a CPU core.** The join loop spun the main thread, which is the system-wide lag some of you saw during a reveal.
- **Time Machine is recognized by name.** macOS 27 stopped reporting a title for it, so Thaw filed it as an unnamed item and could not place it.

### Menu bar reliability

- **The Notification Center shortcut works while Thaw holds the menu bar assertion.** [#1146](https://github.com/thaw-app/Thaw/issues/1146)
- **Clicking an empty part of the bar no longer opens the Thaw Bar or reveals Always Hidden items.** [#1145](https://github.com/thaw-app/Thaw/issues/1145)
- **Right-clicking Thaw's icon keeps its context menu open** instead of showing it and hiding it again. [#1147](https://github.com/thaw-app/Thaw/issues/1147)
- **Clicking an item inside the hidden section no longer closes the whole section.** [#1148](https://github.com/thaw-app/Thaw/issues/1148)
- **A quit app's item no longer stays behind as a dead icon in the Thaw Bar.** [#1149](https://github.com/thaw-app/Thaw/issues/1149)
- **Concealed icons are no longer painted onto the bar while Thaw captures them.** The reveal mask is captured in-process, so a Clock click opens Notification Center faster, and the mask is captured even when no Thaw panel is open.
- **A hidden row keeps its own glyph.** It no longer borrows a neighbour's pixels or draws an empty row.
- **A concealed item gets one fresh capture attempt** each time a visible consumer asks for it, instead of staying blacklisted.
- **Full-frame icons such as Little Snitch keep their glyph.** The background for the knock-out is sampled from the edge of the crop instead of its corners. [#1119](https://github.com/thaw-app/Thaw/issues/1119)
- **Item crops no longer include the desktop behind the bar**, and status items are taken from the window they are drawn in.
- **Wallpaper captures work** even though the wallpaper window belongs to a system process.
- **Items the window server parks stay in the inventory**, and the repeated Thaw Bar warnings and Clock relocation loops stop.
- **Dropping an item in the Layout pane puts it where you dropped it**, in the order you dropped a group, without dragging the cursor across the bar. A drop still works while the reorder breaker is cooling down.
- **Hiding a batch of items no longer walks the cursor** into the hidden section.
- **A move the position store cannot express still completes** through the Command-drag fallback. Drops can land next to parked-band items, and two icons of one app sitting on one weight are separated.
- **The Thaw icon honours a held Option**, and Always Hidden presents the Thaw Bar when it is on.
- **The capture helper no longer aborts while ScreenCaptureKit builds its window filter**, and Layout opens right after the Thaw Bar without the multi-second wait.
- **The Thaw Bar stays beside the Thaw icon when macOS parks it.** It used to anchor to the parked position and land at the left edge of the screen.
- **The Thaw icon comes back after a display change.** Recovery used to give up for the rest of the session.

### Still under investigation

- **Thaw's own menu bar item can still go missing on macOS 27.** Thaw now treats a parked Thaw icon as parked, so the bar and the layout engine stop planning on that position, and recovery retries after a display change. macOS can still park the item, so this needs a live test before it is called fixed. [#1135](https://github.com/thaw-app/Thaw/issues/1135)
- **Hidden section items still look wrong in some cases.** Always-hidden icons are captured after the section settles, and edge-ring knock-out helps full-frame icons, but the reports stay open. [#1119](https://github.com/thaw-app/Thaw/issues/1119)
- **The five clicking bugs reported against alpha.5 have fixes in this build.** The reports stay open until someone confirms them on a live macOS 27 setup: empty-spot clicks, the Notification Center shortcut, the right-click menu, hidden-section collapse, and a dead Thaw Bar icon. [#1145](https://github.com/thaw-app/Thaw/issues/1145), [#1146](https://github.com/thaw-app/Thaw/issues/1146), [#1147](https://github.com/thaw-app/Thaw/issues/1147), [#1148](https://github.com/thaw-app/Thaw/issues/1148), [#1149](https://github.com/thaw-app/Thaw/issues/1149)
- **Uneven gaps after a spacing change are not resolved.** [#1126](https://github.com/thaw-app/Thaw/issues/1126)
- **The reported Accessibility crash is still under investigation.** This release keeps compact crash diagnostics even when regular logging is off. If Thaw crashes, attach the crash report and the files available through **Troubleshooting → Show Log Files in Finder**.

## [2.1.0-beta.4] - 2026-09-21
**macOS 26 only · Build 60**

A bug-fix pass on the menu bar layout engine and its settings, plus one new option. Eight field reports are fixed here, from parked reorders that reverted to the screen-recording indicator.

### New

- **Keep Thaw out of the Dock while you toggle the bar.** "Hide Dock icon when toggling the menu bar" (General) stops Thaw switching to a regular activation policy when it shows or hides hidden items, so the Dock icon no longer flashes on every toggle. Overflow that would have hidden the frontmost app's menus opens in the Thaw Bar instead. Settings and other explicit windows still appear normally. [#1128](https://github.com/thaw-app/Thaw/issues/1128)

### Fixed

1. **Parked reorders land again.** While a parked item is held, WindowServer reports it at the display origin and the parked lane reads as reflowed by roughly a thousand points. Rebuilding the release point from that mid-hold snapshot landed the item past the end of the lane, so every hidden-section reorder was refused and the user saw "could not be kept in its new position". A parked teleport now releases at the point planned just before the press. A source-anchored retry keeps its planned point only when the destination is parked; against a visible destination the reflow is real and the fresh point is correct. [#1074](https://github.com/thaw-app/Thaw/issues/1074), [#1102](https://github.com/thaw-app/Thaw/issues/1102), [#1104](https://github.com/thaw-app/Thaw/issues/1104), [#1133](https://github.com/thaw-app/Thaw/issues/1133)
2. **A quit app no longer leaves a dead icon in the Thaw Bar.** A temporarily shown item whose owning process had terminated was re-queued for up to ten not-found attempts before being dropped. Thaw now probes the source PID and drops the item immediately when it is gone, clearing the pending relocation so it is not resurrected later. [#1149](https://github.com/thaw-app/Thaw/issues/1149)
3. **Scrolling on the Thaw icon reveals the hidden section again.** The reveal gesture only accepted empty menu bar space, which deliberately excludes the Thaw icon, so scrolling directly on the icon did nothing. The icon region is now accepted as well. [#1073](https://github.com/thaw-app/Thaw/issues/1073)
4. **New items land where the "New items" placeholder sits.** Default (no-anchor) placement inserted a new item at the section end, while the Layout editor badge defaults to the section start, so a new app appeared next to the Thaw icon instead of at the placeholder. Default placement now uses the same slot the badge defaults to. [#1069](https://github.com/thaw-app/Thaw/issues/1069)
5. **The Smart rehide interval is visible where it is used.** Smart falls back to the same interval Timed uses, but the slider only appeared under Timed, so the value that governed Smart could not be seen or changed. The slider now appears under both. Focus rehides on activation and ignores the interval. [#1049](https://github.com/thaw-app/Thaw/issues/1049)
6. **A renamed anchor still places new items.** A "New items" anchor saved under a helper's name stopped matching after the namespace was canonicalized, so new items fell back to the section default. Anchor lookup now canonicalizes, and the placement names the live item. [#1069](https://github.com/thaw-app/Thaw/issues/1069)
7. **App-icon mode stops sampling the menu bar.** "Always use app icon for menu bar items" only changed what Thaw drew; it still captured the menu bar for previews, which is what raises the screen-recording indicator. With the setting on, Thaw no longer captures. [#1051](https://github.com/thaw-app/Thaw/issues/1051)
8. **The Thaw Bar uses the right icon tint on every display.** Opening the bar on a second display briefly showed the other display's light or dark icon tint. Thaw now keeps a per-display icon snapshot and restores it before the bar appears. [#1065](https://github.com/thaw-app/Thaw/issues/1065)

## [3.0.0-alpha.5] - 2026-09-15

**macOS 27 only · Build 105**

> [!WARNING]
> **Known macOS 27 limitations**
>
> Some native menu bar items may be missing or hidden. Control Center items and Shortcuts may also be unavailable in the menu bar. These are part of the same macOS 27 limitations, rather than separate Thaw bugs. We’re actively investigating ways to support these items.

### Expected behavior and current limits

- **Several items from one app:** some apps’ menu bar items cannot be hidden independently with the current macOS 27 mechanism. An item assigned to Hidden can remain visible when another item from the same app is assigned to Visible. [#1125](https://github.com/thaw-app/Thaw/issues/1125)
- **App icons instead of menu bar previews:** Thaw uses an app-icon fallback when a usable capture is unavailable, including when Screen Recording permission is off. The fallback is intentional; an item disappearing entirely still needs investigation.
- **Spacing changes:** applying spacing can restart menu bar apps so they load the new value. Each app can also add its own padding, so the same setting does not guarantee identical visible gaps.

### New

- **App zoom:** resize Thaw’s app UI from 75% to 200%. Use ⌘+ and ⌘−, or choose Zoom from the settings overflow menu. ⌘0 resets to 100%.
- **Thaw Bar appearance:** the floating bar and its preview now apply your saved appearance correctly. Customize the background, tint, glass, border, and shadow using the same controls as the menu bar.
- **Reapply Spacing:** added to Displays for when apps haven’t picked up your saved spacing. It relaunches menu bar apps to reload the setting. [#1126](https://github.com/thaw-app/Thaw/issues/1126)

### Fixed

- **Displays no longer pushes the sidebar out of the window.** The selector now shows connected displays only. Settings content also has 10% more room. [#1131](https://github.com/thaw-app/Thaw/issues/1131)
- **Removed the Thaw Bar’s unwanted outline and extra shadow.** Turning Border off now removes the drawn outline. [#1125](https://github.com/thaw-app/Thaw/issues/1125)
- **Search selections are easier to read.** The highlighted row uses an opaque background instead of another glass layer.
- **Thaw releases its Dock presence after the floating bar closes** when no other Thaw windows need it.
- **MacThrottle keeps a stable identity when its temperature changes**, addressing duplicate entries and hiding problems. [#1121](https://github.com/thaw-app/Thaw/issues/1121)

### Menu bar reliability

- Improved double-click recognition on the Thaw icon for opening Always Hidden. [#1119](https://github.com/thaw-app/Thaw/issues/1119)
- Corrected Battery item recognition and added a fallback for manual moves when macOS ignores the position change. [#1110](https://github.com/thaw-app/Thaw/issues/1110)
- Added checks to reject icon captures that overlap another item or belong to another app. [#1119](https://github.com/thaw-app/Thaw/issues/1119), [#1125](https://github.com/thaw-app/Thaw/issues/1125)
- Capture sessions are reused between requests, and the screen-recording indicator is excluded from saved item order.
- Automatic order repairs wait until startup layout restoration finishes.

### Still under investigation

- Some icons can still be missing or show an app-icon fallback, including Little Snitch. The broader icon reports remain open. [#1119](https://github.com/thaw-app/Thaw/issues/1119), [#1125](https://github.com/thaw-app/Thaw/issues/1125)
- Battery snap-back, unexpected reordering, and uneven gaps are not fully resolved. [#1110](https://github.com/thaw-app/Thaw/issues/1110), [#1126](https://github.com/thaw-app/Thaw/issues/1126)
- The reported Accessibility crash is still under investigation. This release keeps compact crash diagnostics even when regular logging is off. If Thaw crashes, attach the crash report and the files available through **Troubleshooting → Show Log Files in Finder**.

## [3.0.0-alpha.4] - 2026-09-15

### macOS 27 only

This is one of the last alphas. We are targeting the beta release by the end of this week. Once beta lands and the core functions are stable and reliable, the codebase opens for contributions.

The experimentation phase is over. This release consolidates the UI into a mix of Thaw 2 and fresh polish, keeping everything native to macOS and consistent with the system. If you have a suggestion or an improvement, we want to hear it.

Settings is rebuilt. The fifteen-pane sidebar is gone. What replaces it is a grouped sidebar with no nested tabs, a dedicated Thaw Bar page with a live preview, a customizable sidebar, and a separate appearance for the Thaw Bar itself.

Something broke? [Open an issue](https://github.com/thaw-app/Thaw/issues/new/choose). Something missing? [Tell us here](https://github.com/thaw-app/Thaw/discussions).

---

### Upgrade from 3.0.0-alpha.3

1. Nothing to do. Profiles, saved layouts, hotkeys, appearance, and permissions all carry over.
2. Your last settings pane reopens. If it moved, it remaps to its new home.
3. You can now hide sidebar destinations you don't use. Open the overflow menu and pick "Customize Sidebar."

---

### Settings

- **Fifteen panes down to a grouped sidebar.** General, Layout, Visibility, Appearance, Thaw Bar, Profiles, Shortcuts, Automation, Displays, Spaces, Privacy, Experiments, and Troubleshooting. Grouped with the system's inter-section spacing, no text headings. About lives in the status-item menu. Scripts and Custom Status Icon are reachable through search and Experiments.
- **Layout and Visibility are direct peers, not a nested tab.** Menu Bar used to be one destination with an Arrange / Behavior segmented control inside it. Now Layout and Visibility each have their own sidebar row. Layout holds the bar editor and every layout control. Visibility holds the reveal and rehide lifecycle, search configuration, and tooltips.
- **Advanced is gone.** Its three controls moved to where they belong. App-menu hiding and the secondary context menu are in General. Auto-zen-while-presenting is in Automation. The reorder timeout is parked behind the Advanced layout controls disclosure; its write path is bypassed on macOS 27, so the UI is hidden until it has a visible effect.
- **Customize the sidebar.** Hide destinations you don’t use from the overflow menu’s “Customize Sidebar” sheet. Hidden panes stay reachable through search. The current pane and the last visible pane can’t be hidden.

### Thaw Bar

- **Dedicated page with a live preview.** The Thaw Bar configuration that was buried inside Displays now has its own sidebar entry. The preview shows the hidden section's items in the chosen arrangement (horizontal, vertical, grid), on the real menu-bar surface, with the actual Thaw Bar shape and border from the appearance config. An "Open Thaw Bar" button opens the real panel. When it's off, the button says "Enable & Open."
- **Separate Thaw Bar appearance.** Ported from the 2.1.0 beta versions. The Thaw Bar can now draw with its own shape, tint, and border, independent of the menu bar's. The override is off by default and seeded from the values on screen, so turning it on changes nothing until you edit something. Rounded corners, tint (solid or gradient), tint opacity, border color, and border width. The border shape omits the top edge on square corners so it is not clipped by the display's rounded screen corners.

### Menu Bar editor

- **Section changes appear without another scan.** Moving an item between Hidden and Always Hidden now updates its editor row from the saved assignment, instead of waiting for Accessibility discovery to finish. The editor no longer leaves the item in its old row while that scan catches up. This changes the preview, not how physical moves are verified.
- **One short instruction instead of four.** The heading, drag instructions, the Command-drag tip, and the macOS limitation note collapsed into a single line beside the editor. The OS limitation is a footnote. The refusal notice still appears when a move fails.
- **Empty groups state is a compact row.** The 110pt centered empty state is gone. A one-line footnote says what to do instead.
- **Command-drag toggle moved.** "Show all sections when Command-dragging" moved from Visibility to Layout's Advanced layout controls disclosure, where the other advanced layout behaviors live.

### General

- **Contextual menu controls moved here.** "Hide app menus when showing menu bar items" and "Enable secondary context menu" (plus its quit sub-toggle) moved from the dissolved Advanced pane to General.
- **"No active profile" instead of "None."** The sidebar's profile footer says what it means.

### Profiles

- **Quieter rows.** Creation and modification dates moved into the "Save Current" menu as a detail, not beside the name. "Update" is now "Save Current" with clearer wording. The auto-switching link is a single inline footnote, not a section card.
- **Profile auto-switching moved to Automation.** The display and Space profile-assignment controls moved from Profiles to Automation, with a direct link from Profiles.

### Experiments

- **Shorter caution, feedback below the list.** The large red introductory pill is gone. A one-line caution sits above the experiments. Feedback links (The Lab, Discord) sit below them.
- **Customize before enabling.** The Customize button for the Custom Status Icon is available before the feature is turned on, so you can inspect the builder without adding it to the menu bar.
- **Custom Status Icon moved here.** It is no longer a sidebar destination. It is an Experiments toggle with a Customize link.

### Simple Mode

- **Arrangement picker added.** "Who arranges items" (manual vs. automatic) is now at the top of Simple Mode. The core loop is self-contained: decide who arranges, then drag.
- **Profiles removed.** Simple Mode is the everyday surface. Profiles are a power-user feature available in the full window.

### Menu bar reliability

- **Moves use targeted scans.** Move preparation and verification ask known menu bar owners for fresh bounds instead of repeatedly scanning every running app. New and unresolved owners are still checked, and apps previously found without an item are checked again after a short interval. Cached bounds never count as proof that a move succeeded.
- **Section moves no longer interrupt one another.** Preparing an item's position, verifying the move, and committing its section now share one queue slot. Cancelling a queued move no longer releases another move's slot. Cross-section destination handling also fixes three cases that placed an item on the wrong side of a divider.
- **Discovery makes progress under load.** Scans rotate through app owners so slow apps cannot repeatedly use up the budget before later owners are reached. Late scan results cannot overwrite newer state, and incomplete scans cannot discard retained items or replace your saved order.
- **Thaw's controls keep their identities.** Position-key matching distinguishes the Visible, Hidden, and Always Hidden controls by their titles instead of treating a lone nearby control as a match.
- **Manual arrangement skips the remaining repair paths.** Restriction changes no longer schedule repairs in manual mode. Corrective pulses, automatic unparking, boundary repairs, and structural position rewrites also stop when manual mode is selected during a wait. Refused manual-mode moves no longer count toward repair-failure suppression. Native Command-dragging remains yours to control; hiding and revealing still work.
- **Droppy's persistent panel no longer blocks automatic rehide.** Thaw excludes Droppy's layer-100 overlay from menu detection while retaining its standard popup-menu level. Existing candidate windows are also tracked before their owner's item reaches the cache, so discovering an app no longer turns its already-open panel into a newly opened menu.

### Fixed

- **Capture jitter on 5 items fixed.** Five menu bar items (1Password, Hookshot, WisprFlow, CleanShotX, Okta) oscillated 1 pixel on every capture cycle because of sub-pixel rounding. The capture bounds tolerance is raised from 0.5pt to 1.0pt, so the capture loop stops spinning while Settings is open.
- **49pt menu bar hosting window found.** On displays with a 49pt menu bar (larger displays, different scaling), the hosting window was never matched because the geometry check capped at 40pt. The threshold is raised to 60pt (point space) and 120px (pixel space), so system items (Clock, Control Center, Wi-Fi, Now Playing) get their clean hosting-window captures instead of falling back to the display strip every cycle.

### Under the hood

- **@Observable migration.** StatusIconWidgetController, NotchClockWidget, NotchMediaWidget, and NotchAccessoryWidget migrated from ObservableObject + @Published to @Observable, for per-property observation instead of whole-object invalidation.
- **@Animatable macro.** NotchShape's manual animatableData replaced with the @Animatable macro (macOS 26+), with @AnimatableIgnored on non-animating properties.
- **Native pickers in settings forms.** ThawPicker no longer applies glass to every picker. It uses the system menu style, so settings content reads as stable and opaque while glass is reserved for floating panels.
- **Glass scoping.** The Thaw Bar preview no longer wraps in an extra glass frame. It matches the real panel's treatment: sampled color, card corner, shadow. Colored drop shadows removed from informational notices.
- **Search routing.** Every relocated control's search entry routes to its new home with the right disclosure exposed. Reveal, rehide, search, and tooltip entries land on Visibility directly. Contextual-menu entries land on General. Auto-zen lands on Automation.

### Known issues

- An app with several menu bar items that renamed them in the macOS 27 upgrade may need those items reassigned once by hand.
- Items whose title is live text (a temperature, a clock, a transfer rate) are placed by macOS from memory rather than from the layout table. They can land next to where you put them rather than exactly there.
- Flux cannot be seen or properly handled by Thaw.
- Toggling Hidden can briefly show Always Hidden items in the menu bar during the redraw, even though they return to the correct concealed state. This visual flash remains unresolved.

---

## [3.0.0-alpha.4.1] - 2026-09-15

### macOS 27 only

This is one of the last alphas. We are targeting the beta release by the end of this week. Once beta lands and the core functions are stable and reliable, the codebase opens for contributions.

The experimentation phase is over. This release consolidates the UI into a mix of Thaw 2 and fresh polish, keeping everything native to macOS and consistent with the system. If you have a suggestion or an improvement, we want to hear it.

Settings is rebuilt. The fifteen-pane sidebar is gone. What replaces it is a grouped sidebar with no nested tabs, a dedicated Thaw Bar page with a live preview, a customizable sidebar, and a separate appearance for the Thaw Bar itself.

Something broke? [Open an issue](https://github.com/thaw-app/Thaw/issues/new/choose). Something missing? [Tell us here](https://github.com/thaw-app/Thaw/discussions).

---

### Upgrade from 3.0.0-alpha.3

1. Nothing to do. Profiles, saved layouts, hotkeys, appearance, and permissions all carry over.
2. Your last settings pane reopens. If it moved, it remaps to its new home.
3. You can now hide sidebar destinations you don't use. Open the overflow menu and pick "Customize Sidebar."

---

### Settings

- **Fifteen panes down to a grouped sidebar.** General, Layout, Visibility, Appearance, Thaw Bar, Profiles, Shortcuts, Automation, Displays, Spaces, Privacy, Experiments, and Troubleshooting. Grouped with the system's inter-section spacing, no text headings. About lives in the status-item menu. Scripts and Custom Status Icon are reachable through search and Experiments.
- **Layout and Visibility are direct peers, not a nested tab.** Menu Bar used to be one destination with an Arrange / Behavior segmented control inside it. Now Layout and Visibility each have their own sidebar row. Layout holds the bar editor and every layout control. Visibility holds the reveal and rehide lifecycle, search configuration, and tooltips.
- **Advanced is gone.** Its three controls moved to where they belong. App-menu hiding and the secondary context menu are in General. Auto-zen-while-presenting is in Automation. The reorder timeout is parked behind the Advanced layout controls disclosure; its write path is bypassed on macOS 27, so the UI is hidden until it has a visible effect.
- **Customize the sidebar.** Hide destinations you don’t use from the overflow menu’s “Customize Sidebar” sheet. Hidden panes stay reachable through search. The current pane and the last visible pane can’t be hidden.

### Thaw Bar

- **Dedicated page with a live preview.** The Thaw Bar configuration that was buried inside Displays now has its own sidebar entry. The preview shows the hidden section's items in the chosen arrangement (horizontal, vertical, grid), on the real menu-bar surface, with the actual Thaw Bar shape and border from the appearance config. An "Open Thaw Bar" button opens the real panel. When it's off, the button says "Enable & Open."
- **Separate Thaw Bar appearance.** Ported from the 2.1.0 beta versions. The Thaw Bar can now draw with its own shape, tint, and border, independent of the menu bar's. The override is off by default and seeded from the values on screen, so turning it on changes nothing until you edit something. Rounded corners, tint (solid or gradient), tint opacity, border color, and border width. The border shape omits the top edge on square corners so it is not clipped by the display's rounded screen corners.

### Menu Bar editor

- **Section changes appear without another scan.** Moving an item between Hidden and Always Hidden now updates its editor row from the saved assignment, instead of waiting for Accessibility discovery to finish. The editor no longer leaves the item in its old row while that scan catches up. This changes the preview, not how physical moves are verified.
- **One short instruction instead of four.** The heading, drag instructions, the Command-drag tip, and the macOS limitation note collapsed into a single line beside the editor. The OS limitation is a footnote. The refusal notice still appears when a move fails.
- **Empty groups state is a compact row.** The 110pt centered empty state is gone. A one-line footnote says what to do instead.
- **Command-drag toggle moved.** "Show all sections when Command-dragging" moved from Visibility to Layout's Advanced layout controls disclosure, where the other advanced layout behaviors live.

### General

- **Contextual menu controls moved here.** "Hide app menus when showing menu bar items" and "Enable secondary context menu" (plus its quit sub-toggle) moved from the dissolved Advanced pane to General.
- **"No active profile" instead of "None."** The sidebar's profile footer says what it means.

### Profiles

- **Quieter rows.** Creation and modification dates moved into the "Save Current" menu as a detail, not beside the name. "Update" is now "Save Current" with clearer wording. The auto-switching link is a single inline footnote, not a section card.
- **Profile auto-switching moved to Automation.** The display and Space profile-assignment controls moved from Profiles to Automation, with a direct link from Profiles.

### Experiments

- **Shorter caution, feedback below the list.** The large red introductory pill is gone. A one-line caution sits above the experiments. Feedback links (The Lab, Discord) sit below them.
- **Customize before enabling.** The Customize button for the Custom Status Icon is available before the feature is turned on, so you can inspect the builder without adding it to the menu bar.
- **Custom Status Icon moved here.** It is no longer a sidebar destination. It is an Experiments toggle with a Customize link.

### Simple Mode

- **Arrangement picker added.** "Who arranges items" (manual vs. automatic) is now at the top of Simple Mode. The core loop is self-contained: decide who arranges, then drag.
- **Profiles removed.** Simple Mode is the everyday surface. Profiles are a power-user feature available in the full window.

### Menu bar reliability

- **Moves use targeted scans.** Move preparation and verification ask known menu bar owners for fresh bounds instead of repeatedly scanning every running app. New and unresolved owners are still checked, and apps previously found without an item are checked again after a short interval. Cached bounds never count as proof that a move succeeded.
- **Section moves no longer interrupt one another.** Preparing an item's position, verifying the move, and committing its section now share one queue slot. Cancelling a queued move no longer releases another move's slot. Cross-section destination handling also fixes three cases that placed an item on the wrong side of a divider.
- **Discovery makes progress under load.** Scans rotate through app owners so slow apps cannot repeatedly use up the budget before later owners are reached. Late scan results cannot overwrite newer state, and incomplete scans cannot discard retained items or replace your saved order.
- **Thaw's controls keep their identities.** Position-key matching distinguishes the Visible, Hidden, and Always Hidden controls by their titles instead of treating a lone nearby control as a match.
- **Manual arrangement skips the remaining repair paths.** Restriction changes no longer schedule repairs in manual mode. Corrective pulses, automatic unparking, boundary repairs, and structural position rewrites also stop when manual mode is selected during a wait. Refused manual-mode moves no longer count toward repair-failure suppression. Native Command-dragging remains yours to control; hiding and revealing still work.
- **Droppy's persistent panel no longer blocks automatic rehide.** Thaw excludes Droppy's layer-100 overlay from menu detection while retaining its standard popup-menu level. Existing candidate windows are also tracked before their owner's item reaches the cache, so discovering an app no longer turns its already-open panel into a newly opened menu.

### Fixed

- **Capture jitter on 5 items fixed.** Five menu bar items (1Password, Hookshot, WisprFlow, CleanShotX, Okta) oscillated 1 pixel on every capture cycle because of sub-pixel rounding. The capture bounds tolerance is raised from 0.5pt to 1.0pt, so the capture loop stops spinning while Settings is open.
- **49pt menu bar hosting window found.** On displays with a 49pt menu bar (larger displays, different scaling), the hosting window was never matched because the geometry check capped at 40pt. The threshold is raised to 60pt (point space) and 120px (pixel space), so system items (Clock, Control Center, Wi-Fi, Now Playing) get their clean hosting-window captures instead of falling back to the display strip every cycle.

### Under the hood

- **@Observable migration.** StatusIconWidgetController, NotchClockWidget, NotchMediaWidget, and NotchAccessoryWidget migrated from ObservableObject + @Published to @Observable, for per-property observation instead of whole-object invalidation.
- **@Animatable macro.** NotchShape's manual animatableData replaced with the @Animatable macro (macOS 26+), with @AnimatableIgnored on non-animating properties.
- **Native pickers in settings forms.** ThawPicker no longer applies glass to every picker. It uses the system menu style, so settings content reads as stable and opaque while glass is reserved for floating panels.
- **Glass scoping.** The Thaw Bar preview no longer wraps in an extra glass frame. It matches the real panel's treatment: sampled color, card corner, shadow. Colored drop shadows removed from informational notices.
- **Search routing.** Every relocated control's search entry routes to its new home with the right disclosure exposed. Reveal, rehide, search, and tooltip entries land on Visibility directly. Contextual-menu entries land on General. Auto-zen lands on Automation.

### Known issues

- An app with several menu bar items that renamed them in the macOS 27 upgrade may need those items reassigned once by hand.
- Items whose title is live text (a temperature, a clock, a transfer rate) are placed by macOS from memory rather than from the layout table. They can land next to where you put them rather than exactly there.
- Flux cannot be seen or properly handled by Thaw.
- Toggling Hidden can briefly show Always Hidden items in the menu bar during the redraw, even though they return to the correct concealed state. This visual flash remains unresolved.

---

## [2.1.0-beta.3] - 2026-09-14

Hey, we have a Discord! Come say hi: [discord.gg/KDfWjWDnR4](https://discord.gg/KDfWjWDnR4).

Please report issues at [github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

<a href="https://www.producthunt.com/products/thaw-2?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-thaw-3" target="_blank" rel="noopener noreferrer"><img alt="Thaw - The only app that owns your whole menu bar, in and out | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1239794&amp;theme=light&amp;t=1788423441056"></a>

Thanks to @wiper2 for the spacing report and crash logs, @lucifercraig12345-create for the search freeze, the spacer crash, and the external-drive trigger request, @Chamiu for the `dropReverted` report, @ppocass for tracing a menu bar that never rendered, @leos for the spacing-restart report, and @balaji-dutt for the stuck-rehide and localized-ghost diagnoses.

Spacing changes no longer kill system services that cannot be brought back, and you can now turn the restart wave off entirely. You can also sort a section alphabetically, remove stale displays from the list, type in the search panel the moment it opens, and reveal a hidden item while an external drive is mounted. Five reported bugs and four more found while fixing them are in here, plus three image-capture performance changes, and three ways automatic layout work used to fight whoever was using the mouse.

---

### Upgrade from 2.1.0-beta.2

1. Update in place through Sparkle on the beta channel. Stable stays on 2.0.1 until 2.1.0 leaves beta.
2. No schema or `defaults` changes. Profiles, saved layouts, and hotkeys carry over untouched.
3. Spacing changes leave some items alone, and you can turn the wave off. An item whose owner Thaw declines to restart keeps its previous spacing until that app next starts, so the bar can look uneven for a while. "When applying spacing" under Settings, Displays has a "Wait until next restart (no apps restarted)" option that stops Thaw restarting apps for a spacing change at all. `FREQUENT_ISSUES.md` lists what Thaw will and will not quit.
4. An app that refuses a quit request is no longer force-terminated. If it is holding an unsaved document, it stays running and keeps its old spacing.

---

### Spacing

1. Changing menu bar spacing no longer kills system services that cannot be brought back (#1070, thanks @wiper2). The relaunch wave now triages each app first: indexed LaunchAgents restart through `launchctl`, system binaries with no label and processes with no launchable bundle are left running, and ordinary apps are quit and launched back. Anything left running is dropped from the set the wave waits to reattach.
2. You can apply a spacing change without restarting your apps (#1071, thanks @leos). "When applying spacing" under Settings, Displays now offers "Wait until next restart (no apps restarted)", which writes the preference and leaves every app running. The new spacing appears the next time each app starts. The "Confirm before relaunching apps" toggle and its save-scope picker only appear when a relaunch wave can actually fire.

### Displays

1. Remove stale displays from the Per Display list (#1054). A Remove control on each disconnected display drops its cached name and settings. A display you connect again reappears on its own.

### Menu bar layout

1. Sort a section alphabetically (#936). Each section heading in Settings, Menu Bar Layout has a Sort A→Z button. Closed apps keep their saved slot, and the order is written to the active profile.
2. A stuck rehide no longer freezes a position in place (#1079, thanks @balaji-dutt). An app that runs since boot never relaunches, so a failed rehide used to block the item's saved position forever. Thaw now ages that state out after a day.
3. Localized Control Center ghosts are pruned (#1080, thanks @balaji-dutt). On a non-English system, Control Center's localized name could land in an item identifier and persist forever, duplicating the canonical entries. Thaw now drops those copies when the canonical namespace is present.

### Triggers

1. Reveal a hidden item while an external drive is mounted (#1053, thanks @lucifercraig12345-create for the request, @alvst). A trigger can now match any external drive, an exact case-insensitive drive name, a removable drive, a network volume, or a volume UUID. Thaw observes volume mount, unmount, and rename notifications and reevaluates triggers when mounted volumes change, so an NTFS helper or any drive-tied utility appears while its drive is connected and hides again when it ejects.

### Layout work stays out of your way

Three separate ways an automatic batch could work against whoever was using the mouse at the time.

1. Bulk layout work has one owner. A profile apply, a background re-sort, and a saved-order restore could all run at once and write over each other. Each claims a lease ranked by authority now: a profile you selected supersedes background work and never the reverse, and a superseded batch stops at its next move.
2. Automatic batches wait for a pause in physical input, and check again between moves, deferring the rest when input resumes. The detector now reads HID timestamps for mouse-down, up, and dragged events across left, right, and other buttons, not just movement and scroll, so a click during a batch is still detected after the button is released.
3. The cursor stays where you left it. Restoration now runs only when the HID timestamps show no physical pointer input since the operation took ownership, so it no longer warps the pointer back if you moved the mouse mid-batch.

### Search

1. The search panel takes your first keystroke (#969). The field is now first responder as soon as the panel opens, instead of needing a click first.
2. Typing in the settings search field no longer freezes the app (#1055, thanks @lucifercraig12345-create). Each row in `SectionedList` re-measured itself on every keystroke. The per-row frame tracking is gone.

### Fixed

1. Adding a spacer to a visible section no longer crashes (#1056, thanks @lucifercraig12345-create). A zero-length status item can stay a synthetic window with no representable window ID. The status item, and now spacers too, start one point wide before taking their intended width.
2. A move started just after an app updates no longer reverts (#1058, thanks @Chamiu). The `isOnScreen` bit was trusted without checking where the item actually sat, so a move that had landed was reported as `dropReverted`. The geometry is checked first.
3. A menu bar that never renders because of a bad window number is caught rather than acted on (#1060, thanks @ppocass). `CGWindowID(exactly:)` accepted any value that fit. `windowServerID(windowNumber:)` rejects zero, negative, and non-representable values.
4. Clicking one of Apple's own menu bar items opens the right thing. Activation tried `AXShowMenu` first, but Apple's status items read that as a contextual-menu request. Only `AXPress` is used now.
5. Moves resolve their endpoints against live windows. Endpoint validation leaned on persisted PID seeds and title-matched ownership, so a stale endpoint could pass for a current one. `refreshMoveEndpoints` re-reads the exact windows a move will use, so a failed live resolution rejects the move.

### Performance

1. Menu bar item images refresh off the main actor. `refreshImages` was `nonisolated`, which under Approachable Concurrency kept the caller's actor, so the bounds queries, crop, and copies ran on the main thread. They run on the background pool now.
2. Blink triggers capture only the items they watch. One enabled trigger used to make the live loop capture every concealed item. The cache now takes the identifiers the enabled triggers name and captures those alone. The global "surface items seeking attention" setting is unaffected.
3. Those captures go out as one request instead of one round trip per watched item.

## [3.0.0-alpha.3] - 2026-09-13
Toggling the hidden section no longer shuffles your items, and Thaw's own icon stays where you put it. Clicking the Clock opens Notification Center without showing the items you hid. Apps that quit leave the layout editor. Siri no longer opens Settings on every message. Right-clicking Thaw's icon works on the first try. And a crash when Thaw pressed one of its own items from a background thread is gone. The Thaw Bar answers on the first click now, closing Settings no longer takes Thaw down with it, and the layout editor shows the same folded bars as Simple Mode. There is also a first prototype of a build-your-own status icon, in Settings under Widgets.

Something broke? [Open an issue](https://github.com/thaw-app/Thaw/issues/new/choose). Something missing? [Tell us here](https://github.com/thaw-app/Thaw/discussions).

---

### Upgrade from 3.0.0-alpha.2

1. Nothing to do. The menu bar layout access grant, profiles, saved layouts, and hotkeys carry over.
2. The first time you show the hidden section after updating, the bar may settle once. After that it stays put.

---

### Build your own status icon (prototype)

- **Compose an icon from three slots.** An outer arc or ring, a center symbol, and a bottom row of dots or bars. Each meter tracks a reading: battery, Wi-Fi strength, volume, or CPU. Find it in Settings under Widgets.
- **The symbol follows the real connection.** On Ethernet it draws Apple's classic Ethernet glyph, on Wi-Fi the bars move with signal strength, and cellular, other connections, and offline each get their own symbol. It reads the actual default route, so a plugged-in Mac shows the cable no matter what the Wi-Fi radio is doing.
- **Publish it as a real menu bar item.** It updates every two seconds, stays up when you close Settings, and comes back on its own at the next launch. Clicking it shows the same readings in a menu, with a shortcut to Network Settings. The pane carries an Alpha badge; live data can be switched off for sliders if you would rather test with your own values.

### Menu bar

- **Manual arrangement is now hands-off.** When manual arrangement is on, Thaw only hides and reveals. It never reorders, repairs, or rewrites positions. You drag, the bar stays. ([#1092](https://github.com/thaw-app/Thaw/issues/1092), thanks @nullsin and @1Hendrix for the weight traces that proved the boundary-repair path was bypassing the manual gate)
- **Show and hide keep your order.** In alpha.2 a reveal could come up in the right order and then re-sort itself half a second later, and the bar sometimes came back in a different order on the next toggle. Both were Thaw rewriting the layout table right after a reveal, once from a scan that had not finished and once from a scan that missed apps still waking up. The pass now waits for its own reveal, finishes with the full item set, and writes nothing when the table is already right. After a restart, with apps still launching, the order held across every toggle we tried.
- **The layout engine re-seats only what moved.** A toggle used to rewrite every item's position weight, 16 to 18 per cycle, with the visible control bouncing to the middle and back. The engine now keeps the weights of items that are already where they belong and seats only the misplaced ones. Toggles write 0 to 3 weights instead of the whole run.
- **Thaw's icon stays at its end of the bar.** A repair pass treated Thaw's own control as a regular item and could seat it in the middle of the bar, beside the section divider. It never moves Thaw's controls now. The small jiggle of the icon on each toggle is gone with it, since it was the side effect of the same redundant writes.
- **Clock click without the reveal.** Opening Notification Center from the Clock used to drop the hiding restriction for as long as the panel stayed open, so every hidden item appeared behind it. The strip is now masked for the instant the press needs, the restriction comes straight back, and the hidden items never paint. The mask now lifts after half a second instead of three and a half, so the panel feels immediate.
- **Quit apps leave the layout on their own.** macOS 27 does not always post the termination notification for agent apps. Some quit without either a launch or a terminate event ever reaching Thaw. The cache is now swept for departed owners on every tick, so a quit item's tile leaves the layout editor and the Thaw Bar within a few seconds instead of waiting for a relaunch. ([#1098](https://github.com/thaw-app/Thaw/issues/1098), thanks @BruceInLouisville for the CardHop report that led us to the notification gap)
- **Quitting Thaw keeps your reorders.** The quit-time restore wrote back a snapshot taken at first launch, undoing every move made during the session and re-laddering them on the next start. It now only puts back the items Thaw itself parked.
- **Stuck repairs come back.** A boundary repair that failed twice was switched off for the rest of the session, which left items stranded until you dragged them by hand. It re-arms after 60 seconds.
- **No false alarm at launch.** macOS registers Thaw's own dividers a second or two after start. The "section dividers are hidden by macOS" alert no longer fires during that window; a divider that stays missing past the settling period still raises it.
- **The Thaw Bar shows on the first click.** On some Macs the first click after launch reported the bar as open but drew it just off the right edge of the screen, so nothing appeared until a second click. The bar is now measured and placed on the display you clicked before it opens.
- **One slow app can't stall the scan.** Processes that answer accessibility slowly (Adobe's IPC broker, WebKit content processes) could use up the whole scan budget before any item was collected, leaving the Thaw Bar stuck on "Loading menu bar items". Each app now gets its own deadline, so one laggard slows its own items, not the bar. The deadline is enforced through a cancellation-aware continuation race, so a hung accessibility call is actually interrupted instead of measured and ignored. ([#1099](https://github.com/thaw-app/Thaw/issues/1099))
- **Joined walk callers see one answer.** Two callers sharing an in-flight walk used to get different results: the initiator got the last-complete fallback, the joiner got the raw partial list, and live items could read as departed. Settling now runs once inside the walk task, so every caller sees the same answer.
- **Cooldown skips are honest.** A slow app skipped by cooldown reported the walk as complete, overwriting the last-complete list without it. Skips now mark the walk truncated.

### Layout editor

- **Same folded bars as Simple Mode.** The layout pane embeds the folded menu bar directly instead of a wrapper around it, which also fixes dragging in the pane that the wrapper had broken.
- **Drop targets light up.** Dragging an item over a section draws an accent band on that strip and highlights its name in the gutter.
- **Reduce Motion is honored.** With it on, reorder slides are skipped.

### Fixed

- Pressing one of Thaw's own items from the runtime's accessibility presser crashed the app on a main-actor assertion. The press now hops to the main thread itself.
- Siri no longer opens Thaw Settings on every message send. The reopen handler now checks whether Thaw is frontmost: a dock or app-icon click brings it forward first, an activation cycle does not. ([#1082](https://github.com/thaw-app/Thaw/issues/1082), thanks @Mason-Boom)
- Right-clicking Thaw's icon no longer flashes the context menu or needs multiple clicks. The menu was opening one run-loop hop after the event tap returned, so a quick right-click raced the menu's tracking loop against the mouseUp. The call is now synchronous, so the menu opens during the event tap callback before the mouseUp is processed.
- Right-clicking an item sometimes took several tries because the hit test used the item's old position after the bar reflowed. The test now allows 10 points of slack.
- Closing the Settings window could quit Thaw outright. macOS 27 can terminate an app that deactivates with no visible windows, and Thaw deactivated itself when its last window closed. It now drops to the background without that call, so the window closes and Thaw stays in the menu bar.
- What's New shows a release on the date the changelog says, instead of a day early in time zones west of UTC.
- Simple Mode's bar uses one continuous corner radius and a hairline separator instead of the themed border.
- Strip captures no longer show black squares or wallpaper bleed. ScreenCaptureKit's first complete frame can arrive before the menu bar finished redrawing, so crops read as solid black or showed the desktop behind the bar. The capture now holds the stream open briefly and prefers the settled composite.
- Saved placements survive startup. The ghost prune no longer deletes entries whose bundle cannot be resolved by LaunchServices. Inner-bundle helpers (Fantastical's team-ID-prefixed helper, for example) are never registered with LaunchServices, and absence from one walk proved nothing.
- The clock reveal mask lands on the right display. On a display stacked above or below the primary, the mask used the target display's height for the coordinate conversion. It now anchors to the primary display's height, so the mask covers the menu bar instead of sitting off it.
- The battery widget reads real charge. IOPSCopyPowerSourcesList returns opaque handles, not dictionaries. Each handle is now resolved through IOPSGetPowerSourceDescription per the SDK contract, so the widget reports the actual percentage instead of 0%. The live system readings (CPU, Wi-Fi, battery), the power source watcher, and the multi-item status bar publishing pattern are all adapted from [Barometer](https://github.com/mackid1993/Barometer) by @mackid1993, used with permission.
- Concealed captures register in the LRU. Disk gap-fill captures that were never read or recaptured sat outside the trimmer. They are now registered on load.
- Routine failures are no longer logged as errors. A window frame that refuses to report (routine on a live bar), a cancelled capture (how a superseded pass retires), and a nil display at startup (fires a few times then never again) are all debug-level now.
- On restart, hidden items could flash for a moment before the Thaw Bar took over. The reveal now sits behind the same mask the Clock uses until the panel is up.

### Thanks

The icon-dancing issue from the earlier alpha.3 builds was rough on a lot of you, and your patience while we tracked it down through the layout engine, the manual-arrangement gate, and the weight-assignment path made the fix possible.

Thank you to @nullsin and @1Hendrix for [#1092](https://github.com/thaw-app/Thaw/issues/1092), @cookie-drummer for testing the fix, @BruceInLouisville for [#1098](https://github.com/thaw-app/Thaw/issues/1098), @mrleblanc101 for [#1087](https://github.com/thaw-app/Thaw/issues/1087) and [#1088](https://github.com/thaw-app/Thaw/issues/1088), @gigecogary for [#1089](https://github.com/thaw-app/Thaw/issues/1089), and @Mason-Boom for [#1082](https://github.com/thaw-app/Thaw/issues/1082). Thank you to @fishcharlie and @joaofrgomes for testing. The live system readings, power source watcher, and status item publishing pattern are adapted from [Barometer](https://github.com/mackid1993/Barometer) by @mackid1993, used with permission. And thank you to everyone in the Discord who reported issues, sent logs, and tested builds between releases. Every report shaped this one.

### Known issues

- iStats menu bar items may be hidden when another item gets hidden. We are working with the iStats developers to resolve this issue.
- An app with several menu bar items that renamed them in the macOS 27 upgrade may need those items reassigned once by hand.
- Items whose title is live text (a temperature, a clock, a transfer rate) are placed by macOS from memory rather than from the layout table. They can land next to where you put them rather than exactly there.
- Flux cannot be seen or properly handled by Thaw.

## [3.0.0-alpha.2] - 2026-09-11
We reenable the cursor free method, reorders now land the moment you drop an item, and the cursor stays yours. Plus, a fix for layouts saved on macOS 26 being discarded on 27.

Hey, we have a Discord! Come say hi: [discord.gg/KDfWjWDnR4](https://discord.gg/KDfWjWDnR4). Something broke? [Open an issue](https://github.com/thaw-app/Thaw/issues/new/choose). Something missing? [Tell us here](https://github.com/thaw-app/Thaw/discussions).

<a href="https://www.producthunt.com/products/thaw-2?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-thaw-3" target="_blank" rel="noopener noreferrer"><img alt="Thaw - The only app that owns your whole menu bar, in and out | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1239794&amp;theme=light&amp;t=1788423441056"></a>

Thanks to @lathe-agent-oa (@TheBenMeadows) for [#1085](https://github.com/thaw-app/Thaw/issues/1085), the report that showed how layouts saved on macOS 26 were being discarded on 27, complete with the identifier pairs that made the fix possible.

---

### Upgrade from 3.0.0-alpha.1

1. Thaw asks for one new permission on launch: access to the menu bar layout table. A file panel opens on that one file. Select it, press Grant Access, done. Full Disk Access still works if you prefer it.
2. Nothing else to do. Profiles, saved layouts, and hotkeys carry over untouched.
3. Layouts saved on macOS 26 come back. Items that changed identity with the upgrade are matched to their saved entries again.

---

### Menu bar

- Reorders write the layout table. macOS 27 keeps every item's position in one protected file. With access to it, a move is a write and the bar re-sorts on its own in well under a second. The synthetic drag that hid the cursor and held your mouse for a second and a half is off.
- Menu bar layout access is the permission behind that write. You select the file once. The grant survives relaunches, app updates, and system updates. It is required, so onboarding asks for it next to Accessibility.

### Fixed

- When a saved layout does not apply, the log now says whether the order already matched or whether the saved entries no longer resolve to anything on the bar.

### Known issues

- iStats menu bar items may be hidden when another item gets hidden. We are working with the iStats developers to resolve this issue.
- An app with several menu bar items that renamed them in the macOS 27 upgrade may need those items reassigned once by hand.

## [3.0.0-alpha.1] - 2026-09-09

Thaw 3 is Thaw rebuilt and redesigned for macOS 27. A new engine on the platform's own model, a new settings window, new glass everywhere, and Swift 6.4 underneath.

Hey, we have a Discord! Come say hi: [discord.gg/KDfWjWDnR4](https://discord.gg/KDfWjWDnR4). Something broke? [Open an issue](https://github.com/thaw-app/Thaw/issues/new/choose). Something missing? [Tell us here](https://github.com/thaw-app/Thaw/discussions).

<a href="https://www.producthunt.com/products/thaw-2?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-thaw-3" target="_blank" rel="noopener noreferrer"><img alt="Thaw - The only app that owns your whole menu bar, in and out | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1239794&amp;theme=light&amp;t=1788423441056"></a>

Thank you to the more than 80 people who ran the preview builds, sent logs, and told us what broke. Every one of the areas below was shaped by those reports.

---

### Upgrade from 2.x

1. macOS 27 Beta 8+ is required. There is no 2.x compatibility layer.
2. Update channel is Nightly for now.
3. The Ice-era settings migrations have been removed. They could never run against the new defaults domain, so nothing is lost by dropping them.

---

### Not here yet

Three things from the 2.1 preview line are still on their way to macOS 27. Another one will be available on a future update.

- Scripts: script-driven bar modules are being tested by macOS 26 users on the 2.1.0 beta and will be added in a later 3.0 build. The Scripts pane is here as a preview of where they will live.
- Widgets: the Widgets pane is a placeholder so the destination is discoverable; it holds no settings yet.
- Item triggers: the full condition engine from 2.1, where an item moves on battery level, the frontmost app, a network, a Focus, and the rest, is not ported yet. What is here is the reveal-on-icon-change rule.
- Rotating diagnostic logs: the system for keeping and cycling through diagnostic logs is not yet implemented; it will appear in a future 3.0 build.

---

### New

#### Menu bar

- Manual arrangement: Thaw never moves an item. You arrange the bar yourself with ⌘-drag, Thaw records what it sees and confines itself to hiding. Classic menu bar manager experience.
- Zen mode seals the whole bar with one hotkey. Reveals and hover tricks stand down until you toggle it back.
- Item groups bundle items so they move as one, including across sections. Same-app clusters group on their own and dissolve on request.
- Spacer items create gaps on purpose: pick a width and drag them like any item.
- Items that ask for attention can surface themselves. A blinking icon briefly shows the section holding it, with a cooldown so a chatty icon cannot keep the bar open. Off by default.
- App icons where captures cannot go: items nobody can capture draw their owning app's icon, so the Thaw Bar, the layout pane, and search work with Accessibility alone.
- Presenter mode: with the camera and microphone watch on, the bar collapses to zen mode while either is in use and restores after. It works alongside zen mode while presenting.
- Confirmations: a small capsule under the bar confirms the verbs that otherwise succeed invisibly (zen on, hidden items shown, profile applied).

#### Thaw Bar and appearance

- A Thaw Bar of its own: shape, tint, and border for the bar, independent of the menu bar it mirrors, and one per-display section instead of repeated blocks.
- Adaptive Gradient tint builds a gradient from the wallpaper's two dominant colours instead of one average. Wallpaper changes re-tint the bar at once; the poll stays only for dynamic and aerial wallpapers.
- Per-Space appearance overrides, so the bar can dress differently on each Space.

#### Layout

- A standalone layout editor opens on its own from a hotkey or a `thaw://` action, with glass chrome and last-pane restore. Items can be activated straight from it.
- Hover spotlighting: resting on a tile in the layout pane lights the matching item in the real bar. Clicking it opens the inspector.
- Displays as a spatial picker, arranged the way they sit on your desk, with per-display spacing applied inline.

#### Search and launchers

- Search remembers. Recently activated items sit at the top of an empty query, and selecting a result spotlights the item in the real bar.
- Item palette (Lab): a centred launcher for your menu bar items, hidden ones included. Type part of a name or the owning app and press Return.
- Assisted item palette (Lab): a large list of every item right where the pointer is, with big rows to read and click.
- Menu bar magnifier (Lab): rest the pointer on the bar and a blown-up slice appears below it. Each icon gets a large outline you can click, and the one you point at is named. Works without Screen Recording; the pixels need it.

#### Settings

- Simple Mode collapses Settings to one page, ordered by what you touch. Everything it hides is still there when you switch it off.
- Sidebar by topic: Menu Bar, App, Automation, and More. Rows carry a plain glyph, groups fold, arrow keys move through rows and Return selects, and a profile strip pinned to the foot switches profiles without opening the Profiles pane.
- Search in the toolbar. Results take over the detail column with a result count and an empty state that names the query.
- What's New and Acknowledgements are reading pages: a path of releases along the top, one large title with the release date under it, and the notes at reading size on the app's own glass.
- A Tools pane gathers the troubleshooting helpers in one place, with the destructive ones last.
- Onboarding is restyled in the same language as the rest of the app. Welcome to the new Thaw, arrange the real bar with a Tidy for me option, then ask for access. Denying Accessibility no longer strands you, Screen Recording is asked for once and takes no for an answer, a first-run hint teaches hiding in place, and onboarding can be replayed from Settings.
- Accessibility: Reduce Transparency, Increase Contrast, and Reduce Motion are honoured on every glass surface. Icon-only buttons have names, the sidebar rail is reachable by keyboard, selection is marked without relying on colour, and type sizes follow the Dynamic Type scale.
- Layout backups can be restored inside Thaw, from the Tools pane.

#### Privacy

- A Privacy pane: permissions, the capture inspector that shows exactly what the app reads from the screen, and every network call the app makes, each with a switch and one button to turn them all off. A test fails the build if a network client appears anywhere the list does not account for.
- Camera and microphone watch (Lab): a banner names the app that took the microphone, and another says when a camera turns on. While either is in use, Thaw's menu lists what is using it. Banners can be pinned to a display, or follow the pointer, and placed left, centre, or right.
- Menu bar history (Lab): when items appeared in and disappeared from the bar, stored in Thaw's own settings and cleared when the experiment is turned off.

#### Profiles and Spaces

- Per-Space profiles: bind a profile to a Space the way it binds to a display. Precedence is Focus Filter, then Space, then display.
- Per-Space presentation: show or hide the bar per Space, and see which Space each rule belongs to.
- A profile shows what applying it would change before you apply it.

#### Automation, Shortcuts, and the command line

- Rules: reveal on icon change with a cooldown, global and per-profile hooks that run a script when a profile applies, a script environment with its own variables and timeout, and a whitelist of apps allowed to change settings over `thaw://`.
- Shortcuts and Spotlight: an action opens a chosen item's menu, revealing it first if hidden, alongside actions to reveal hidden items, toggle zen mode, and apply a profile.
- Control Center widgets toggle hidden items and zen mode from Control Center.
- A command-line client: `thawctl` drives the `thaw://` control plane from a terminal.

#### The Lab

- A home for experiments you can opt into early. Turning any experiment off returns the app to normal, and each one says exactly what it does.
- Menu bar overlay: your items drawn in a Thaw strip that appears when you point at the space they left, while the system bar keeps its app menus, clock, and modules.
- Show item details on hover (beta): a small readout under an item while the pointer rests on it, showing what the item already reports.
- Hide Finder menus on the desktop: clicking the desktop puts Finder's menus in the bar; this covers them until you switch away.
- Transport bar: a floating capsule at the bottom of the display your pointer is on, with the active profile, the hidden and always-hidden toggles, zen mode, and a close button. It never takes focus.

### Changed

#### Under the hood

- Rebuilt from the ground up on a new architecture. Thaw 3 is a new codebase, not a patched fork. The item manager cluster, AppState, MenuBarManager, the image cache, the layout bar, ControlItem, appearance, and search were written anew; the Ice-branded identifier vocabulary is Thaw's own, with persisted keys pinned so nothing you saved is lost; and the migrations that could never run are gone. The rewrite paid down years of technical debt at the same time: dead machinery and one-case abstractions are deleted, the engine sits behind explicit seams that can be tested in isolation, and the hot paths were rebuilt with performance in mind.
- Reorders are planned as a diff. The engine computes the smallest set of moves against the live order instead of walking the bar pair by pair. The seconds of silence before a synthetic drag starts are gone, the native overflow chevron is treated as menu bar chrome rather than an item, and on a notched display concealed items are revealed for capture one at a time.
- Swift 6.4 and strict concurrency. The `@Observable` migration is complete, with zero `ObservableObject` conformances left. Detached tasks moved onto `@concurrent` callees, workspace notifications are debounced through swift-async-algorithms, and the engine reads its settings through a configuration protocol instead of reaching into AppState.
- Every ScreenCaptureKit call has a watchdog, so a capture that never answers cannot hang the refresh loop. An XPC capture helper is built in and off by default until it has been verified on macOS 27.
- Less idle work. The polls that used to ask the window server questions whose answers had not changed now latch, memoize, or rate-limit, and the glyph cache publishes only when a glyph actually changed.

### Known issues

- On a notched display, when the frontmost app's menu is long enough to wrap past the notch, Thaw can repeatedly try to move items and briefly take the cursor. A fix is coming in alpha 2.
- iStats menu bar items may be hidden when another item gets hidden. We are working with the iStats developers to resolve this issue.

## [2.1.0-beta.2] - 2026-09-05

Hey, we have a Discord! Come say hi: [discord.gg/KDfWjWDnR4](https://discord.gg/KDfWjWDnR4).

Please report issues at [github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

<a href="https://www.producthunt.com/products/thaw-2?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-thaw-3" target="_blank" rel="noopener noreferrer"><img alt="Thaw - The only app that owns your whole menu bar, in and out | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1239794&amp;theme=light&amp;t=1788423441056"></a>

Thanks to everyone who tested the beta and sent logs. @commanderk33n found and fixed the Spotlight crash. @camguillory and @nk-tedo-001 co-authored the settings work. @3raxton reported the launch icon and profile layout bugs, @nickawilliams reported the Thaw Bar toggle, and @joaofrgomes helped pin down how item spacing really behaves.

This build has two new features, a rework of how Thaw moves items on its own, and four reported fixes. The worst of the fixes is not a beta bug at all: changing menu bar spacing could kill Spotlight outright, and it stayed gone until the machine was rebooted (#720, found and fixed by @commanderk33n). Spacing is re-applied whenever a display connects or disconnects, so the crash fired again on every dock and undock. From the beta.1 reports: revealing a hidden item could drop it on the wrong side of the chevron, so the reveal failed and the item stayed put (#1035); the "Thaw took too long to respond" report turned out to be a Control Center window left behind by an exited Thaw process, freezing the item cache for as long as it stuck around (#1032); and the Capture Inspector was showing people the bottom of their screen instead of their menu bar (#1033).

---

### Upgrade from 2.1.0-beta.1

1. Update in place through Sparkle on the beta channel. Stable stays on 2.0.1 until 2.1.0 leaves beta.
2. No schema or `defaults` changes. Profiles, saved layouts, and hotkeys carry over untouched.
3. If you have been clearing a stuck menu bar with `killall ControlCenter`, you should not need to after this update.
4. Menu bar items that launchd owns, Spotlight and Dock and WindowManager among them, are now restarted through `launchctl` when a spacing change is applied. That is a hard restart rather than the graceful quit they used to get, which is the operation launchd is built for but is still a change in behavior.

---

### New

1. Image-change triggers gain comparison modes and a preview (#1006). A condition can compare the current icon to its captured reference in two ways: Fuzzy, which ignores small rendering noise, or Exact, which reacts to any normalized pixel-content difference. The trigger editor shows the captured reference icon and asks for a recapture when an older reference is switched to Exact. Existing saved conditions keep working and read as Fuzzy.
2. Failed automatic moves save a redacted diagnostic report (#994, #1004). Section placement, new-item relocation, control-divider ordering, saved-layout and profile application, and notch-overflow rebalancing all route through the same rule: a definitive failure saves a redacted report, Thaw keeps the newest 20, and a notification opens the file in Finder. Cancelled, superseded, stale, transient, and input-busy outcomes stay silent. Presentation cooldowns keep one failing item from turning into an alert storm, and no cooldown suppresses the report itself.

### Fixed

1. Changing menu bar spacing no longer kills Spotlight until the next reboot (#720, thanks @commanderk33n). Thaw terminated each menu bar item and relaunched it with `NSWorkspace.openApplication(at:)`, which makes Thaw the launching parent. A system LaunchAgent can carry a launch constraint that permits launchd as its only launching parent, so the kernel killed the new process at exec: every `Spotlight-*.ips` report ends in a CODESIGNING termination, "Launch Constraint Violation", with no frames on the faulting thread and a process that lived about ten milliseconds. Two things then made it permanent. The fallback relaunch retried the same illegal launch and produced a second crash report about eight seconds later, and `com.apple.Spotlight` sets `KeepAlive.SuccessfulExit=false`, so launchd would not respawn it either: `terminate()` is a successful exit. Spacing is re-applied on display connect and disconnect, which is why this landed on every dock and undock. Items owned by a system LaunchAgent are now restarted with `launchctl kickstart -k gui/<uid>/<label>` at both relaunch sites. The label comes from the agent's own plist rather than from the bundle identifier, because the two diverge on exactly the items that matter: `com.apple.dock` is labelled `com.apple.Dock.agent`, `com.apple.systemuiserver` is `com.apple.SystemUIServer.agent`, and nine of the twenty-six LaunchAgent-backed processes on a stock system differ this way, so a bundle-identifier rule would have rescued Spotlight and quietly missed the rest. `launchctl` is declared in `Info.plist` the way the existing `defaults` path is, so it is never resolved through `PATH`.
2. A Control Center window left behind by an exited Thaw no longer freezes the item cache (#1032). Control Center can outlive the Thaw process whose status item it hosted and go on serving the window. The reporter carried one across three relaunches until `killall ControlCenter` cleared it: window 639, tagged under Thaw's own bundle identifier, capturing no image and answering to no owner. Thaw took it for one of its own twice over. It was planned against as an unmanaged item, so live items were moved relative to a window with nothing behind it, and the log has Battery moved to the right of it. It is also self-titled under Thaw's own namespace, which makes it the first signal read as a bar-wide window-name degradation, so every reading that contained it was thrown away as a failed observation: 436 of them across the reporter's three logs, each one holding a cache that had been stale since the orphan appeared. A reorder planned against a frozen cache is the "took too long to respond" the report is titled after. These windows are now dropped alongside the duplicate control items, before the degradation check, which already expects ghost windows to be gone by the time it runs. Ownership is decided by window number rather than by title, so a control item of Thaw's own whose title really has degraded stays in the reading and still reaches that check.
3. Revealing a hidden item lands it on the side of the chevron it was aimed at (#1035). A temporary show drops the item left of the chevron at exactly the chevron's own minX. That coordinate is the boundary itself, so AppKit is free to place the item on either side of it, and here it picked the wrong side: attempt 2 in the reporter's log planned a target of 837.0 and then measured the item at 863.0, past the trailing edge of a 26pt chevron. The ordinal check rejected that landing, correctly. The one-point bias added for #923 already solves this, but it skipped the chevron on the grounds that the chevron divides no sections and so resolves no ambiguity. What makes a drop point ambiguous is that it is an item's own edge; whether the item divides two sections has nothing to do with it. The chevron is biased now too. The retry budget behind that move is also restored: the fast path cut it to 2 in 2.0.0-beta.2 so that a failing retry loop would not show as jitter, which left a reveal one wrong guess away from giving up, and that is where the reporter's bisect lands, since 1.2.0 gave the move all 8 attempts. The second half of the report stays open. A move that exhausts its attempts still delivers a real click to whatever sits under the cursor.
4. The Capture Inspector shows the menu bar rather than the bottom of the screen (#1033). It built its band from `NSScreen.frame`, which puts the origin at the bottom left, and then handed that band to a capture path that assigns it to `SCStreamConfiguration.sourceRect`, where the origin is at the top left and y increases downward. Read the second way, `frame.maxY - menuBarHeight` is a distance measured down from the top of the display, so on a display of height H the inspector selected the strip at H minus the menu bar height: the bottom edge of the screen, and whatever window happened to be sitting there. Nothing downstream could catch it. Both readings produce a band of identical size, so the pixel dimensions in the log looked right, and the rect stayed inside the display so the bounds guard passed. The band now comes from `CGDisplayBounds`, which is already in the coordinate space the capture expects, and the screen bounds, display frame, and computed source rect are all logged, so a future misplacement is legible from a log instead of only from a screenshot.

---

1. The Thaw Bar keeps its cached glyphs across window ID changes (#1046). Icons no longer blank out when items are recycled behind the scenes.
2. No blank slot for the Thaw icon at launch (#1043). The icon's hidden preference was applied only after the first asynchronous settings pass, so a launch with the icon disabled showed a blank space in the menu bar until it landed. The preference is now applied during control item setup, before any of that can render.
3. The Displays pane says what it does (#1045, #961). Displays with their own settings are marked Custom, and a note says those settings take precedence over the global template, which explains why toggling the template seemed to do nothing. Per-display item spacing now only edits the display that hosts the menu bar, because macOS keeps one spacing value for the whole system and follows it; other displays show their saved value with an explanation of when it applies.

### How automatic moves work now

The move engine was rebuilt in five steps (#999 to #1003, merged as #1041). Move gestures stay on the menu bar: the press-release guard lives inside the event sequence now, so a stalled drag is always released. Every automatic move runs under a transaction budget with a hard deadline, and a policy decides per attempt whether to retry or stop, so a stuck move can neither walk the bar nor spin without end. Layout editor cache refreshes are transactional, so a dropped refresh cannot strand a frozen editor. Automatic multi-move batches are coordinated: each move re-validates its preconditions while holding the move gate, so a user move invalidates a stale batch instead of racing it. Editor transitions are stabilized with generation-based drag state, stale-thumbnail rejection while a container is frozen, and window-based drag identity that survives Control Center identity resolution.

Earlier in the same batch (#993 to #998), move outcomes became explicit and attributable, hosted item identities are reconciled safely, persisted identity seeds are bounded, moves are serialized and preflighted, and diagnostic reports redact sensitive values before anything is written to disk.

### Dependencies & localization

- Source strings repaired, including the automatic grammar agreement that two of them had lost (#1036).
- Crowdin sync for `Localizable.xcstrings` (#1030, #1037). Russian is the big mover, from 69.3% of the catalogue to 82.6%.
- More Crowdin sync (#1040): new Russian and Japanese translations, improved Thai plural formatting, and Russian plural forms for several messages.
- The build and release workflows run on macOS 27 runners (#1034).
- Copyright headers updated across the project (#1026).
- Two triple-nested closures unnested, which clears both open SonarCloud maintainability issues.

## [2.1.0-beta.1] - 2026-09-03

Hey, we have a Discord! Come say hi: [discord.gg/KDfWjWDnR4](https://discord.gg/KDfWjWDnR4).

First beta of the 2.1.0 line. This is the wave the 2.0.0 notes pointed at: triggers, groups, zen mode, Simple Mode, spacers, and a Thaw Bar that dresses itself. Anything that changes behavior ships switched off; flip it on when you want it.

---

### Upgrade from 2.0.1

1. Pick the beta channel in Settings → Updates. Stable stays on 2.0.1 until 2.1.0 leaves beta.
2. No schema or `defaults` changes. Profiles, saved layouts, and hotkeys carry over untouched.
3. Trigger conditions are gated per feature under Settings → Developer. Battery and power work out of the box; everything else is a switch you flip deliberately.

---

### New

- Item triggers move a menu bar item when something happens: battery level, power source, frontmost or running app, network, VPN, Wi-Fi, Bluetooth, audio device, displays, a time window, a Focus, a place, Energy Mode, thermal pressure, camera or mic use, a script's exit, or another icon changing. Conditions combine with all/any/none, actions invert, and a wrong verdict costs a brief reveal instead of a rearranged bar. Designed and implemented by @alvst (#735, #965).
- Item groups bundle items so they move as one, including across sections, matching the macOS 27 semantics. Same-bundle clusters group automatically and dissolve on request.
- Zen mode seals the whole bar with one hotkey. Auto-reveals and hover tricks stand down, and a blinking icon does not get to reopen what you closed. Toggle it again to hand the bar back.
- Simple Mode collapses Settings to one page, ordered by what you actually touch. Everything it hides is still there when you switch it off.
- A Tools pane gathers the destructive troubleshooting helpers in one place, plus announcements and Sparkle feed pinning.
- Spacer items create gaps on purpose: pick a width and an optional fill, then drag them like any item.
- Per-Space profiles bind a profile to a Space the way it already binds to a display. Bindings use the window server's per-Space `uuid`, since the ID is renumbered at logout. Precedence is Focus Filter, then Space, then display.
- Wallpaper changes re-tint the bar immediately. Thaw now watches the wallpaper store instead of polling for it. The poll stays for dynamic wallpapers, which change their pixels without ever rewriting that file.
- Adaptive Gradient tint builds the gradient from the wallpaper's dominant colours instead of one averaged brown. Colours are bucketed and taken most-covering first, skipping any too close to one already taken.
- Items that ask for attention can surface themselves. A blinking status icon briefly shows the section holding it. A blink is told apart from a clock or a battery percentage by whether the icon keeps returning to a state it already showed. Off by default under Advanced.
- A Thaw Bar of its own: shape, tint, and border for the bar, independent of the menu bar it mirrors (#248, thanks @kn666).
- Hidden icons that refresh at the slider rate. Captures run through a recyclable XPC helper, so the per-call dictionary leak stays out of the app (#942, thanks @camguillory).
- One Per display section: the repeated per-display blocks collapse into a single picker-driven section.
- A standalone layout editor opens on its own, with per-Space appearance overrides and last-pane restore; items can be activated straight from the editor (#985, thanks @alvst).
- App icons where captures can't go. Items nobody can capture draw their owning app's icon, so the Thaw Bar, the layout pane, and Search work with Accessibility alone.
- A hotkey for automatic rehiding (#665, thanks @nightah).
- Diagnostic logs that rotate by size and time (#974) and diagnostics rows you can edit (#976), both by @nk-tedo-001.

---

### Fixed

- A profile apply no longer walks the visible section into the hidden one (#1027, thanks @nk-tedo-001). On a three-display Mac after a restart, the reporter's bar went from twelve visible items to one in six seconds. The hidden divider was parked off-screen with two visible-bound items already stranded behind it, and Phase 1 had just declined to rescue them. A parked divider cannot be dragged onto (#899), so it hands off to the per-item pass. That pass then anchored its moves on the stranded items. A drop point derives from its anchor's leading edge, so each move pressed at a point off the display, AppKit dropped the item beside the parked anchor, and the next move anchored on the item just stranded: six desired-visible items followed each other out of the bar. Moves bound for the visible section now require an anchor that is actually on screen, and skip when it is not. Moves into the hidden and always-hidden sections are untouched: parking is how concealment works, and gating those would refuse every move into a collapsed section. A skipped move counts as unenacted, so the arrangement is not written back to the saved order as though it had been achieved.
- Control Center modules no longer persist under another app's name, and profiles that already carry one heal on load (#1027). The reporter's `main.json` held `com.techsmith.snagit.capturehelper:Battery`. On a three-display setup, the source-PID resolution matched Control Center's Battery window to Snagit's helper process, the resolved PID became the identifier's namespace, and the wrong spelling persisted. The live item reads `com.apple.controlcenter:Battery`, so it never matched the saved entry again: every apply planned Battery as an unmanaged arrival into the hidden section, and the reporter could not reorder it. No existing guard catches this. The PID did resolve, so the identity is not provisional. The title is not a generic slot, so the item is not transient. And one wrong PID is not a majority, so the #784 gate stayed quiet as designed. What does identify the item is the title: only Control Center names an item "Battery", "WiFi", or "FocusModes". Those titles under any other namespace are now treated as misattributed. The persistence path excludes them the way it excludes an unresolved item, and the load-time prune drops the ghost from saved orders and profiles outright, since the title alone is proof enough and no live twin is needed to confirm it; the module then re-persists under its real name on the next cycle that resolves it properly. The cost of a wrong verdict is small: an app that genuinely titles its item "Battery" or "Clock" keeps its movability and only loses its persisted position. Generic `Item-N` slots are never touched, since a third-party app's own slot is indistinguishable from a misattributed one by title alone.
- A bulk apply no longer dispatches while the section dividers sit out of order (#1027). In the same log, both of the reporter's other control items were classified into the hidden section before any apply ran. The dividers were scattered rather than collapsed onto one coordinate, so the zero-width gate from #868 passed while every section assignment derived from that reading was wrong. Both apply paths, the saved-order dispatch and the profile pass's fresh re-read, now refuse a reading that places the visible control item or the always-hidden divider outside its own section. The refusal also attempts recovery: it un-parks a stranded hidden divider and re-seats the visible chevron, so a scrambled bar returns to a state the gate accepts instead of staying stuck. A divider that is absent still passes. A disabled always-hidden section has no divider by design, and a missing divider is what the #849 gate already handles.

---

### Dependencies

- `swift-system` is declared directly; Collections and AsyncChannel joined the lockfile. The last XCTest suites moved to Swift Testing.

## [2.0.1] - 2026-09-02

Help us translate Thaw at [crowdin.com/project/thaw](https://crowdin.com/project/thaw).

Please report issues at [github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

Five fixes from field reports against 2.0.0, nothing new. The one most people will notice: option-click and double-click on the menu bar toggled the always-hidden section in every 1.x build, and both went dead the moment you upgraded to 2.x (#1012). The largest under the hood: after a restart, the menu bar could sit wherever macOS had dropped the items, and re-applying the profile in Settings refused to run at all (#991). The rest: item previews work again in the layout editor on mixed Retina and non-Retina setups (#990), a drag into an empty collapsed section completes instead of deadlocking or timing out (#988, #1010), and the menu bar appearance follows space switches on multi-display systems, including the macOS 26 setups where the per-display space query stops answering (#794). Two release candidates carried the work; their entries below keep the per-fix detail.

---

### Upgrade from 2.0.0

1. Update in place through Sparkle.
2. If you came from 1.x and never touched the two click-gesture toggles in Settings, General, both come up on after this update, the way they behaved in 1.x. Turn either one off there and Thaw keeps that choice. Anyone who already set them explicitly, on or off, is left alone.
3. No schema or `defaults` changes. Profiles and saved layouts carry over untouched.

---

### Fixed

1. The 1.x click gestures survive the upgrade to 2.x (#1012). Option- click and double-click on the menu bar toggled the always-hidden section unconditionally in 1.x. 2.0 turned both into opt-in settings that default to off, and the keys behind them did not exist for anyone upgrading, so both gestures silently stopped working with no setting visibly changed. Both now come up on when they have never been explicitly set, and an explicit choice, including off, is never overwritten. Separately, the control items' phantom-click suppression sat in front of the whole event switch and swallowed right-click along with it, so the context menu was unreachable whenever the menu bar transiently had no item windows on the active space. That guard is now scoped to the left mouse-down it was written for.
2. Profile applies survive a missing always-hidden divider (#991). After a restart the divider rests parked offscreen, and on macOS 26 that parked window intermittently drops out of the item list Thaw enumerates. Lookup then returned nil for the divider while downstream steps still treated the pair as fully resolved: applies skipped wholesale ("always-hidden divider unresolved while its section is enabled") or abandoned after the hidden-boundary moves had already run ("control items degraded before moving AH_ctrl" in the attached log, four milliseconds after a clean tag resolution). The reporter's bar never matched the saved profile, and manual re-applies failed the same way. The control-item pair now recovers the divider from its own window record, the authoritative channel the hidden divider has had since #754, and refuses to adopt a lookalike window from a duplicate Thaw instance. A divider the window server no longer knows is still refused, now under an accurate message instead of "control items degraded".
3. Layout editor previews render on mixed-scale display setups (#990). Composite captures compared pixel width against bounds times the display scale and rejected any mismatch, but on a 1.0x external beside a Retina display the capture backend picks its own scale: the log recorded 70 rejections, an empty image cache, and gray placeholders for every item. Both composite paths now derive the scale from the capture itself, the same check single-item captures have used since #851, and degenerate zero-width windows are filtered from the bounds union so one orphaned window cannot reject a whole batch.
4. A drag into an empty collapsed section completes instead of refusing forever (#988, #1010). The #923 guard refuses an editor drag whose destination divider is parked offscreen and suggests opening the section first; with every item in always-hidden there was nothing to open and nowhere to drop, which is exactly the reporter's bar. Thaw now reveals the empty destination, retargets the drag onto the freshly revealed divider, and re-conceals the section once the item settles. The first cut of that reveal expanded only the destination section, and the always-hidden divider parks to the left of the hidden section's content: with the hidden section collapsed behind its 10000-point spacer, the revealed divider was re-placed just left of that still-parked content and never came onscreen, so the drag still timed out into the same refusal. The reveal now expands the hidden section alongside the always-hidden section and restores both once the item settles. If the divider does not return within two seconds the old refusal stands. A drag cancelled mid-reveal, or one the move watchdog gives up on, restores the sections' previous state instead of leaving them showing. Disabled sections never reveal.
5. Overlay panels stay on the space you are looking at (#794). A panel kept whatever space was current when it was last shown; with "displays have separate spaces" enabled, every ctrl-arrow switch revealed a vanilla menu bar on both displays, and the tint, shape, and background appeared only on the space that was current at launch. Panels now check per display whether they sit on that display's current space and re-home only when actually stranded. Because the check compares each panel against its own display, the fullscreen drift that forced the old flag's removal cannot return. A re-check shortly after each switch re-shows a panel that a raced space read leaves behind, so the old 60-second housekeeping timer stays a backstop rather than the recovery path. On the macOS 26 setups behind the reports that stayed open after that first cut, the per-display space query stops answering, and the code read the silence as "the overlay panel is already in place", so the tint, shape, and background stayed stuck on the launch space for every recovery path. The panel on the display that owns the active menu bar now falls back to the global active space, which coincides with that display's current space by definition. The decision logs its inputs, so any report that survives this can be pinned to a branch.

---

### Dependencies & localization

- Crowdin sync for `Localizable.xcstrings` (#992, #1019, #1021).
- github-actions group bumped with four updates (#1011), and `softprops/action-gh-release` bumped on its own (#1018).

## [2.0.1-rc.2] - 2026-09-01

Please report issues at [github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

Three fixes from rc.1 field reports, nothing new. The one most people will notice: option-click and double-click on the menu bar toggled the always-hidden section in every 1.x build, and both went dead the moment you upgraded to 2.x. The other two are narrower. A drag into an empty always-hidden section still timed out when the hidden section happened to be collapsed as well, and the space-switch re-homing that landed in rc.1 did nothing at all on the macOS 26 setups where the per-display space query stops answering.

---

### Upgrade from 2.0.1-rc.1

1. Update in place through Sparkle.
2. If you came from 1.x and never touched the two click-gesture toggles in Settings, General, both come up on after this update, the way they behaved in 1.x. Turn either one off there and Thaw keeps that choice. Anyone who already set them explicitly, on or off, is left alone.
3. No schema or `defaults` changes. Profiles and saved layouts carry over untouched.

---

### Fixed

1. The 1.x click gestures survive the upgrade to 2.x (#1012). Option-click and double-click on the menu bar toggled the always-hidden section unconditionally in 1.x. 2.0 turned both into opt-in settings that default to off, and the keys behind them did not exist for anyone upgrading, so both gestures silently stopped working with no setting visibly changed. Both now come up on when they have never been explicitly set, and an explicit choice, including off, is never overwritten. Separately, the control items' phantom-click suppression sat in front of the whole event switch and swallowed right-click along with it, so the context menu was unreachable whenever the menu bar transiently had no item windows on the active space. That guard is now scoped to the left mouse-down it was written for.
2. A drag into an empty, collapsed always-hidden section completes even when the hidden section is collapsed too (#1010). The reveal added in #988 expanded only the destination section, but the always-hidden divider parks to the left of the hidden section's content: with the hidden section collapsed behind its 10000-point spacer, the revealed divider was re-placed just left of that still-parked content and never came onscreen. Every such drag timed out into the "open the section first" refusal, advice that could not help, since only expanding the hidden section puts the always-hidden boundary onscreen. The reveal now expands the hidden section alongside the always-hidden section and restores both once the item settles.
3. Menu bar appearance re-homes after a space switch even where the per-display space query goes quiet (#794). On the macOS 26 setups behind the reports still open against rc.1, that query stops answering, and the old code read the silence as "the overlay panel is already in place", so the tint, shape, and background stayed stuck on the launch space for every recovery path. The panel on the display that owns the active menu bar now falls back to the global active space, which coincides with that display's current space by definition. The decision logs its inputs, so any report that survives this can be pinned to a branch.

---

### Dependencies & localization

- Crowdin sync for `Localizable.xcstrings` (#992).
- github-actions group bumped with four updates (#1011).

## [2.0.1-rc.1] - 2026-08-31

Please report issues at [github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

Four fixes from field reports, nothing new. The largest: after a restart, the menu bar could sit wherever macOS had dropped the items, and re-applying the profile in Settings refused to run at all (#991). The always-hidden divider's window had dropped out of the item list while parked offscreen, so every layout apply that needed it either skipped itself or quit partway through. Thaw now recovers that divider from its own window record instead of searching the list. The rest: item previews work again in the layout editor on mixed Retina and non-Retina setups (#990), a drag into an empty collapsed section completes instead of deadlocking (#988), and overlay panels follow space switches on multi-display systems (#794).

---

### Upgrade from 2.0.0

1. Update in place through Sparkle.
2. No settings, schema, or `defaults` changes in this release. Profiles and saved layouts carry over untouched.

---

### Fixed

1. Profile applies survive a missing always-hidden divider (#991). After a restart the divider rests parked offscreen, and on macOS 26 that parked window intermittently drops out of the item list Thaw enumerates. Lookup then returned nil for the divider while downstream steps still treated the pair as fully resolved: applies skipped wholesale ("always-hidden divider unresolved while its section is enabled") or abandoned after the hidden-boundary moves had already run ("control items degraded before moving AH_ctrl" in the attached log, four milliseconds after a clean tag resolution). The reporter's bar never matched the saved profile, and manual re-applies failed the same way. The control-item pair now recovers the divider from its own window record, the authoritative channel the hidden divider has had since #754, and refuses to adopt a lookalike window from a duplicate Thaw instance. A divider the window server no longer knows is still refused, now under an accurate message instead of "control items degraded".
2. Layout editor previews render on mixed-scale display setups (#990). Composite captures compared pixel width against bounds times the display scale and rejected any mismatch, but on a 1.0x external beside a Retina display the capture backend picks its own scale: the log recorded 70 rejections, an empty image cache, and gray placeholders for every item. Both composite paths now derive the scale from the capture itself, the same check single-item captures have used since #851, and degenerate zero-width windows are filtered from the bounds union so one orphaned window cannot reject a whole batch.
3. A drag into an empty collapsed section completes instead of refusing forever (#988). The #923 guard refuses an editor drag whose destination divider is parked offscreen and suggests opening the section first; with every item in always-hidden there was nothing to open and nowhere to drop, which is exactly the reporter's bar. Thaw now reveals the empty destination, retargets the drag onto the freshly revealed divider, and re-conceals the section once the item settles. If the divider does not return within two seconds the old refusal stands. A drag cancelled mid-reveal, or one the move watchdog gives up on, restores the section's previous state instead of leaving it showing. Disabled sections never reveal.
4. Overlay panels stay on the space you are looking at (#794). A panel kept whatever space was current when it was last shown; with "displays have separate spaces" enabled, every ctrl-arrow switch revealed a vanilla menu bar on both displays, and the tint, shape, and background appeared only on the space that was current at launch. Panels now check per display whether they sit on that display's current space and re-home only when actually stranded. Because the check compares each panel against its own display, the fullscreen drift that forced the old flag's removal cannot return. A re-check shortly after each switch re-shows a panel that a raced space read leaves behind, so the old 60-second housekeeping timer stays a backstop rather than the recovery path.

## [2.0.0] - 2026-08-30

Please report issues at [github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

Hey everyone. Thaw 2.0 rebuilds the app around macOS 26 (Tahoe): Liquid Glass throughout, a redesigned settings surface, an automation layer built on `thaw://`, and a menu bar pipeline rewritten around item identity, layout persistence, and knowing when to leave the bar alone. The cycle ran twenty-two releases: `1.3.0-beta.1` shipped Settings Profiles in April, fifteen betas followed, and six release candidates carried the work home. Nearly everything after beta.15 came out of field logs, real menu bars misbehaving in ways no test caught. This entry walks the run by theme. The detailed per-fix notes live in the RC entries in the [full changelog](https://github.com/thaw-app/Thaw/blob/development/CHANGELOG.md).

---

### Upgrade notes

1. **From 1.x:** Thaw 2.0 requires macOS 26. On macOS 14 or 15 you stay on
   `1.3.0-beta.1` (#427).
2. **From any 2.0 RC:** in-place Sparkle update. Failure-ledger marks clear
   on build change, and an explicit `defaults write` override still beats
   any shipped default.
3. **Per-display spacing:** the schema changed during the beta cycle; older
   profiles fall back to the active display's value rather than failing to
   load.
4. **Update feed:** new installs use `thaw-app/updates`; existing installs
   on the legacy stonerl feed keep receiving the mirrored appcast.

Known issues carried from the RCs are listed at the end of each RC entry in
the [full changelog](https://github.com/thaw-app/Thaw/blob/development/CHANGELOG.md).

### What's next

**2.1.0 is on its way to the beta channel.** It adds:

- Item groups that stay together and move as one unit.
- Item triggers that run scripts and react to Focus, a geofence, camera or mic use, or a script's own result (#735, #965).
- Zen mode, per-Space profiles, and per-Space appearance overrides (#958,
  #960).
- [Simple Mode](https://github.com/orgs/thaw-app/discussions/550), a Tools pane, spacer items you create yourself, and a standalone layout editor.
- A hotkey for automatic rehiding (#665), a Thaw Bar with its own shape and tint, and one Per display section in place of the repeated blocks.
- Hidden icons that refresh at the slider rate (#942) and diagnostic logs that rotate by size and time (#974).

Screen Recording also becomes optional in practice. Items with no capture draw their owning app's icon, so the Thaw Bar, the menu bar layout pane, and Search work with Accessibility alone instead of refusing to draw.

**Thaw 3.0.0 brings macOS 27 support**, on the nightly / alpha channel, which
you can select once you are on macOS 27. Thaw 3.0 is a rebuilt menu bar core. It adds:

- A quick-edit panel you summon with a hotkey.
- Hover spotlighting, so a search result lights up the item in the bar itself.
- A panel that descends from the notch with media transport.
- Control Center widgets, App Intents for Shortcuts, and `thawctl` as a headless
  CLI.

**Full Changelog**: https://github.com/thaw-app/Thaw/compare/1.3.0-beta.1...2.0.0

<p align="center">
  <a href="https://www.raycast.com/diazdesandi/thaw"><img alt="Works with Raycast" src="https://raw.githubusercontent.com/thaw-app/brand-assets/main/badges/works-with-raycast.svg" height="36" /></a>
  <a href="https://getdroppy.app/"><img alt="Works with Droppy" src="https://raw.githubusercontent.com/thaw-app/brand-assets/main/badges/works-with-droppy.svg" height="36" /></a>
</p>

---

### New

#### Built for macOS 26

- Native Tahoe support with the Liquid Glass design system across the main app, Settings, Search, and onboarding, including the glass tour for first launch.
- New macOS 26-style app icon designed and delivered by @JamesLautner (issue #5), with the clear-mode display refinement reported by @a35hie (#616).
- The minimum deployment target is now macOS 26. Systems on macOS 14 or 15 stay on the 1.x line (#427).

#### Profiles & Focus

The feature that started the cycle, from `1.3.0-beta.1`, implemented by @nightah:

- Save your entire Thaw configuration as a profile and switch instantly: create, duplicate, rename, and delete profiles; import and export them for backup or sharing; update an existing profile with the current layout, configuration, or both.
- Display Auto-Switch applies a display's assigned profile when you connect it.
- Focus Filter integration switches profiles as Focus modes activate and restores the previous one after.
- Profile hotkeys switch between favourites from the keyboard.
- Later in the cycle: capture previews next to the key behaviours (#887), Update All marks a profile active when its capture matches the running state (#904), applying a profile uses that profile's spacing offset (#903), snapshots became forward-compatible so new settings cannot break old files, legacy layouts import (#778, #779), and the layout cache re-arms when the active profile changes (#679).

#### Automation

- The `thaw://` scheme reads and writes settings, including doubles, enums, and per-display keys, with live UI sync.
- `thaw://authorize` triggers the permissions dialog without a settings operation, and `thaw://get?key=version` returns app version and build without whitelist auth.
- ThawCtl, a companion test app, drives the URI scheme from the command line with a `thawctl://` callback.
- Pre/post apply script hooks run globally or per profile, with configurable timeouts, environment variables such as `THAW_PROFILE_NAME`, non-blocking failures, and their own Automation pane.
- Per-item global hotkeys open any menu bar item's menu, across all sections; Electron and Chromium items go through an AX press, and bindings persist in profiles (#148).
- A version copy button in About puts the build identifier on the clipboard.

#### Menu bar appearance

- Configurable background and shape tint: none, solid, or gradient with light/dark variants, a Regular/Clear glass picker backed by `NSGlassEffectView`, borders, shadows, and opacity sliders. Tints render behind menu bar items at user-chosen opacity.
- Adaptive modes sample the wallpaper color behind the bar per display, cache colors before sleep, restore them on wake without a white flash, and stagger recapture for slow external displays until the color settles.
- The `.notch` shape kind splits the background at the physical notch, with a margin slider (0 to 15 px) and four-corner end-cap control; it behaves as full width on displays without a notch.
- Per-display menu bar spacing applies dynamically, preserves settings for disconnected displays, skips the full relaunch when only resolution changed (#551), warns before spacing relaunches with the choice saved per profile (#691), prompts before first apply, and falls back to a global template.

#### Thaw Bar & IceBar

- Horizontal, vertical, and grid layouts, left/right alignment options, panel resizing that follows its content, pill shapes that match the container, and grid columns with per-column max widths.
- Independent shape and border settings for the overlay versus Thaw Bar (#248), plus a per-display option to route only the always-hidden section to Thaw Bar (#751).
- Item reveal survives CPU load, a grace period stops the "no items" flash on display changes, and the live window ID is re-checked after sleep.
- Icon foreground colors adapt to each screen's menu bar background, including notched MacBooks and secondary displays.

---

### Reliability

#### Item identity & restoration

- Section restoration follows one deterministic path (baseIdentifier match to saved order, else macOS placement), replacing the namespace fallbacks that pulled unsaved items visible on restart. Blocked items are skipped instead of forced, and placed items stop drifting back into the new-items section.
- Startup settling waits on source-PID resolution rather than timers, auto-relocation is suppressed while settling runs, and stale PID resolution can no longer mis-namespace items after cmd-drag moves.
- A serialized cache gate prevents concurrent rebuild races, and lightweight 60-second polling catches late-registering items from background-only apps that never become frontmost.
- The item cache re-checks after every app launch so late arrivals sort into place, confirms stability across two reads, and keeps `displayID` handling off the main thread.
- LayoutReconciler consolidates the scattered icon-restore paths into one phase-based orchestrator with deferred post-apply refreshes and chevron position persistence.
- Menu bar height queries lost the `-1` sentinel that poisoned the height cache, and item bounds verify against the window server so temporary system items (recording indicators, mic, camera) leave no stale ghosts.

#### Control Center-hosted items

- MarkerPairResolver identifies proxies hosted by Control Center (Little Snitch among them) through width-matched marker windows.
- On single-display Macs a headless virtual display forces marker windows to publish, resolving those widgets to their real owners (#643). The phantom display was later hardened to 640×480 off-main, held briefly, with a one-strike blacklist (#661), and it never appears in Thaw's own display enumeration. Orphans stay put and are never relocated.
- Title-offset items (AirBuddy, SpamSieve, Cotypist) resolve by corroborated title with a width backstop, system status-item clones are excluded regardless of namespace (#662), and generic slots stay unresolved for the marker pass rather than guessing (#690).

#### Notch overflow

- Items that would hide behind the notch on MacBook displays are managed instead of lost, ejected to Thaw Bar (since `1.3.0-beta.1`).
- Overflow budgeting stopped double-counting spacing that ejected correctly-placed profile items at default settings, runs only against settled geometry (#681), and keeps the visible control item in place during ejection.

#### Interaction & everyday fixes

- Clicking File, Edit, View no longer trips show-on-click, hover, or scroll behaviours; event monitors health-check and recover themselves instead of dying until relaunch.
- Synthetic clicks keep out of Hot Corners and Show Desktop, restore the cursor reliably, and rehide logic stops stuck items saturating rehide or spinning popup detection.
- The always-hidden section answers option-click, double-click on the Thaw icon (configurable), and ctrl/option clicks on empty space; transient Live Activities and Game Mode agents are excluded from search, moves, and profile budgets.
- Right-click context menus work on secondary displays, quit lives in the secondary menu with ⌥-hold switching it to Restart Thaw, and a localized Support menu item links help resources.
- The search panel keeps its text between openings if asked, regains focus from the hotkey, and lets sections reorder and filter; layout-bar drags land across sections cleanly without false move alerts.
- Settings gained sidebar auto-fit, freed window sizing, per-pane polish, hidden dependent toggles when a section is disabled, and an option to disable icon refresh entirely (0 FPS).

The headline of the RC cycle was reliability: deterministic ordering with stable identities replaced the drift that let saved layouts scramble, reorder storms are bounded instead of endless, persist gates stop transient states from being written as user intent, and control-item pairing, notch overflow budgeting, scan cost, name memory, and divider recovery were rebuilt from field logs. Cold-start restore works, the 47 GiB memory growth is gone, hidden previews render, and the bar stops repairing itself into collapse. Details live in the RC entries in the [full changelog](https://github.com/thaw-app/Thaw/blob/development/CHANGELOG.md).

---

### Platform

#### Performance, memory & engineering

- Swift strict concurrency landed in beta.3 and deepened to Swift 6.2 with MainActor default isolation on the app target; locks migrated to `OSAllocatedUnfairLock`.
- ScreenCaptureKit replaced the SkyLight capture paths that leaked; the XPC item service answers one batch request instead of 40 to 64 concurrent per-window calls, which ended the jetsam kills; wallpaper capture went away entirely.
- The image cache got an LRU/concurrency overhaul with lossless disk keys, retain cycles in live refresh were closed, duplicate entries after reconnect removed, and caches rebuild on display connect/disconnect.
- Icon refresh normalized onto one grid: off, or `1/n` seconds for integer n in 1…30.

#### Distribution, security & localization

- Sparkle payloads publish to `thaw-app/updates`, mirrored to the legacy stonerl Pages feed; DMGs are built with a background image, signed, notarized, and carry SLSA Build L3 provenance.
- OSV dependency scanning gates releases, CodeQL analysis runs in CI, SonarCloud findings were cleared, explicit Xcode versions pin reproducible builds, and the project holds OpenSSF Best Practices Gold.
- Crowdin-driven localization with plural-aware strings and separated copy strings for cleaner translation; the tour ships complete in Spanish.

---

### Contributors

Thaw 2.0.0 was built by Toni Förster (@stonerl), René Jiménez (@diazdesandi), and Amir Zarrinkafsh (@nightah), with contributions, reports, diagnostics, translations, and patient testing from:

@aliaskar-rockeater · @alvst · @andredlng · @auspic7 · @beantownbytes · @billchirico · @bpresles · @brucemakes012 · @bytepl · @camguillory · @cbguder · @danielhopkins · @davidnichols-ops · @Daventure91 · @eli-yip · @exsesx · @gitmichaelqiu · @howardhey · @hxu · @JamesLautner · @jamesyc · @Jizzy015 · @kn666 · @kylewhirl · @lathe-agent-oa · @looseboy · @lucifercraig12345-create · @MashnoorKek · @nk-tedo-001 · @SAY-5 · @ShiroKSH · @Skyearn · @slatlasdev · @stu-carter · @subway-jack · @t4sh · @TheBenMeadows · @VailElla · @volcbs · @warmup72 · @wizaard88 · @yoodu · @YuriNachos · @ZeterMordio · @Zophiekat

and every translator working through Crowdin.

Thank you. This release would not exist without you.

---

### Support

If you find Thaw useful and want to support its development:

- GitHub Sponsors: https://github.com/sponsors/stonerl
- Ko-fi: https://ko-fi.com/stonerl
- Patreon: https://www.patreon.com/c/stonerl
- PayPal: https://www.paypal.me/tonifoerster

## [2.0.0-unreleased]

_Fixes made after 2.0.0-rc.5. Never tagged on their own; they ship inside
the 2.0.0 stable build, so they are not repeated in its release notes._

### Changed

- The update channel picker in Settings › About offers Stable, Beta, and
  Alpha instead of Stable and Development. The old "Development" setting
  subscribed to alpha and beta together, so there was no way to take
  release candidates without also taking the rewrite. Beta continues to
  mean release candidates of this app and still receives stable releases
  alongside them. Alpha is a parallel track carrying the rewritten app
  built against a new macOS, and it no longer drags the release candidates
  along with it. Alpha appears in the picker only on the macOS the
  rewrite targets, sharing its threshold with the startup compatibility
  warning that points users at it. Existing "Development" subscribers
  migrate to Beta, not Alpha.

### Fixed

- A hidden section that collapsed to zero width no longer stays collapsed.
  The divider recovery could not reach the state it repairs: it ran only
  when an apply reported a boundary mismatch, but the applies that mattered
  refused before computing one, and a divider can strand while the
  visible/hidden boundary reads consistent. A refused apply now counts as
  evidence, the streak that arms the rebuild survives a clean cycle, and
  the parked test reads both edges so a healthy collapsed section is never
  mistaken for a stranded one (#978).
- A relaunch clears a stranded divider again. macOS had autosaved the
  hidden divider to the left of the always-hidden one, and "keeping its
  stored position" during a rebuild restored the value that stranded it, so
  the app came back up already broken. An inverted stored position is now
  replaced with one that orders the two chevrons correctly (#978).
- Thaw no longer places the always-hidden divider beside an anchor that is
  itself parked offscreen. The drop point derives from the anchor's leading
  edge, so anchoring on a parked item dragged both further out. That is the path
  behind the mass hidden-to-always-hidden re-sectioning users reported, and
  behind a stranded divider acquiring a second fault (#978, #980).
- A profile no longer commits its saved section order when the apply that
  produced it left planned moves unenacted, so a partial arrangement cannot
  become the saved one (#978, #980).
- Dragging an item between sections in the layout editor now survives a
  restart. The move was recorded after placement had settled, by which
  point the save had already been skipped as being inside the post-move
  cooldown; the restore then read the drag as drift and reverted it (#983).
- Dragging an item onto a collapsed section in the layout editor is now
  refused with an alert naming the section, instead of spending eight
  attempts dragging the item offscreen and reporting a generic failure. A
  collapsed section's divider expands into an offscreen spacer, so the drop
  point sat thousands of points off the display (#923).
- An item's placeholder in the layout editor picks up its app's icon once
  the app becomes launchable, instead of keeping the generic symbol for the
  life of the view. The re-resolved icon is now also drawn in the same pass
  rather than waiting on an unrelated redraw (#981).
- The alert shown when a drag lands on a collapsed section's parked divider
  read "The hidden section section is collapsed"; it also had no entry in
  the string catalog, so it stayed English in localized builds.

## [2.0.0-rc.5] - 2026-08-25

Please report issues at
[github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

Planned as the last release candidate before 2.0 stable. Almost all of it comes from field logs, and the reports fall into two clusters: layout repair that damaged the arrangement it was trying to fix (#958, #863), and scans that re-probed every running application until the machine stuttered and every item answered to "Menu Bar Item" (#956).

---

### Upgrade from 2.0.0-rc.4

1. Update in place through Sparkle.
2. Move budgets now default to 250 ms, or 350 for Bento Boxes. An explicit
   `defaults write` override still takes precedence over either value.

---

### Fixed

1. Hidden-divider recovery no longer collapses the bar. Both recovery paths discarded a stale autosave position by writing the fresh-install seed through the route that bypasses the guard, so the divider landed back beside the visible chevron and the next save persisted the collapsed span. On the five-hour log attached to #958, a routine notch overflow scored one boundary mismatch, the rebuild fired, and three seconds later the visible section held nothing but Thaw's own icon.
2. Boundary repair moves items instead of dragging the divider across them. Phase 1 reached for one drag of H_ctrl whenever any managed item sat on the wrong side of it; when that drag would have crossed the entire visible section, the bar collapsed to a 33-point span and the apply still reported a clean classification afterwards. Small mismatches now walk the offending items back one drag each, and the divider drag stays reserved for the empty-side cases it was built for (#879, #958).
3. Ejected items stop bouncing between the overflow planner and the repair pass. On bars persistently over the notch budget, every apply ejected the same item and then recalled it as wrongly concealed, two synthetic drags per cycle for as long as the bar stayed over budget. That matches the "icons jumping randomly and relocating between layouts" reports. Ejected items are now exempt from the boundary tally until the budget frees up (#958).
4. Items keep their names while source-PID resolution catches up. Naming requires knowing which process created an item, and the first cache pass deliberately runs without waiting for the accessibility scan, so for its duration every item answered to the generic "Menu Bar Item" on hover and in Search. An item now falls back to the name it resolved to last time. Control Center's generic Item-N slots are refused because their key encodes hosting order rather than identity and a wrong name gets clicked; custom names still take precedence (#956).
5. Slow item owners get room to answer. The move budget started at 100 ms, but escalation averaged each raise against the standing value, so even eight attempts reached only 476 ms, and every unresponsive-owner failure was filed twice, burning through the ledger's mark threshold right away. Defaults are now 250 ms (350 for Bento Boxes), growth is adopted as computed up to a one-second ceiling, failures are filed once, and marking takes three. Fixes the cursor hijack of #687 and the misplaced relaunched items of #960.

---

### Source-PID scanning

- The negative-cache flag was cleared for every reused app on every cache cleanup, and cleanup runs whenever any process starts or exits because `NSWorkspace.runningApplications` drives it; the #956 log shows 46 cleanups in seven minutes. The flag is now a deadline that survives cleanup and backs off as consecutive empty checks accumulate. Early rungs stay inside the startup window, so an application that publishes its status item shortly after launch is still found quickly.
- Consecutive-miss counts are remembered per bundle identifier across launches and seed the first scan of a session, which measured 3.85 s in the log. Seeding decides where to look, never what was found: skipping an application can reorder work but cannot attribute an item to the wrong owner.
- A zero-area window no longer selects scan drivers. An unresolved window is what picks the driver, and one zero-area window started eight of nine scans in seven minutes with nothing else on the bar asking for one. Bounds are re-read on every request, so a window that gains area stops being skipped.
- Scan summaries now log total wall time and name any single app whose extras-bar probe exceeds 50 ms, since accessibility reads are serviced by the target process and bounded only by its unresponsive timeout.

### Save gates

- `saveSectionOrder` honours the same five-second post-move cooldown as `applySavedLayout`, except when the user's own move was the most recent one, so a Layout-editor drag cannot undo itself. In the #958 log the save landed one millisecond after the restore stood down.
- The multi-display gate counted visible items, so a relocation that stranded items in the wrong section erased its own evidence: it fired correctly with sixteen visible items and passed when four were left, which was the save that did the damage. It now reads whether the menu bar changed display since the cache cycle being compared, a signal that never looks at the items and therefore survives misclassification.

### Divider recovery

- A hidden-divider rebuild stamps a seed position only when the bar holds no managed items. Discarding the stale `NSStatusItem` still gives the divider a window on the current bar, and the follow-up apply walks it to the saved boundary (#958).
- The H_ctrl boundary move no longer anchors on Thaw's own chevron. When every profile item has been dragged to the other side, anchoring on the last remaining candidate dragged H_ctrl past it and concealed it; returning nil leaves the boundary alone and hands the work to the per-item LCS pass, which has barred Thaw's own items as anchors since #924. The two nil cases log separately (#958).
- Parked dividers are measured at their leading edge instead of their centre. A collapsed hidden divider is 5000 points wide, so its centre sat 2500 points to the right and read as on-screen on multi-display arrangements, defeating both the parked-divider drag guard (#899) and the rebuild detector; five hours of log recorded neither warning.
- Chevron relocation and always-hidden control-item ordering skip when the hidden divider fails the on-screen check, so neither drops its target into the parked zone beside a physically parked divider. Existing recovery paths already handle the states these guards refuse.
- An enabled always-hidden section whose divider stops resolving gets its status item recreated once per episode, after three authoritative cycles with no reading, and keeps its stored position rather than seeding. Provisional AX-frame correlations never advance, reset, or re-arm the streak. The #863 re-plug log showed `alwaysHidden=nil` on every cycle for 12+ hours while the whole always-hidden section drained into Visible (#863).
- The one-pixel drop-point bias now applies to every control-item divider regardless of width. Expanded dividers thousands of points wide still produced placements landing one point into the wrong section: a divider's width provides visual concealment, not hit-test slack (#923).

### Appearance & capture

- Preview batches exclude degenerate zero-width windows from the bounds union. Capture APIs dropped them from the composite while including them in the union, which dragged the geometry across the gap between displays, mismatched the widths, and discarded the whole batch. The windows behind this were Control Center-hosted slots orphaned by an earlier Thaw process: Control Center owns them, they outlive restarts, and their bundle-ID names keep them out of `ControlItemPair`'s strip list (#962, thanks @alvst).

### Dependencies & docs

- Sparkle bumped in the swift group (#971); github-actions group bumped with four updates (#972).
- README OpenSSF badges switched to live shieldcn scorecard/openssf endpoints (#920); contributor image source updated; repository notice added.
- FUNDING.yml gained Ko-fi and PayPal entries.

## [2.0.0-rc.4] - 2026-08-17

Please report issues at
[github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

This release closes the field reports against rc.3, hidden items dead
for the first minute after launch, and a cache stall with no deadline at
all, and pays down the debt that made them possible: the item manager's 11,500-line file, the hand-rolled identity
matching that drifted, and a test suite that wrote into the real settings
of whoever ran it.

---

### Highlights

- Hidden items work from launch, and the cache can no longer stall for good. On a cold start the item cache froze for a full minute on unresolved identities: every Thaw Bar tooltip read "Menu Bar Item" and every click silently did nothing until the settling deadline expired (#943). In the worse interleaving the settling task deadlocked awaiting itself, past every deadline. One report had the cache rejecting every refresh for 20+ hours, with the Visible row in Settings → Layout permanently empty (#945).
- The Thaw icon stops drifting left across restarts. The stalled early apply executed a minute late with the desired order it had narrowed at launch, when only a handful of identities had resolved. Everything that resolved during the stall was re-inserted as "unmanaged" at saved indices, which changed the chevron's planned neighbors and moved it left of the leftmost item; macOS remembers the new position, so each restart ratcheted it further (#947).
- Items stop shuffling mid-session on localized systems. Saved-order ghosts namespaced by a localized app name (`Control Centre:WiFi`, minted while a bundle ID transiently read nil) counted as "real owners" and deleted their genuine `com.apple.controlcenter` twins from the saved order on every load. The live items then planned as unmanaged and were repositioned by every apply, with the cursor contested for each synthetic drag (#949).
- Spanish onboarding restored: two strings shipped as translated-but-empty, so Spanish systems rendered a blank tour slide description and a blank New Items badge hint.
- XPC session race closed: a stale cancellation handler could tear down a healthy, newer session and race the lock every other access went through.

---

### Changed

#### XPC service

- The single-window `sourcePID` request was dead wire protocol, since the batch request replaced it in production, yet its round-trip tests were the only wire-format coverage at all. The request is gone and the tests now exercise the batch case both sides actually use.

#### Internal

- `MenuBarItemManager.swift` (11,526 lines) is now a folder of per-concern files cut along its existing MARK seams, each importing only what it uses; sonar and the SwiftLint input list follow the new paths.
- Item identity matching (tag plus effective PID), the click-target refetch chain, and live-bounds reads are single-sourced helpers instead of hand-rolled copies across the manager and the IceBar, the same drift that produced #943.
- The test process points the `Defaults` facade at a scratch suite before any test runs, so no suite can write into the real `com.stonerl.Thaw` domain of whoever runs the tests. The tour-slide test that failed on Spanish-locale machines while passing on English CI is green everywhere.
- The search panel reads `AppState` from its SwiftUI environment instead of reaching through the item manager's back-pointer, which no external caller uses anymore.

### Fixed

#### Menu bar & layout

- The settling-period early apply no longer waits for settling to end while holding the serial cache gate. The wait deadlocked the pair both ways: when the launch cache cycle owned the gate, settling's early exit needed a cache cycle the held gate rejects, so it ran the full 60 s deadline with the item cache frozen on fallback tags: generic names in Thaw Bar and Search, and every click aborted with no return destination (#943). When the settling task's own poll owned the gate, the apply awaited the very task it was running on, and the deadline check inside that blocked loop could never fire, so the gate stayed held indefinitely and every later recache was rejected (#945).
- Clicking an item whose cached tag predates source-PID resolution re-maps it onto its freshly fetched counterpart by windowID, so the click survives a stale cache snapshot instead of dying in the return-destination lookup (#943).
- Because the early apply now runs the moment it is dispatched, it plans against the bar it narrowed itself to. Executed at the deadline instead, its restriction inverted: identities that resolved during the stall were no longer provisional (which excludes them) but "unmanaged" (which re-inserts them at saved indices), and the re-insertion handed the chevron a move to the far left of the bar (#947).
- Saved-order pruning no longer counts a localized display-name namespace as a real owner, and drops such a ghost when its canonical twin exists: the Control Center entry sharing its title, Thaw's own control items by their reserved titles, or a real owner claiming the same non-generic title. A display-name entry with no twin survives, since it may be the only identity a bundle-ID-less app ever got (#949).
- The namespace fallback recovers a transiently nil bundle ID through the app's bundle URL before reaching for the window's owner name, so localized ghosts stop being minted in the first place (#949).

#### XPC service

- The session cancellation handler cleared the stored session outside the lock that guarded every other access, and a handler outliving its session could clear a newer one created after it. Storage now synchronizes internally, and invalidation is identity-guarded so only the cancelled session is dropped.

#### Localization

- The Spanish descriptions for the Hotkeys & Automation tour slide and the New Items badge hint were empty strings marked translated. A catalog sweep found exactly these two; both are filled in the register the catalog already uses.

## [2.0.0-rc.3] - 2026-08-15

Please report issues at
[github.com/thaw-app/Thaw/issues](https://github.com/thaw-app/Thaw/issues).

Almost all of this release is one reliability track through the launch/move
pipeline, driven by field logs from rc.2.1: cold-start restore, move planning,
control-item pairing, and the persist gates that decide whether any of it
reaches disk. Each storm fix exposed the next failure mode in the same chain,
so they land together.

---

### Highlights

- Launch restore actually runs: the saved layout is applied at cold start instead of losing to a move cooldown that launch itself had stamped ~0.4 s earlier (#881, #900).
- Storms are bounded: a failed or parked-divider move can no longer hijack the cursor indefinitely or write a half-finished order into `savedSectionOrder`.
- Control-item pairing repaired: Thaw's visible chevron is no longer mistaken for the hidden divider, the mispair behind hidden sections reading zero width (#923, #924, #927).
- Memory leak closed: recache backoff stops the CA fence port growth reported at 47 GiB on macOS 26 (#933).
- Field repair: `Thaw --reset-layout` clears persisted order and re-seeds dividers without starting the app.

---

### New

#### Settings, profiles & onboarding

- Independent shape and border settings for the menu bar overlay and Thaw Bar (#248, thanks @kn666).
- Per-display option to route only the always-hidden section to Thaw Bar (#751, thanks @MashnoorKek).
- Optional Advanced toggle moves the pointer onto a revealed search result, off by default (#769, thanks @brucemakes012).
- New CLI: `Thaw --reset-layout` clears persisted order, pinning, and relocation bookkeeping and re-seeds divider positions without starting the app. It and the settings reset both clear the stale-identifier ledger.

### Changed

#### Cold start and settling

- Launch restore bypasses the saved-layout and move cooldowns that launch itself stamped. `applySavedLayout` had been rejected on every launch by the cooldown its own chain created when it moved our control item (#881).
- Early apply moves identities whose `sourcePID` has already resolved rather than waiting out the full resolution pass, which runs ~8 s on a dense bar while Control Center is slow to answer. The match is exact on `uniqueIdentifier`, so an unresolved sibling cannot be moved by mistake.
- The Thaw icon relocates immediately when macOS parks it left of the hidden divider, instead of leaving the menu bar without a Thaw icon for the whole settling period.

#### Move planning and storm bounds

- The full-sort planner that rearranged the entire bar is gone. Bulk apply keeps the per-item and control-item paths (#885).
- Move success is verified by adjacency in a single snapshot instead of exact `CGFloat` coordinate equality against a target that reflows mid-drag. Stale destinations abort rather than burn retries.
- Automatic re-applies are capped: one retry after an unfinished batch, then a 60 s cooldown, and a batch abandons after three consecutive failures. Notch-overflow ejections now go through the failure ledger (#900).
- An automatic bulk apply waits for a 300 ms lull in input before issuing its sequence, capped at 2 s so the batch still runs. A batch holds the cursor for its whole length, so one dispatched the instant a late arrival is noticed used to take the pointer mid-interaction and then contest it move by move (#899, #723).
- Synthetic move events address the window's owner instead of the app that owns the item. On macOS 26 Control Center hosts every status item window, so those are different processes; addressing the host is what lets a slot with an unresolved owner move at all, and it clears move failures that were timing out against a process that did not own the drag (#900, #923, #924).
- Parked off-screen items are excluded from the `H_ctrl` drag anchor, and a parked divider skips the boundary move and records ledger backoff (#899).
- Diagnostics log a section-order digest instead of counts alone.

#### Control items and identity

- Divider seeding and restore write through the section-divider guard, and hide or removal restores divider positions too (#890).
- AX-correlated identity can promote an unresolved Control Center placeholder, so layout-editor moves and saved order use the owning app's identifier (#905).
- Silent move refusals log the stage, gate, and owner instead of a bare `cannotComplete` (#905).

#### Persist gates

- The always-hidden display-spread gate ignores parked items. It had been skipping `saveSectionOrder` on every cache cycle on multi-display setups, 1088 skips and zero writes in one day of field logs, which left always-hidden items looking new and let quitting any app drag them back to Visible (#930, thanks @nightah).

#### Settings, profiles & onboarding

- Profile list rows preview the saved layout next to the key behaviour settings (#887).
- "Update All" marks a profile active when its capture matches the running state (#904).
- Applying a profile uses that profile's spacing offset instead of a stale `0` (#903).
- Profiles prune Control-Center-hosted empty-title identifiers that can never match a live item.
- The layout editor names the display it is showing (#886).
- Advanced settings reset clears every persisted boolean, not just some of them (#910, thanks @YuriNachos). The two toggles added later in this cycle, "Arrange menu bar items" and "Move the pointer to revealed items", are covered too; leaving automatic arrangement off and then resetting to defaults used to keep it off with nothing on screen to explain why layouts stopped restoring.
- `leftAligned` and `rightAligned` accepted as valid `iceBarLocation` values (#911, thanks @YuriNachos).
- Settings search weights un-inverted: title now outranks keywords (#918, thanks @YuriNachos).
- Icon refresh rate normalized onto one grid shared by the slider, URI handler, live capture floor, and Defaults: off, or `1/n` seconds for integer `n` in 1…30 (#929, thanks @camguillory).
- Relaunches after a revoked permission show the onboarding permissions flow rather than the pre-redesign `PermissionsView`.

#### Appearance, capture & IceBar

- ScreenCaptureKit picks the display with the largest intersection and rejects zero-area ones, and refreshes shareable content when cached topology leaves a window looking orphaned (#794, thanks @bpresles).
- IceBar color sampling survives a horizontal bar that overflows to full screen width; the inset-frame math falls back to panel center instead of dividing by zero (#915, thanks @YuriNachos).
- `IceGradient.averageColor` returns `nil` on an all-nil sample count instead of averaging by zero (#914, thanks @YuriNachos).

#### Platform & engineering

- `swift-subprocess` 1.0.0 adopted; the env trampoline is gone.
- `AlphaChannelView` centralizes alpha-channel access and transparency scanning, so bounds validation happens in one place instead of in each `isTransparent` implementation.
- `LayoutSolver` base-ID extraction deduplicated; three inline copies and a dead helper became one (#906, thanks @YuriNachos).
- Statement coverage raised toward 90% by splitting untestable live AppKit / WindowServer paths out of `ProfileManager` and `DisplaySettingsManager` and covering the decision logic that remains (#916).
- New suites around the storm bounds: layout storm replay, move timeout, section-order digest, control-item seeding and recovery, stale destination, unfinished batch, early-apply restriction, parked divider, section geometry, placeholder alias, Thaw Bar routing.

#### Release, CI & docs

- Workflows migrated to Blacksmith runners (#901), then narrowed to the release workflows.
- CodeQL runs on GitHub-hosted macOS 26.
- Issue triage keeps regressions open instead of closing P0 reports (#882, thanks @jamesyc), and no longer trips its own threat detection.
- Agentic workflows upgraded to v0.85.4; native GitHub issue taxonomy adopted (#867).
- OpenSSF Best Practices badge moved from Silver to Gold; README badges and links reworked.
- github-actions dependency group bumped (#926).

### Fixed

#### Move planning and storm bounds

- Failed move attempts no longer starve the operation timeout budget.
- An unfinished bulk apply no longer writes its partial order into `savedSectionOrder`.
- Bulk apply restores membership in the hidden and always-hidden sections but no longer reorders *within* them. Each of those moves costs a cursor hijack and a synthesised drag to land an item thousands of points off-screen, where Thaw Bar renders from the cache anyway. Dropping them is most of what shortens long batches on the bars where length hurts.
- Late-arrival detection ignores unresolved identities, so a `sourcePID` flap no longer reads as a bar full of new items.
- Display-sized overlay windows (Droppy's drag catcher, for one) are no longer treated as an open menu.

#### Control items and identity

- Control-item pairing no longer selects Thaw's visible chevron as the hidden divider. The mispair made the hidden section read zero width, so every item landed visible after a restart (#927), hidden icons left of the notch had no region to render into (#924), and layout-editor drags had no divider to verify against (#923).
- `preflightSetup` no longer re-stamps the hidden divider to `1` on every launch and status-item recreation. That second write had been draining `savedSectionOrder` across launches, 64/46/12 down to 42/52/12 in two clean starts (#895).
- Source PID resolution no longer skips Thaw's own disabled dividers, which is the normal state of a collapsed section (#899).
- Owner-titled degraded readings (`bundleId:bundleId`) count as a failed observation rather than a new bar, so they stop minting a second identifier set (#881, #927).
- Stale saved identifiers stop matching once the bar retires them, and foreign items are no longer namespaced under `com.stonerl.Thaw:`.
- Source PIDs are re-asked when the first scan after login leaves items provisional, and a dead cached PID no longer wins over live resolution.

#### Persist gates

- An emptied hidden section (everything dragged into Visible) no longer latches `hiddenSectionHasRoom` permanently read-only. A genuine collapse still refuses; parked off-display items are what tell the two apart (#868).
- Temporarily shown items no longer register as layout drift, so opening a hidden item's menu stops dispatching a bulk apply that dumps the hidden section (#907).
- LyricsX-style lyric titles collapse to a stable identity, so a song change stops minting new items (#815, thanks @yoodu).
- Saved-layout entries that can never match a live item again are pruned.

#### Settings, profiles & onboarding

- Sections holding nothing but the new-items badge accept drops again (#897, thanks @alvst).
- Auto-rehide `focusedApp` and timed strategy guards restored after a merge dropped them.

#### Appearance, capture & IceBar

- Screen recording no longer pushes notch overflow into a `cannotComplete` ejection loop that holds the cursor (#935, thanks @Zophiekat).

#### Performance & memory

- Change-detector recaches back off while control-item lookups keep failing, exponential and capped at 60 s. Each rebuild was leaking a CA fence Mach port on macOS 26; bounding the retry cadence stops the 47 GiB owned-unmapped growth reported against rc.2.1 (#933, thanks @slatlasdev). This bounds the storm, it does not patch AppKit's `NSSceneStatusItem`.
- No-op status-item rewrites on state reassignment dropped, same leak class.

### Contributors

Thanks to everyone who reported, diagnosed, or landed fixes in this RC:

@aliaskar-rockeater · @alvst · @bpresles · @brucemakes012 · @camguillory · @Daventure91 · @howardhey · @jamesyc · @Jizzy015 · @kn666 · @lathe-agent-oa · @lucifercraig12345-create · @MashnoorKek · @nightah · @nk-tedo-001 · @slatlasdev · @stu-carter · @VailElla · @warmup72 · @yoodu · @YuriNachos · @Zophiekat

---

### Notable issue closures

| Area | Issues |
|------|--------|
| Cold start / launch restore | #881, #900 |
| Move planning / storms | #885, #899, #930 |
| Control items / identity | #890, #895, #905, #923, #924, #927 |
| Persist gates / hidden section | #815, #868, #907 |
| Profiles | #887, #903, #904 |
| Settings / layout editor | #886, #897, #910, #911, #918, #929 |
| Appearance / capture / IceBar | #794, #914, #915, #935 |
| Memory | #933 |
| Feature requests | #248, #751, #769 |
| Ops / CI | #867, #882 |
| Closed without code in this release (duplicate, not planned, user-resolved, or already fixed) | #800, #891, #893, #902, #908, #931 |

Merged PRs behind the above: #889, #892, #897, #901, #906, #910, #911, #914, #915, #916, #918, #926, #928, #929, #930.

---

### Known issues

- Control Center source PID resolution is still slow on dense bars (~8 s). Early apply only moves identities that have already resolved.
- The first-press warm-up nudge after a move-drag remains open.
- #788, #634, and #791 need a field pass. The emptied-section and parked-divider work helps some #868 collapse cases, but the docked / notched / secondary-display combination still wants verification.
- #898 and #939 were reviewed against this branch and left open; the evidence does not yet point at a code path here.

---

### Upgrade notes

1. **From 2.0.0-rc.2.1:** in-place Sparkle update. If the bar is already scrambled, run `/Applications/Thaw.app/Contents/MacOS/Thaw --reset-layout` once before launching.
2. **AX click delivery** is now on by default and no longer shown in Advanced. It ran behind an experimental flag without failure reports and still falls back to a synthetic click on any error. Anyone who set `UseAXClickDelivery` explicitly keeps their choice, and with the toggle gone from Settings, a tester who switched it off during the RC stays off. `defaults delete com.stonerl.Thaw UseAXClickDelivery` restores the new default.
3. **The reliability gates ship on.** `postMoveEventsToWindowOwner` (on), `bulkApplyIdleThresholdMs` (300 ms), and `enforceConcealedSectionOrder` (off, trading invisible ordering moves for shorter batches) now default to the configuration the test build handed to reporters, rather than the conservative values they were developed behind. They remain hidden diagnostic flags, so `defaults write com.stonerl.Thaw <key> …` still overrides any of them. Note that an override set during RC testing survives the update and wins over the new default; `defaults delete com.stonerl.Thaw <key>` returns that machine to shipping behaviour.
4. **Icon refresh rate** is normalized to off or `1/n` seconds for integer `n` in 1…30. Values off that grid are snapped on read, so a custom URI or defaults value may shift slightly.
5. **Legacy Ice / V1 appearance:** still converted on import.
6. **Update feed:** unchanged. New installs use `thaw-app/updates`; the legacy stonerl feed keeps receiving the mirrored appcast. macOS 27 remains on the alpha channel, which requires beta updates to be enabled.

## [2.0.0-rc.2.1] - 2026-08-05

### Hotfix

- Hidden divider boundary and layout-editor drags: repair the visible/hidden boundary when `H_ctrl` drifts before the per-item reorder pass, so `applyProfileLayout` no longer reports "all items already in correct positions" while the whole hidden section sits misplaced. Drops into an empty hidden section that only contains the new-items badge no longer snap back, and persistent status-level windows (shelf/HUD) no longer defer every move, though deferral still applies while the pointer is inside a long-open menu (#880, fixes #879).

---

This RC is a large reliability and platform update: menu bar identity/ordering, layout persistence, notch overflow, settings UI, Swift 6.2 / concurrency, and Sparkle update hosting.

---

### Highlights

- Menu bar reliability overhaul: safer saved-layout apply/persist, stronger item identity matching, and fewer false “reorder storms,” especially with Control Center items, dynamic titles, and multi-display setups.
- Settings & onboarding refresh: redesigned settings UI, glass tour onboarding, stronger AX identity / click paths.
- Swift 6.2 + approachable concurrency: MainActor default isolation on the app target, AXSwift6, EventTap synchronization, and cleanup of pre–Swift 6 GCD/Timer patterns.
- Update distribution: Sparkle ZIP/deltas/appcast publish to `thaw-app/updates`, with a mirror for legacy `stonerl` Pages installs.

---

### New

#### Identity, ordering, and clicks

- Optional AX click delivery (`useAXClickDelivery`, default off) with synthetic-click fallback.

### Changed

#### Identity, ordering, and clicks

- Deterministic visual ordering with stable identifier tie-breaks (no more shuffle when `minX` ties).
- Volatile metric titles (e.g. `CPU 12%` → `CPU 43%`) canonicalized so saved layouts and failure ledgers keep matching; prune stale title-variant saved entries that fueled reorder storms (#842, thanks @danielhopkins).
- Failure ledger stamped with build version so marks clear on update; avoid exclusivity violation when persisting the ledger (thanks @VailElla).
- Click reaction verification: success only if the owner shows a real UI reaction, not just event delivery.
- Report control items the menu bar accepts but does not render (notch occlusion), with consecutive-sample confirmation (#570).
- Unresponsive owner / window-mismatch error types for clearer click failure handling.

#### Saved layout & persistence

- Do not move items on untrustworthy observations (#849).
- Block `saveSectionOrder` while layout divergence is still pending.
- Do not persist collapsed hidden sections (#795).
- Do not persist layouts with an unresolved always-hidden divider (#849).
- Do not persist notch-overflow ejections as user intent (#790 / #796, thanks @lathe-agent-oa).
- Skip bulk apply while source PIDs are unresolved (#784 / #785, thanks @lathe-agent-oa).
- Refuse saved-layout bulk apply while the hidden-section dividers are collapsed / zero-width, the same `hiddenSectionHasRoom` gate the save path already uses, so a collapsed reading cannot drag the whole hidden section and then get persisted (#868 / #876, thanks @TheBenMeadows).
- Revalidate hidden-section geometry before the move batch runs so apply does not proceed on a stale collapsed reading (#876).
- Prefer exact saved identifiers; avoid ambiguous multi-instance divergence matches (#714 / #716, thanks @t4sh).
- Defer apply/persist on unsettled or cross-display geometry; clear stuck profile flags (#702, #717, #743).
- Ignore unresolved Control Center placeholders (#810, thanks @VailElla).
- Resolve parked items titled with their bundle ID (e.g. Little Snitch) (#709, #795 / #797, thanks @lathe-agent-oa).
- Delete profile manifest entries even when the file is already missing.
- Negative-cache TTL for source PID lookups uses per-window backoff instead of a flat 60s (#856, thanks @lathe-agent-oa).

#### Notch overflow

- Only run overflow on the main display; fail closed if active menu bar display is unknown (#808 / #809, thanks @lathe-agent-oa).
- Keep the visible control item in place during overflow (#742).
- Keep overflow running outside profile applies.

#### Moves, rehide, and multi-instance

- Defer item moves while a menu bar item menu is tracking.
- Require stable divergence; suppress bulk cursor warps (#705, #723, #736, #750).
- Keep menu bar move events out of screen corners, which stops Hot Corner / Show Desktop false triggers (#625, #766 / #774, thanks @ZeterMordio).
- Recover blocked items before alerting on hidden-section drags (#744).
- Recover control items after lookup failure.
- Bail instead of trapping on inverted control-item order.
- Keep timed rehide armable after deferred rehide; anchor rehide to a neighbor in the item’s own section so temporarily shown items are not rehidden into Visible (#859 / #860, thanks @andredlng).
- Prevent duplicate Thaw instances from competing (#821, thanks @alvst).
- Each layout-reset waiter gets its own cache continuation.
- Configurable pre-move input-pause threshold (#756, thanks @subway-jack).
- Fall back to Thaw Bar when hiding app menus under fullscreen (#740 / #741, thanks @auspic7).
- Defer/stabilize moves that previously relocated system modules mid-interaction (e.g. AudioVideoModule / WeType, #746) and reduced cursor teleport / dance storms (#718, #723, #750).

#### Settings, profiles & onboarding

- Settings UI redesign: native grouped forms, relocated options, refreshed Ice UI primitives, sidebar search.
- Glass tour onboarding in first-launch and settings.
- Ice V1 appearance data converted at import time.
- Cleared hotkey bindings removed instead of persisting JSON `null`.
- Authorization retry allowed after denial (#780 / #781, thanks @VailElla).
- Full onboarding button hit targets (#724, thanks @eli-yip).
- IceBar naming leftover on an Advanced setting corrected (#829).
- Settings About/repository URL updated (thanks @cbguder).
- Hidden debug flags moved into the Defaults registry.
- Unreachable Ice-era migrations removed.
- Layout reset target picker with legacy section moves.

#### Appearance, capture & IceBar

- Capture bounds validated before WindowServer handoff (#759 / #813).
- Individual captures use the captured scale (layout icon sizing, #703).
- SCStream pinned to 32BGRA; shareable-content fetches coalesced.
- Image cache: LRU/concurrency overhaul, lossless disk keys, rate-limited on-screen capture, stale display ID fallback (#749, thanks @hxu).
- Memory: detach cropped glyphs, lower icon refresh, stop background captures (#680).
- Tooltips stay above Thaw Bar / IceBar grid (#760 / #782, thanks @VailElla) with watchdog placement (#734).
- Virtual display resolver removed (brief resolution / screen-shrink side effects, #708).

#### Accessibility, hooks & events

- Bounded AX messaging timeouts in the item service and event path (#767).
- Consolidated item failure ledgers; quieter expected `procNotFound`.
- Mouse-moved handling throttled by time, not event count.
- Shared/adaptive Mission Control detection (#777).
- EventTap shared runtime state synchronized.

#### Performance

- Rate-limited on-screen image capture path.
- Memoized per-row item search work.
- Shared Mission Control detection.
- Time-based mouse-moved throttle.

#### Platform & engineering

- Swift 6.2 packaging alignment.
- MainActor default isolation on the app target.
- `@Observable` migration for ObservableObject surfaces.
- `SourcePIDCache` converted to an actor.
- Hooks/spacing via `swift-subprocess` (0.5).
- `swift-algorithms` adopted; package-underuse cleanup.
- Virtual display resolver removed.
- `SettingsURIParser` extracted; fuzz + contract tests.
- Broader unit coverage (settings, HID, replay, layout gates, URI, search, Swift Testing migration).
- Sonar excludes Icon Composer bundles (thanks @VailElla).

#### Release, CI & docs

- Sparkle payloads published to **`thaw-app/updates`** (#840); DMGs remain on GitHub Releases.
- Appcast mirrored to legacy **stonerl Pages** (#843).
- Org CI / brand-assets adoption; Sparkle no longer auto-publishes on every tag push.
- OpenSSF / Scorecard / CodeQL / SLSA provenance / OSV SCA hardening; Sonar coverage path fix.
- README restyle/restructure; `RELEASES.md`, verifying releases, governance/security docs; contribution/install docs (thanks @t4sh); URI scheme docs (thanks @davidnichols-ops).
- Crowdin / localization syncs (#694, #804–#807).

### Fixed

#### Identity, ordering, and clicks

- Stop provisional identities from scrambling saved layout (#863).
- AX identity catalog + ControlItemPair frame fallback (fixes silent hidden-section death when control items could not be identified, #754).

#### Saved layout & persistence

- Restore unresolved-`sourcePID` gate in `applySavedLayout`.
- Restore legacy profile layout snapshots (#778 / #779, thanks @ShiroKSH).

#### Notch overflow

- Avoid redundant full-sort replays (#822, thanks @alvst).

#### Moves, rehide, and multi-instance

- Stop bulk-apply pointer hijack; release on user input.
- Avoid repeated source PID cache scans (#820, thanks @alvst).

#### Settings, profiles & onboarding

- Unconfigured displays fall back to **global configuration** instead of hardcoded defaults (fixes spacing resets on Space/display changes).

#### Appearance, capture & IceBar

- Tint no longer covers menu bar items; tint renders above the menu bar under Reduce Transparency (#844, #700).
- Cursor restore after profile apply uses CoreGraphics space (fixes multi-monitor warp).

#### Accessibility, hooks & events

- Hook timeouts bounded with process-group teardown; teardown restored after Subprocess 0.5 upgrade.
- Clicking items in Thaw Bar no longer spikes CPU via runaway work (#757).

### Contributors

Thanks to everyone who landed fixes in this RC:

@alvst · @andredlng · @auspic7 · @cbguder · @danielhopkins · @davidnichols-ops · @eli-yip · @hxu · @lathe-agent-oa · @ShiroKSH · @subway-jack · @t4sh · @TheBenMeadows · @VailElla · @ZeterMordio

---

### Notable issue closures

| Area | Issues |
|------|--------|
| Layout / identity / persist | #702, #705, #709, #714, #717, #718, #776, #778, #783, #784, #789, #790, #795, #826, #828, #849, #863, #868 |
| Notch / overflow | #570, #808 |
| Moves / cursor / Hot Corners | #625, #723, #736, #744, #746, #750, #766 |
| Control items / hidden section | #740, #754, #859 |
| Appearance / capture / memory | #680, #700, #703, #708, #734, #759, #760, #844 |
| Search / AX / Mission Control | #767, #777, #757 |
| Settings / permissions / UX | #701, #724, #780, #829 |
| Releases | #840, #843 |
| Closed as duplicate | #727 |
| Closed without code change (stale / upstream / not planned / user-resolved) | #571, #610, #649, #664, #707, #720, #721, #722, #726, #851, #852 |

Related merged fix PRs called out above include #716, #741, #749, #756, #774, #779, #781, #782, #785, #796, #797, #809, #810, #813, #820, #821, #822, #838, #842, #856, #860, #862, #876. Reliability stack landed via #811 → revert #857 → re-land #858.

---

### Upgrade notes

1. **From 2.0.0-rc.2:** in-place Sparkle update; hotfix only, no behaviour changes beyond the fix above.
2. **From 2.0.0-rc.1:** in-place Sparkle update; failure-ledger marks clear on build change.
3. **Legacy Ice / V1 appearance:** converted on import.
4. **Update feed:** new installs use `thaw-app/updates`; existing stonerl feed users keep updating via the mirrored appcast.
5. **Experimental:** Advanced → AX click delivery remains off by default.

## [2.0.0-rc.2] - 2026-08-04

This RC is a large reliability and platform update: menu bar identity/ordering, layout persistence, notch overflow, settings UI, Swift 6.2 / concurrency, and Sparkle update hosting.

---

### Highlights

- **Menu bar reliability overhaul** — safer saved-layout apply/persist, stronger item identity matching, and fewer false “reorder storms,” especially with Control Center items, dynamic titles, and multi-display setups.
- **Settings & onboarding refresh** — redesigned settings UI, glass tour onboarding, stronger AX identity / click paths.
- **Swift 6.2 + approachable concurrency** — MainActor default isolation on the app target, AXSwift6, EventTap synchronization, and cleanup of pre–Swift 6 GCD/Timer patterns.
- **Update distribution** — Sparkle ZIP/deltas/appcast publish to `thaw-app/updates`, with a mirror for legacy `stonerl` Pages installs.

---

### New

#### Identity, ordering, and clicks

- Optional AX click delivery (`useAXClickDelivery`, default off) with synthetic-click fallback.

### Changed

#### Identity, ordering, and clicks

- Deterministic visual ordering with stable identifier tie-breaks (no more shuffle when `minX` ties).
- Volatile metric titles (e.g. `CPU 12%` → `CPU 43%`) canonicalized so saved layouts and failure ledgers keep matching; prune stale title-variant saved entries that fueled reorder storms (#842, thanks @danielhopkins).
- Failure ledger stamped with build version so marks clear on update; avoid exclusivity violation when persisting the ledger (thanks @VailElla).
- Click reaction verification: success only if the owner shows a real UI reaction, not just event delivery.
- Report control items the menu bar accepts but does not render (notch occlusion), with consecutive-sample confirmation (#570).
- Unresponsive owner / window-mismatch error types for clearer click failure handling.

#### Saved layout & persistence

- Do not move items on untrustworthy observations (#849).
- Block `saveSectionOrder` while layout divergence is still pending.
- Do not persist collapsed hidden sections (#795).
- Do not persist layouts with an unresolved always-hidden divider (#849).
- Do not persist notch-overflow ejections as user intent (#790 / #796, thanks @lathe-agent-oa).
- Skip bulk apply while source PIDs are unresolved (#784 / #785, thanks @lathe-agent-oa).
- Refuse saved-layout bulk apply while the hidden-section dividers are collapsed / zero-width — same `hiddenSectionHasRoom` gate the save path already uses — so a collapsed reading cannot drag the whole hidden section and then get persisted (#868 / #876, thanks @TheBenMeadows).
- Revalidate hidden-section geometry before the move batch runs so apply does not proceed on a stale collapsed reading (#876).
- Prefer exact saved identifiers; avoid ambiguous multi-instance divergence matches (#714 / #716, thanks @t4sh).
- Defer apply/persist on unsettled or cross-display geometry; clear stuck profile flags (#702, #717, #743).
- Ignore unresolved Control Center placeholders (#810, thanks @VailElla).
- Resolve parked items titled with their bundle ID (e.g. Little Snitch) (#709, #795 / #797, thanks @lathe-agent-oa).
- Delete profile manifest entries even when the file is already missing.
- Negative-cache TTL for source PID lookups uses per-window backoff instead of a flat 60s (#856, thanks @lathe-agent-oa).

#### Notch overflow

- Only run overflow on the main display; fail closed if active menu bar display is unknown (#808 / #809, thanks @lathe-agent-oa).
- Keep the visible control item in place during overflow (#742).
- Keep overflow running outside profile applies.

#### Moves, rehide, and multi-instance

- Defer item moves while a menu bar item menu is tracking.
- Require stable divergence; suppress bulk cursor warps (#705, #723, #736, #750).
- Keep menu bar move events out of screen corners — stops Hot Corner / Show Desktop false triggers (#625, #766 / #774, thanks @ZeterMordio).
- Recover blocked items before alerting on hidden-section drags (#744).
- Recover control items after lookup failure.
- Bail instead of trapping on inverted control-item order.
- Keep timed rehide armable after deferred rehide; anchor rehide to a neighbor in the item’s own section so temporarily shown items are not rehidden into Visible (#859 / #860, thanks @andredlng).
- Prevent duplicate Thaw instances from competing (#821, thanks @alvst).
- Each layout-reset waiter gets its own cache continuation.
- Configurable pre-move input-pause threshold (#756, thanks @subway-jack).
- Fall back to Thaw Bar when hiding app menus under fullscreen (#740 / #741, thanks @auspic7).
- Defer/stabilize moves that previously relocated system modules mid-interaction (e.g. AudioVideoModule / WeType, #746) and reduced cursor teleport / dance storms (#718, #723, #750).

#### Settings, profiles & onboarding

- **Settings UI redesign** (native grouped forms, relocated options, refreshed Ice UI primitives, sidebar search).
- **Glass tour** onboarding in first-launch and settings.
- Ice V1 appearance data converted at import time.
- Cleared hotkey bindings removed instead of persisting JSON `null`.
- Authorization retry allowed after denial (#780 / #781, thanks @VailElla).
- Full onboarding button hit targets (#724, thanks @eli-yip).
- IceBar naming leftover on an Advanced setting corrected (#829).
- Settings About/repository URL updated (thanks @cbguder).
- Hidden debug flags moved into the Defaults registry.
- Unreachable Ice-era migrations removed.
- Layout reset target picker with legacy section moves.

#### Appearance, capture & IceBar

- Capture bounds validated before WindowServer handoff (#759 / #813).
- Individual captures use the captured scale (layout icon sizing, #703).
- SCStream pinned to 32BGRA; shareable-content fetches coalesced.
- Image cache: LRU/concurrency overhaul, lossless disk keys, rate-limited on-screen capture, stale display ID fallback (#749, thanks @hxu).
- Memory: detach cropped glyphs, lower icon refresh, stop background captures (#680).
- Tooltips stay above Thaw Bar / IceBar grid (#760 / #782, thanks @VailElla) with watchdog placement (#734).
- Virtual display resolver removed (brief resolution / screen-shrink side effects, #708).

#### Accessibility, hooks & events

- Bounded AX messaging timeouts in the item service and event path (#767).
- Consolidated item failure ledgers; quieter expected `procNotFound`.
- Mouse-moved handling throttled by time, not event count.
- Shared/adaptive Mission Control detection (#777).
- EventTap shared runtime state synchronized.

#### Performance

- Rate-limited on-screen image capture path.
- Memoized per-row item search work.
- Shared Mission Control detection.
- Time-based mouse-moved throttle.

#### Platform & engineering

- **Swift 6.2** packaging alignment.
- MainActor default isolation on the app target.
- `@Observable` migration for ObservableObject surfaces.
- `SourcePIDCache` converted to an actor.
- Hooks/spacing via `swift-subprocess` (0.5).
- `swift-algorithms` adopted; package-underuse cleanup.
- Virtual display resolver removed.
- `SettingsURIParser` extracted; fuzz + contract tests.
- Broader unit coverage (settings, HID, replay, layout gates, URI, search, Swift Testing migration).
- Sonar excludes Icon Composer bundles (thanks @VailElla).

#### Release, CI & docs

- Sparkle payloads published to **`thaw-app/updates`** (#840); DMGs remain on GitHub Releases.
- Appcast mirrored to legacy **stonerl Pages** (#843).
- Org CI / brand-assets adoption; Sparkle no longer auto-publishes on every tag push.
- OpenSSF / Scorecard / CodeQL / SLSA provenance / OSV SCA hardening; Sonar coverage path fix.
- README restyle/restructure; `RELEASES.md`, verifying releases, governance/security docs; contribution/install docs (thanks @t4sh); URI scheme docs (thanks @davidnichols-ops).
- Crowdin / localization syncs (#694, #804–#807).

### Fixed

#### Identity, ordering, and clicks

- Stop provisional identities from scrambling saved layout (#863).
- AX identity catalog + ControlItemPair frame fallback (fixes silent hidden-section death when control items could not be identified, #754).

#### Saved layout & persistence

- Restore unresolved-`sourcePID` gate in `applySavedLayout`.
- Restore legacy profile layout snapshots (#778 / #779, thanks @ShiroKSH).

#### Notch overflow

- Avoid redundant full-sort replays (#822, thanks @alvst).

#### Moves, rehide, and multi-instance

- Stop bulk-apply pointer hijack; release on user input.
- Avoid repeated source PID cache scans (#820, thanks @alvst).

#### Settings, profiles & onboarding

- Unconfigured displays fall back to **global configuration** instead of hardcoded defaults (fixes spacing resets on Space/display changes).

#### Appearance, capture & IceBar

- Tint no longer covers menu bar items; tint renders above the menu bar under Reduce Transparency (#844, #700).
- Cursor restore after profile apply uses CoreGraphics space (fixes multi-monitor warp).

#### Accessibility, hooks & events

- Hook timeouts bounded with process-group teardown; teardown restored after Subprocess 0.5 upgrade.
- Clicking items in Thaw Bar no longer spikes CPU via runaway work (#757).

### Contributors

Thanks to everyone who landed fixes in this RC:

@alvst · @andredlng · @auspic7 · @cbguder · @danielhopkins · @davidnichols-ops · @eli-yip · @hxu · @lathe-agent-oa · @ShiroKSH · @subway-jack · @t4sh · @TheBenMeadows · @VailElla · @ZeterMordio

---

### Notable issue closures

| Area | Issues |
|------|--------|
| Layout / identity / persist | #702, #705, #709, #714, #717, #718, #776, #778, #783, #784, #789, #790, #795, #826, #828, #849, #863, #868 |
| Notch / overflow | #570, #808 |
| Moves / cursor / Hot Corners | #625, #723, #736, #744, #746, #750, #766 |
| Control items / hidden section | #740, #754, #859 |
| Appearance / capture / memory | #680, #700, #703, #708, #734, #759, #760, #844 |
| Search / AX / Mission Control | #767, #777, #757 |
| Settings / permissions / UX | #701, #724, #780, #829 |
| Releases | #840, #843 |
| Closed as duplicate | #727 |
| Closed without code change (stale / upstream / not planned / user-resolved) | #571, #610, #649, #664, #707, #720, #721, #722, #726, #851, #852 |

Related merged fix PRs called out above include #716, #741, #749, #756, #774, #779, #781, #782, #785, #796, #797, #809, #810, #813, #820, #821, #822, #838, #842, #856, #860, #862, #876. Reliability stack landed via #811 → revert #857 → re-land #858.

---

### Upgrade notes

1. **From 2.0.0-rc.1:** in-place Sparkle update; failure-ledger marks clear on build change.
2. **Legacy Ice / V1 appearance:** converted on import.
3. **Update feed:** new installs use `thaw-app/updates`; existing stonerl feed users keep updating via the mirrored appcast.
4. **Experimental:** Advanced → AX click delivery remains off by default.

## [macos-27-preview.5] - 2026-07-25

Experimental build for **macOS 27 (Golden Gate)** — not on the Sparkle update channel.

| | |
|---|---|
| Commit | [`528b950`](https://github.com/stonerl/Thaw/commit/528b9503b051cc1ccccae766014e64404670088b) |
| Branch | `feat/macos-27-experimental` |
| Build | [Build DMG #29982043048](https://github.com/stonerl/Thaw/actions/runs/29982043048) |
| Artifact | [Thaw-dmg](https://github.com/stonerl/Thaw/actions/runs/29982043048/artifacts/8553636866) |
| Announced | [#687 comment](https://github.com/stonerl/Thaw/issues/687#issuecomment-5055005624) |
| Feedback | [Discussion #737](https://github.com/stonerl/Thaw/discussions/737) · Tracking [#687](https://github.com/stonerl/Thaw/issues/687) |

**Out of update channel** — install manually; Sparkle / `appcast.xml` were not updated.

> Active development preview. Issues with Focus and multiple items from the same app should be improved versus earlier builds. Items from the same app still cannot be separated independently.

---

### Changed

#### macOS 27 menu bar reliability

- Dampen menu bar churn from recache / visible-control restore
- Prune orphaned control-item position keys on startup
- Capture Thaw’s own icon from the display strip
- Preserve Focus and Now Playing assignments
- Preserve section order during reveal; stop reveal-time position rewrites that blocked rehide clicks
- Keep refresh signatures stable when concealed items leave the cache
- Show real names for item tooltips
- Group same-bundle items and exclude strip overlays

#### Ice Bar / capture

- Hide stale app-icon fallbacks
- Coalesce shareable-content fetches
- Icon fallback path; retire stale capture paths
- Refine layout icon previews and adaptive icon presentation

#### Memory / concurrency

- Detach cropped glyph images before caching
- Lower default icon refresh rate (10 fps → 4 fps)
- Synchronize shared runtime state

#### Settings / UI

- Tools safety disclaimer
- Reduce-motion-gated animations (Ice Bar, badge, tour)
- Settings / Layout Bar cleanup and glass vocabulary unification
- Profile delete confirmation alert hoisted to pane root
- Localization: plural rules, punctuation, locale-safe timing labels

#### Tooling

- CI on Xcode 27 runners

### Fixed

#### macOS 27 menu bar reliability

- Stop Visible-section snap-back and Layout chevron glyph glitches

#### Ice Bar / capture

- Avoid native overflow arrow captures

#### Settings / UI

- Automation URI warning icon fix

### Notes
- Still experimental — expect edge cases on Public Betas; please report in [#737](https://github.com/stonerl/Thaw/discussions/737).
- App marketing version in the binary may still read `2.0.0-rc.1 (47)`; the Git tag is the preview identifier.

## [macos-27-preview.4] - 2026-07-25

Experimental build for **macOS 27 (Golden Gate)** — not on the Sparkle update channel.

| | |
|---|---|
| Commit | [`88bc31474b7d`](https://github.com/stonerl/Thaw/commit/88bc31474b7d542f825f4e7ab01d52b87218aa06) |
| Branch | `feat/macos-27-experimental` |
| Build | [Build DMG #28663219830](https://github.com/stonerl/Thaw/actions/runs/28663219830) |
| Artifact | [Thaw-dmg](https://github.com/stonerl/Thaw/actions/runs/28663219830/artifacts/8067684698) |
| Announced | [#687 comment](https://github.com/stonerl/Thaw/issues/687#issuecomment-4876833738) |
| Feedback | [Discussion #737](https://github.com/stonerl/Thaw/discussions/737) · Tracking [#687](https://github.com/stonerl/Thaw/issues/687) |

**Out of update channel** — install manually; Sparkle / `appcast.xml` were not updated.

---

### macOS 27 Preview 4 — Release Notes

This is the highly likely the final experimental preview for macOS 27. If no further critical issues are found, the next build will transition to the Alpha phase as we shift from initial API adaptation to stabilization and regression testing. The target is the v2.1.0 development cycle, but the exact timing depends on the team’s migration to the macOS 27 beta environment, so the availability date may still shift.

Download [here](https://github.com/stonerl/Thaw/actions/runs/28663219830/artifacts/8067684698) or [here](https://drive.proton.me/u/0/7w4Loq0NTcsxYG81gdbk9MXJvIXkXKLV8Yh_rFeln9DkBKWpGPpptQRgNecC2r4OIZKpIZ-4fdlvUDZ-znhX2w==/folder/MT_92-linBrSRLdydaoZhcjcQVdk01MY-XlQKmFEehCijZwPhKUgNkekw9rQ2E35P5TZeJAmVu-zVB7TQBRVZA==?r=/7w4Loq0NTcsxYG81gdbk9MXJvIXkXKLV8Yh_rFeln9DkBKWpGPpptQRgNecC2r4OIZKpIZ-4fdlvUDZ-znhX2w==/folder/a3sx9nb6seeps_q-U2nD-ARgDb8Z7OSkPw-KT5v_WilQLxvqbWvWV_Qe57vA-lX4Igq85I48_cy66TFoW-J-RQ==)

> [!NOTE]
>Please log all issues in [#737](https://github.com/stonerl/Thaw/discussions/737). Include your environment details (Mac model, notch, conflicting menu bar apps) and diagnostic logs.

#### Fixed

- Fixed duplicate icons, repeated arrow icons, and icons showing the wrong app — caused by macOS 27's new "overflow" arrow being mistaken for a regular menu bar item.
- Your cursor no longer gets pulled around while Thaw is rearranging icons — mouse movement during a reorder used to throw things off, that's fixed now.
- Fixed Thaw's own icon (and the overflow arrow) sometimes ending up stuck in the wrong spot near the notch.
- Fixed your saved icon layout occasionally being overwritten with a temporary, unsettled layout — for example right after waking from sleep or reconnecting a display.
- Fixed the icon in the menu bar staying highlighted/stuck-looking after you clicked it.
- Fixed hidden sections sometimes not resetting properly after you closed them.
- Cleaned up spacing and wording in the Display & Layout settings pane.
- Fixed the settings search field not matching the frosted-glass look used elsewhere.
- Searching in the menu bar or settings no longer shows hidden/always-hidden icons mixed in with visible ones.
- Fixed a case where clicking a hidden icon could cause it to immediately hide again by mistake.
- The divider between hidden and visible icons now animates smoothly instead of snapping open/closed.
- Fixed a visual glitch where the background overlay would briefly appear in the wrong place.
- Fixed the onboarding walkthrough sometimes appearing twice after resetting settings.
- Fixed the saved position of hidden icons not always being remembered correctly.
- Fixed a memory leak that could occur when icons were removed from the menu bar.
- Fixed automatic icon movement continuing even while you were manually dragging an icon yourself.
- Fixed leftover icons sometimes appearing after quitting and restarting Thaw.
- Fixed small cursor jitter/flicker when hovering right at the edge of the menu bar.
- Fixed Option-click not being recognized correctly for Always Hidden on macOS 27.
- Improved the permissions flow so first launch and missing-permission recovery now use the same onboarding-style permissions screen.
 - Fixed Screen Recording permission requests so Thaw is properly added to macOS System Settings when access is requested.
 - Improved permission detection after granting access, reducing cases where Thaw still appeared to be missing Screen Recording permission.
 - Updated the layout editor to keep Apple system items like Clock, Control Center, and Siri anchored to the trailing edge when Thaw Bar is disabled.
 - Prevented users from creating menu bar layouts that macOS cannot actually apply.
 - Cleaned up old permissions UI code for a more consistent onboarding and setup experience.

#### Re-enabled

- **Always Hidden section** — turned off since the earliest macOS 27 previews, now back and working, including Option-click to reveal it. It may still behave a little differently than on macOS 26 depending on system state.

#### New

- **Settings search** — search across all of Thaw's settings from one place; results are grouped by section, and tapping one jumps you straight there.
- **Reset layout** — one button to reset your icon layout, with a picker to choose whether to reset **Visible**, **Hidden**, or **Always Hidden** icons.
- **New onboarding walkthrough** — a refreshed, more polished first-run tour. You can replay it anytime from the About page.
- **System item hiding** is no longer marked experimental — it's now a regular, supported setting.
- **Deep link support** — Thaw can now be told to reveal a specific icon via a `thaw://` link, useful for automation/shortcuts.
- Thaw now tells you in the app when it can't hide something instead of silently doing nothing.
- Refreshed the app icon's colors and lighting to better match macOS 27's new visual style.
- Proper support for macOS 27's native menu bar "overflow" icon.

## [macos-27-preview.3] - 2026-07-25

Experimental build for **macOS 27 (Golden Gate)** — not on the Sparkle update channel.

| | |
|---|---|
| Commit | [`eb9198c3db90`](https://github.com/stonerl/Thaw/commit/eb9198c3db9056c0ce7a1d118aad18804c54ae89) |
| Branch | `feat/macos-27-experimental` |
| Build | [Build DMG #28287610903](https://github.com/stonerl/Thaw/actions/runs/28287610903) |
| Artifact | [Thaw-dmg](https://github.com/stonerl/Thaw/actions/runs/28287610903/artifacts/7924008392) |
| Announced | [#687 comment](https://github.com/stonerl/Thaw/issues/687#issuecomment-4818318577) |
| Feedback | [Discussion #737](https://github.com/stonerl/Thaw/discussions/737) · Tracking [#687](https://github.com/stonerl/Thaw/issues/687) |

**Out of update channel** — install manually; Sparkle / `appcast.xml` were not updated.

---

Download [here](https://github.com/stonerl/Thaw/actions/runs/28287610903/artifacts/7924008392)
[Backup](https://drive.proton.me/u/0/7w4Loq0NTcsxYG81gdbk9MXJvIXkXKLV8Yh_rFeln9DkBKWpGPpptQRgNecC2r4OIZKpIZ-4fdlvUDZ-znhX2w==/folder/MT_92-linBrSRLdydaoZhcjcQVdk01MY-XlQKmFEehCijZwPhKUgNkekw9rQ2E35P5TZeJAmVu-zVB7TQBRVZA==?r=/7w4Loq0NTcsxYG81gdbk9MXJvIXkXKLV8Yh_rFeln9DkBKWpGPpptQRgNecC2r4OIZKpIZ-4fdlvUDZ-znhX2w==/folder/a3sx9nb6seeps_q-U2nD-ARgDb8Z7OSkPw-KT5v_WilQLxvqbWvWV_Qe57vA-lX4Igq85I48_cy66TFoW-J-RQ==)

### Highlights

- Much more complete support for hiding, showing, and reordering menu bar items on macOS 27.
- Hidden items, visible item order, and Thaw's own menu bar icon are restored more reliably after quitting and reopening Thaw.
- The menu bar appearance overlay is more stable on macOS 27, especially when using the split pill style.
- Temporarily shown hidden items now respect the configured delay before being hidden again.
- Hidden item icons and thumbnails are more reliable in Thaw Bar, Search, and the layout editor.

### New

#### macOS 27 Menu Bar Improvements

- Added preview support for hiding and reordering supported Apple system menu bar items on macOS 27.
- Added safeguards so Thaw avoids repeatedly trying moves that macOS refuses.

#### Hidden Items and Re-Hiding

- Added a setting for how long temporarily shown hidden items stay visible before being hidden again.

#### Settings and Profiles

- Added macOS 27 preview options for experimental Apple system item hiding.

#### Display and Layout Reliability

- Added more protections around apps and system items that macOS does not allow Thaw to hide safely.

### Changed

#### macOS 27 Menu Bar Improvements

- Improved hiding and restoring menu bar items on macOS 27, including items that quit, relaunch, or briefly disappear from the menu bar.
- Reduced flicker, misplaced bounds, and transient full-width overlay shapes while the menu bar is settling.
- Improved behavior around dynamic menu bar items, including iStat Menus.
- Improved behavior for Control Center, Clock, Sound, Wi-Fi, Bluetooth, Battery, Display, Keyboard, and similar Apple menu bar items.

#### Hidden Items and Re-Hiding

- Re-hide timing now follows the configured delay more consistently.
- Re-hide timers now pause while menus are open, reducing cases where an item hides while you are interacting with it.
- Always Hidden hotkeys are ignored when Always Hidden is unavailable or disabled, avoiding confusing no-op behavior.

#### Thaw Bar, Search, and Icons

- Improved prewarming for concealed sections so hidden item icons appear sooner.
- Improved icon refresh after reordering items.
- Reduced incorrect icon crops for concealed items.
- Simplified Thaw Bar hover styling for a cleaner layout.

#### Settings and Profiles

- Profiles now save and restore the temporarily shown item delay.
- Resetting settings now restores the new delay setting to its default.
- Imported Ice settings now include the new temporary-show timing option.
- Updated the macOS 27 preview help text in the About pane.

#### Display and Layout Reliability

- Improved startup settling so Thaw is less likely to capture or save a temporary menu bar layout.
- Improved behavior on notched displays and multi-display setups.
- Improved layout handling while native macOS menu bar auto-hiding changes visibility.
- Improved cursor-free reordering on macOS 27 to reduce visible cursor jumps.

### Fixed

#### macOS 27 Menu Bar Improvements

- Fixed hidden item choices not being remembered after quitting and reopening Thaw.
- Fixed visible item order not being restored correctly after relaunch.
- Fixed Thaw's own menu bar icon not keeping its saved position after relaunch.
- Fixed cases where the split pill appearance did not wrap Thaw's own menu bar icon.
- Fixed cases where the split pill appearance stretched too far left across empty menu bar space.

#### Hidden Items and Re-Hiding

- Single-item temporary reveal is more reliable and no longer flashes entire hidden sections unnecessarily.

#### Thaw Bar, Search, and Icons

- Fixed hidden item thumbnails being blank after opening Thaw Bar.
- Fixed stale blank thumbnails being kept in the icon cache.

### Known issues

- macOS 27 support is still preview. Apple system items and Control Center items do not behave like normal third-party menu bar items.
- Some Apple system items may still resist hiding or reordering depending on macOS state and System Settings.

## [macos-27-preview.2] - 2026-07-25

Experimental build for **macOS 27 (Golden Gate)** — not on the Sparkle update channel.

| | |
|---|---|
| Commit | [`7c3aa5cc2b45`](https://github.com/stonerl/Thaw/commit/7c3aa5cc2b456ce2bacd38b958975f3d7090cc68) |
| Branch | `feat/macos-27-experimental` |
| Build | [Build DMG #28003830057](https://github.com/stonerl/Thaw/actions/runs/28003830057) |
| Artifact | [Thaw-dmg](https://github.com/stonerl/Thaw/actions/runs/28003830057/artifacts/7812060096) |
| Announced | [#687 comment](https://github.com/stonerl/Thaw/issues/687#issuecomment-4783679720) |
| Feedback | [Discussion #737](https://github.com/stonerl/Thaw/discussions/737) · Tracking [#687](https://github.com/stonerl/Thaw/issues/687) |

**Out of update channel** — install manually; Sparkle / `appcast.xml` were not updated.

---

New version [here](https://github.com/stonerl/Thaw/actions/runs/28003830057/artifacts/7812060096).

The goal is to leave you with at least hidden and visible working.

### macOS 27 Preview build 2 — Release Notes

#### Fixed
- Thaw's own menu bar icon now fully works with macOS 27's reorder, hide, and layout system — it can be dragged in Layout settings, persists in saved order, stays visible correctly when sections conceal, and the background pill now wraps around it instead of leaving it outside.
- Fixed a cursor-thrashing infinite loop caused by retrying unachievable item moves (e.g. forced beside anchored system items like Sound) every ~2s.
- Restored hover-to-reveal and click handling, which had stopped working.
- Fixed disappearing icon images for concealed/hidden items caused by an overly aggressive cache cleanup.
- Fixed duplicate menu bar items appearing when an app's live AX title metrics changed.
- Fixed split-pill background positioning on multi-display setups.

Edit:
It should say `macOS 27 - Unsupported preview` in the about page.

## [macos-27-preview.1] - 2026-07-25

Experimental build for **macOS 27 (Golden Gate)** — not on the Sparkle update channel.

| | |
|---|---|
| Commit | [`7a4ce9fd68c1`](https://github.com/stonerl/Thaw/commit/7a4ce9fd68c1ba614d409000afef3d18d4b2db3d) |
| Branch | `feat/macos-27-experimental` |
| Build | [Build DMG #27930266042](https://github.com/stonerl/Thaw/actions/runs/27930266042) |
| Artifact | [Thaw-dmg](https://github.com/stonerl/Thaw/actions/runs/27930266042/artifacts/7783521840) |
| Announced | [#687 comment](https://github.com/stonerl/Thaw/issues/687#issuecomment-4765237728) |
| Feedback | [Discussion #737](https://github.com/stonerl/Thaw/discussions/737) · Tracking [#687](https://github.com/stonerl/Thaw/issues/687) |

**Out of update channel** — install manually; Sparkle / `appcast.xml` were not updated.

---

Here is an early preview build of Thaw for macOS 27.

This build is **experimental and not officially supported**, so issues and bugs are expected. We won’t be actively triaging or fixing bug reports for this build yet, but high-level feedback and findings about macOS 27 compatibility are appreciated.

All current functionality is present except for the “always hidden” state. You may also encounter minor UI glitches, and in some cases reordering can take a bit of time to complete (though it generally shouldn’t be excessive). So far this build has only been tested on my own setup as a daily driver since macOS 27 was released, and I’ve tried to address every issue I’ve run into.

[~Download here~](https://github.com/stonerl/Thaw/actions/runs/27930266042/artifacts/7783521840)
[New version here](https://github.com/stonerl/Thaw/actions/runs/28003830057/artifacts/7812060096).

In case the link above expires, you can also get it here [Thaw macOS 27](https://drive.proton.me/urls/1SZX1KYBPM#i88OktVMK6Nc)

Note: I am going to later open a discussion for macOS 27 issues so we start having a backlog for them, just do not report them via issues.

## [2.0.0-rc.1] - 2026-06-16

This is the first release candidate for Thaw 2.0. It brings improved display-switch handling (no unwanted layout re-sorts), per-profile spacing relaunch preferences, and a resolution fix for generic Control-Center-hosted slots.

#### New & Improved

- **Display Switch Stability:** Switching active displays no longer triggers a saved-layout re-sort ([#698](https://github.com/stonerl/Thaw/pull/698)).
- **Spacing Relaunch Preference:** Warn before per-display spacing relaunches; choice saved per profile ([#691](https://github.com/stonerl/Thaw/pull/691)).
- **Control Center Resolution:** Generic slots kept unresolved for marker-pair pass ([#690](https://github.com/stonerl/Thaw/pull/690)).
- **Documentation:** Updated contribution guidelines and install docs.

### New Contributors
* @t4sh made their first contribution in https://github.com/stonerl/Thaw/pull/715

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.15...2.0.0-rc.1

## [2.0.0-beta.15] - 2026-06-08

This release adds the ability to assign global hotkeys to individual menu bar items, hardens Control-Center-hosted widget resolution for single-display Macs and title-offset items, prevents system status item clones from corrupting the managed layout, and enhances the onboarding experience.

### New & Improved

- **Per-Item Hotkeys:** Assign global hotkeys to any menu bar item to open its menu. Supports all sections. Electron/Chromium items use AX press. Persisted in profiles. Closes [#148](https://github.com/stonerl/Thaw/issues/148) via [#665](https://github.com/stonerl/Thaw/pull/665).
- **Control Center Resolution by Title:** `HostedItemOwnership.titleIndicatesOwner` resolves title-offset items (AirBuddy, SpamSieve, Cotypist) with title-corroborated 20pt backstop.
- **Single-Display Resolution Hardening:** Phantom reanchored to non-main, shrunk to 640×480, hold 12s→4s, one-strike blacklist. Missing `AXEnabled` treated as enabled. Fixes [#661](https://github.com/stonerl/Thaw/issues/661) via [#667](https://github.com/stonerl/Thaw/pull/667).
- **System Status Item Clone Fix:** Clones matched regardless of namespace; excluded from cache, placement, and move. Fixes [#662](https://github.com/stonerl/Thaw/issues/662) via [#668](https://github.com/stonerl/Thaw/pull/668).
- **Notch Overflow Guard:** Profile layout guarded against unsettled display geometry ([#681](https://github.com/stonerl/Thaw/pull/681)).
- **Deferred Layout for Relaunched Apps:** Layout defers while item re-pairs with window ([#677](https://github.com/stonerl/Thaw/pull/677)).
- **Profile Cache Re-Arm:** Layout cache re-armed when active profile is updated ([#679](https://github.com/stonerl/Thaw/pull/679)).
- **Onboarding:** Enhanced onboarding and app icon management ([#682](https://github.com/stonerl/Thaw/pull/682)).
- **Display Spacing Warning:** Warning callout for differing per-display spacing with WarningColor asset ([#670](https://github.com/stonerl/Thaw/pull/670)).

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.14...2.0.0-beta.15

## [2.0.0-beta.14] - 2026-06-02

This beta stabilizes Control Center widget resolution on single-display setups via a virtual display provoker, adds section reorder and filtering to the search panel, introduces a global template for per-display configuration, and enables LCS sorting on notched displays by default.

### New & Improved

- **Single-Display Widget Resolution:** `VirtualDisplayProvoker` creates a headless virtual display to force marker window publication on single-display Macs, resolving Control-Center-hosted widgets (Little Snitch) to their real owning app. Orphans left in place — never relocated. Phantom display excluded from Thaw display enumeration. Fixes [#643](https://github.com/stonerl/Thaw/issues/643) via [#655](https://github.com/stonerl/Thaw/pull/655).
- **Search Panel Reorder:** Sections in search panel reorderable and filterable.
- **Global Display Template:** Global template for per-display configuration defaults.
- **Layout Bar Fixes:** Cross-section drag landing and false move alerts fixed ([#644](https://github.com/stonerl/Thaw/pull/644)).
- **LCS Default:** LCS sorting on notched displays enabled by default.
- **Search UI Polish:** Dividers between rows, increased annotation spacing.
- **Plural-Aware Localization:** Proper plural forms via `String(localized:)` interpolation.
- **Hook Label Width:** Automation labels size to widest localized string. Fixes [#650](https://github.com/stonerl/Thaw/issues/650) via [#653](https://github.com/stonerl/Thaw/pull/653).
- **Localization:** Multiple Crowdin updates.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.13...2.0.0-beta.14

## [2.0.0-beta.13] - 2026-05-27

Hey everyone,

This beta introduces a new `LayoutReconciler` for reliable profile layout application, global and per-profile pre/post apply script hooks, ScreenCaptureKit-based window capture to reduce SkyLight memory leaks, and dozens of stability fixes for profile restoration, notch overflow, third-party widget interactions, and XPC performance.

### New & Improved

- **LayoutReconciler:** Consolidated icon-restore paths into a single phase-based orchestrator. Deferred post-apply cache refresh, divider-duplicate fix for notched full-sort, per-item section-mismatch gate, chevron position persistence, `computeSectionOrder` helper.
- **Pre/Post Apply Script Hooks:** Global and per-profile hooks with configurable timeouts, env vars (`THAW_PROFILE_NAME`, etc.), and non-blocking failures. New Automation UI.
- **ScreenCaptureKit Migration:** Cut SkyLight memory leaks via ScreenCaptureKit-based window capture.
- **XPC Batching:** Single batch request replaces 40-64 concurrent per-window calls - eliminates jetsam kills.
- **Third-Party Widget Deferral:** AX hit-test defers reveal/click/scroll/right-click to notch overlays and pop-up menus. Cancellable delayed right-click reveal.
- **System Menu Bar Auto-Hidden:** Clicks ignored when menu bar auto-hidden offscreen in fullscreen.
- **MarkerPairResolver:** Resolves Control-Center-hosted proxies (Little Snitch) via width-matched marker windows.
- **Notch Overflow Budget Fix:** Removed `NSStatusItemSpacing` double-counting that ejected profile items at default spacing.
- **Cross-Section Apply Fix:** Items destined for always-hidden no longer stranded in hidden.
- **Display Spacing Prompt:** Prompt before applying display spacing. Auto-Switch shows Notch/Disconnected badges.
- **Diagnostic Logging:** XPC logs unified into main app file. Git SHA stamped in Info.plist and log headers.
- **Capture Tolerance:** Bounds overshooting `NSScreen.frame` tolerated instead of dropped.
- **Localization:** Multiple Crowdin updates, non-translatable string exclusion.
- **Profiles:** Forward-compatible snapshot decoding. `useOptionClick`, `useLCSSorting`, `enableOverflow` captured in snapshot.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.12...2.0.0-beta.13

## [2.0.0-beta.12] - 2026-05-12

This release fixes per-display menu bar spacing from triggering unnecessary app relaunch waves on resolution-only screen changes.

### New & Improved

- **Display Spacing Fix:** Per-display menu bar spacing no longer triggers full app relaunch on resolution-only changes (resolution switch, lid open/close, GPU transitions). Active display UUID cached and compared — only actual display changes run the spacing apply. Fixes [#551](https://github.com/stonerl/Thaw/issues/551) via [#569](https://github.com/stonerl/Thaw/pull/569).

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.11...2.0.0-beta.12

## [2.0.0-beta.11] - 2026-05-12

This release makes profile decoding forward-compatible with newer settings, fixes Apple Event sender detection on macOS 26 arm64, and adds a companion ThawCtl test app for URI scheme automation.

### New & Improved

- **Profile Forward Compatibility:** Profiles saved before `useDoubleClickToShowAlwaysHiddenSection` was added no longer fail to load. `AdvancedSettingsSnapshot` uses `decodeIfPresent` with defaults. `enableSecondaryContextMenuQuit` now captured in snapshot.
- **Apple Event Sender Detection:** Fixed `extractSenderBundleId` to handle `typeUInt32` (`'magn'`) on macOS 26 arm64 for `keySenderPIDAttr`.
- **ThawCtl:** Added companion test app for `thaw://` URI scheme automation with `thawctl://` callback support.
- **Documentation:** Updated README layout, badges, added Trendshift badge.
- **CI:** Explicit Xcode version in workflow for reproducible builds.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.10...2.0.0-beta.11

## [2.0.0-beta.10] - 2026-05-11

This release introduces adaptive background and tint modes that use the wallpaper's average color, per-screen adaptive colors for multi-monitor setups, robust wake-from-sleep color handling, and fixes for always-hidden section display and Thaw Bar flashing on multi-monitor.

### New & Improved

- **Adaptive Background & Tint:** New adaptive mode uses average wallpaper color as menu bar background or shape tint. Respects opacity sliders. Capture retries at launch (1s × 10).
- **Per-Screen Adaptive Colors:** Each display captures own wallpaper color via `averageColors[displayID]`. Overlay panels use owning screen's color.
- **Wake-from-Sleep Stability:** Colors cached before sleep, restored immediately on wake — no white flash. Staggered recapture at 0.5/2/5/10s for slow external displays. Polls until color settles instead of fixed 8s delay.
- **Always-Hidden Section Fix:** Only shows when mouse and active menu bar are on same display.
- **Thaw Bar "No Items" Flash Fix:** 1s grace period after `show()` on screen parameter change. 500ms settle delay before background cache recache.
- **Memory & Concurrency:** Added `deinit` cleanup, weak self guards, restored `HIDEventManager` deinit, `healthCheckTimer` cleanup, removed `memoryMonitoringTask`, Swift 6 concurrency fixes.
- **Game Mode Support:** `GamePolicyAgent` treated as transient non-hideable system item.
- **Blocked-Item Recovery:** Restricted to moves adjacent to hidden divider only.
- **Control Center:** Refined transient item handling in move logic.
- **Localization:** Crowdin updates.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.9...2.0.0-beta.10

## [2.0.0-beta.9] - 2026-05-10

This release fixes overlay panels drifting to the wrong display during fullscreen, adds a Restart Thaw menu item via Option-key alternate and a Support menu item and treats transient Control Center Live Activities as non-hideable.

### New & Improved

- **Overlay Fullscreen Fix:** Removed `.moveToActiveSpace` from overlay and probe windows — panels stay pinned to their owning display. Removed stale fullscreen checks from `validate()`.
- **Restart Thaw Menu Item:** Hold ⌥ Option in the context menu to change "Quit Thaw" → "Restart Thaw".
- **Support Menu Item:** Added localized Support menu item for help resource access.
- **Live Activities as Non-Hideable:** Transient Control Center Live Activities excluded from search, move/layout, and profile width budgeting.
- **DMG Packaging:** Added `create-dmg` step with background image, fixed paths and icon handling.
- **CI Improvements:** Notarytool timeout removed, formatting fixes, skip Crowdin updates, permission fixes.
- **Issue Triage Workflow:** Repos guard policy added, `min-integrity` lowered, automatic maintainer assignment removed.
- **Documentation:** Updated macOS requirements, security policy, contributing guidelines, Code of Conduct.
- **Code Clarity:** Enhanced comments in MenuBar and Permissions views, removed noisy debug log.
- **Localization:** Crowdin updates.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.8...2.0.0-beta.9

## [2.0.0-beta.8] - 2026-05-07

This release introduces a fully configurable menu bar background (solid, gradient, or glass with dynamic light/dark support), per-display menu bar spacing, a new glass effect for shapes, and a double-click Thaw icon gesture to show the always-hidden section.

### New & Improved

- **Configurable Background:** Choose between none, solid, or gradient with dynamic light/dark appearance. Full colour, opacity, border, and shadow controls. Background fills full area, shape tint clips on top. Removed implicit black@0.2 tint with `.noTint` + shape.
- **Glass Effect:** New `.regular` glass via `NSGlassEffectView` for background and shape tint. Configurable style picker (Regular/Clear). Borders and shadows work with glass. Fixed clear glass variant and height mismatch.
- **Per-Display Menu Bar Spacing:** `itemSpacingOffset` moved from `GeneralSettings` to per-display `DisplayIceBarConfiguration`. Spacing slider lives on Displays pane. `KnownDisplay` cache preserves disconnected display settings. Dynamic apply with settling, relaunch recovery. **Breaking schema change** - existing profiles fall back to active display's value.
- **Double-Click Thaw Icon:** New setting to show always-hidden section via double-click on Thaw icon. Works alongside option-click toggle.
- **Context Menu Quit:** Added "Quit" option to secondary context menu.
- **Profile Restoration Reliability:** `applyProfileLayout` awaits startup settling. `cacheItemsRegardless` detects relaunched apps by `windowID` change and triggers re-sort.
- **Overlay Panel Retry:** 500ms retry when Window Server unsettled (display connect/disconnect).
- **Space Switch Polish:** Removed fade animation flicker. Axis check distinguishes Mission Control from space swipes.
- **CI & Release:** Signing, archiving, notarization steps added. Composite actions extracted ([#530](https://github.com/stonerl/Thaw/pull/530)).
- **Code Quality:** SonarCloud issues addressed ([#525](https://github.com/stonerl/Thaw/pull/525)).
- **Localization:** Multiple Crowdin updates, removed stale strings and hardcoded "Thaw".

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.7...2.0.0-beta.8

## [2.0.0-beta.7] - 2026-05-03

This beta introduces a new Notch shape kind that splits at the physical display notch, adds tint opacity control and Thaw Bar left/right alignment options, fixes a permanent menu bar height cache poison that silently dropped clicks, and eliminates memory growth on multi-monitor hotplug.

### New & Improved

- **Notch Shape:** New `.notch` shape kind that splits the menu bar background at the physical display notch. Full 4-corner end cap control via the split shape picker. Behaves as full on non-notched displays.
- **Thaw Bar Alignments:** New `leftAligned` and `rightAligned` location options with 24px edge padding.
- **Notch Margin Slider:** Adjustable notch margin (0–15px) shown as spacers in shape preview.
- **Tint Opacity:** New opacity slider (0–1, default 0.2). Tints rendered behind menu bar at user-chosen opacity. `.noTint` only draws when shape is active.
- **Menu Bar Height Cache Fix:** Removed permanent `-1` sentinel that poisoned height cache. Failed queries retry after 500ms. Fixes empty clicks, Thaw Bar dimensions, dual-monitor asymmetry.
- **Stale Cache Verification:** Menu bar item bounds verified against window server. Temporary system items (recording, mic, camera) no longer leave stale false-positive entries.
- **Memory Growth Eliminated:** Fixed retain cycle in live refresh loop, removed duplicate image entries post-reconnect, fixed LRU eviction, force cache rebuild on display connect/disconnect.
- **Default Icon Refresh Rate:** Increased from 2fps to 10fps.
- **Localization:** Updated translations via Crowdin.
-
**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.6...2.0.0-beta.7

## [2.0.0-beta.6] - 2026-05-02

This beta rewrites section restoration for predictable item placement, removes the complex `DynamicItemOverrides` namespace fallback in favour of a deterministic approach, fixes icon cache corruption during layout moves, and improves Thaw Bar resizing and grid layout.

### New & Improved

- **Section Restoration Rewrite:** Removed `DynamicItemOverrides` namespace fallback. Every item now follows a single deterministic path: `baseIdentifier` match → saved section or keep macOS placement. Removed `restoreSavedItemOrder` - items land at section boundary after restart and can be cmd-dragged to position.
- **Restart Position Stability:** Unsaved items no longer pulled to visible on restart - macOS placement is respected. Blocked items (`x = -1`) are skipped in classification instead of forced to hidden. `saveSectionOrder` guards against transient `x = -1` bounds.
- **Icon Cache Stability:** `refreshImages` guarded against recent moves and layout resets. `failedCaptures` wrapped with `OSAllocatedUnfairLock` for Swift 6 thread safety.
- **Thaw Bar Dynamic Resize:** Panel resizes dynamically when content changes. Thaw Bar honors item spacing offset; pill shape matches container shape.
- **Thaw Bar Grid:** Per-column max widths and single-row natural sizing enforced correctly.
- **Conflicting Apps:** Added Barbee and SaneBar to known conflicting apps list.
- **UI Strings:** Replaced hardcoded "Thaw" with `Constants.displayName` in 7 user-facing strings. Separated leading space from " Copy" for cleaner translations.
- **Localization:** Updated Czech and Polish translations, added missing translation comments, multilingual updates.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.5...2.0.0-beta.6

## [2.0.0-beta.5] - 2026-05-01

This beta brings a complete overhaul of menu bar item spacing, a new macOS 26-style app icon, and a new `thaw://` authorization endpoint.

### New & Improved

- **macOS 26 App Icon:** Redesigned app icon in the new macOS 26 visual style. Big thanks to @JamesLautner
- **Menu Bar Item Spacing Overhaul:** Replaced continuation+Combine with polling (no hang risk), fixed Swift 6 data races, added rollback on partial failure, increased force-terminate delay 1s → 5s, always writes explicit defaults, includes Control Center in the task group, clamps and rounds `itemSpacingOffset`, syncs the slider on external changes, and removed the BetaBadge — spacing is now stable.
- **60-Second Cache Polling:** Lightweight periodic cache check detects late-registering items from background-only apps that never become frontmost.
- **Cache Serialization:** Serialized `cacheItemsRegardless` via a `CacheGate` actor to prevent concurrent-call races during item moves.
- **Stale PID Protection:** PID stability checks prevent stale AX `sourcePID` resolution from assigning wrong namespaces after cmd-drag layout moves.
- **Authorization Endpoint:** New `thaw://authorize` endpoint triggers the auth dialog without a settings operation. `thaw://get?key=version` returns app version + build number without whitelist auth. User-facing alerts use plain language and translatable strings.
- **Profiles Polish:** Localized Profiles strings and redesigned Focus mode footer as a `CalloutBox`.
- **UI Refinements:** Limited settings sidebar to 220px, tightened IceGroupBox paddings, restructured whitelist header, added 24pt spacing between tint/border groups in dynamic mode, adjusted editor panel height.
- **Option-Click Always-Hidden:** Option-click now correctly toggles the always-hidden section instead of being silently swallowed.
- **Thaw Bar Height:** Removed the `min()` clamp on non-notched displays — macOS 26 can report a legitimate 30pt menu bar; trusting live measurement.
- **Hold to Preview:** Overlay panels created on-demand when preview is active, even without visual settings.
- **Localization:** Updated multilingual translations, cleaned stale strings, enabled base internationalization.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.4...2.0.0-beta.5

## [2.0.0-beta.4] - 2026-04-30

This release introduces configurable Thaw Bar layouts (horizontal, vertical, grid), removes wallpaper capture overhead for faster shape updates, and improves menu-bar stability after fast restores.

### New & Improved

- **Thaw Bar Layout Options:** Choose between horizontal, vertical, or grid layout for the Thaw Bar. Padding is only applied to the last row when multiple rows exist, and loading spinners have been replaced with plain text for a cleaner look.
- **Performance:** Removed wallpaper capture and adopted a fast-first `settledCount` approach for both shape loops, significantly speeding up shape updates.
- **Menu Bar Stability:** Fixed icon drift during fast restore with unresolved `sourcePIDs`. Clamped menu bar height on non-notched displays for multi-monitor DPI safety.
- **Localization:** Updated multilingual translations.

### Known issues

- In multi monitor setups, the MenuBarListener sometimes fails to detect menubar clicks on external monitors.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.3...2.0.0-beta.4

## [2.0.0-beta.3] - 2026-04-29

Hello everyone,

This beta brings **Swift 6 strict concurrency** adoption, eliminates several deadlocks and race conditions, improves menu-bar item tracking after sleep and app launches, and polishes the layout bar and slider UI.

### Improvements & Fixes

- **Swift 6 Concurrency:** Adopted strict concurrency mode throughout the codebase, modernized Swift 5 patterns, migrated `NSLock` to `OSAllocatedUnfairLock`, and fixed a double-continuation resume in `FrameCaptor.waitForFrame`.
- **Menu-Bar Tracking:** Re-checks the item cache after app launches to sort late-arriving items, confirms the cache across two reads before updating the trailing shape, hoists `displayID` before background Tasks to avoid off-main `NSScreen` access, and suppresses the "Unable to display" flash while the image cache is still loading.
- **Startup & Auto-Relocation:** Gated startup settling on `sourcePID` resolution instead of a timer alone, suppressed auto-relocation during the settling period, prevented a relocation cascade when items transiently lose their section, and stopped placed items from moving back to the new-items section.
- **Rehide & Semaphore Stability:** Fixed a deadlock caused by signal races combined with clone-window storms, and prevented `appHasVisiblePopup` from spinning when switching apps.
- **Ice Bar & Input:** Synthetic clicks no longer trigger hot corners and restore the cursor more reliably; fixed toggle/close behaviour for the always-hidden section with the Thaw Bar; option/ctrl clicks on empty space and the Ice icon work correctly again; restored double-click to expand the always-hidden section; and the Ice Bar now uses a live `windowID` check after sleep.
- **Layout Bar & Slider UI:** Shows more available space in the visible layout bar when a notch is present, increased the notch indicator corner radius, corrected the notch indicator size and position in layout settings, moved scales back to the top of sliders, set the scale length to 6 px, and updated slider label opacity. Also updated CompactSlider to v2.1.0 and added an option to disable icon refresh (0 FPS).
- **Restore:** Section order is now persisted in-session and cross-pass app relaunches are detected correctly.
- **Localization:** Updated multilingual translations.

### Known issues

- In multi monitor setups, the MenuBarListener fails sometime fails to detect menubar clicks on external monitors.

### New Contributors
* @beantownbytes made their first contribution in https://github.com/stonerl/Thaw/pull/482

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.2...2.0.0-beta.3

## [2.0.0-beta.2] - 2026-04-25

### Changed

- refactor: replace timer/sleep races with event-driven panel-close and… by @stonerl in https://github.com/stonerl/Thaw/pull/453
- [LOCALIZATION] Update of CS translation by wizaard based on 2.0.0 BETA1 by @wizaard88 in https://github.com/stonerl/Thaw/pull/454
- New Crowdin updates by @stonerl in https://github.com/stonerl/Thaw/pull/459
- New Crowdin updates by @stonerl in https://github.com/stonerl/Thaw/pull/460

### Fixed

- fix(menu-bar): cache raw AX frame and remove ignoreNotch variant by @stonerl in https://github.com/stonerl/Thaw/pull/446
- fix: use .contains() for modifier flag checks in ControlItem by @stonerl in https://github.com/stonerl/Thaw/pull/450
- fix: hide dependent settings when always-hidden section is disabled by @stonerl in https://github.com/stonerl/Thaw/pull/451
- fix(icebar): make item reveal reliable under CPU load by @stonerl in https://github.com/stonerl/Thaw/pull/452
- fix: remove Material-era opacity reductions for Glass design by @stonerl in https://github.com/stonerl/Thaw/pull/457
- fix(rehide): prevent permanent semaphore saturation from stuck items by @stonerl in https://github.com/stonerl/Thaw/pull/461

**Full Changelog**: https://github.com/stonerl/Thaw/compare/2.0.0-beta.1...2.0.0-beta.2

## [2.0.0-beta.1] - 2026-04-24

Hey everyone,

This beta brings native macOS 26 (Tahoe) support, adopting the new Liquid Glass design language throughout the app. It also expands the thaw:// Settings URI scheme for advanced automation.

> [!IMPORTANT]
> This release requires macOS 26. Users on macOS 14 or 15 will not receive this update and will remain on `1.3.0-beta.1`. For more information see here #427

### New

- macOS 26 (Tahoe) Support: Thaw is now built exclusively for macOS 26. The minimum deployment target has been raised accordingly.
- Liquid Glass Design: Adopted the new macOS 26 Liquid Glass design system across the main interface, Settings window, and Search window.
- Settings URI — Write Support: Change Thaw settings programmatically via the thaw:// URI scheme. Supports boolean, double, enum, and per-display settings with live UI sync.
- Settings URI — Read Support: Read the current value of any Thaw setting via URI, enabling external tools and scripts to query your configuration.
- Version Copy Button: Click the version number in About settings to copy it to the clipboard.

### Improvements & Fixes
- Show-on-Click Reliability: Overhauled the click-guard logic to close race conditions on dual-display setups, double-click reveal, second-click edge cases, and spurious startup rearms.
- App Menu Click-Through: Refined detection of application menu regions to more accurately distinguish AX states, reducing false triggers when clicking File, Edit, View, and other app menus.
- Hover & Rehide Stability: Hardened hover rearm retries near the menu bar and improved smart rehide detection to prevent items staying visible longer than intended.
- Startup Performance: Reduced menu-bar scan overhead at startup and improved source PID resolution with a timeout to prevent indefinite blocking.
- Layout Bar Colors: Layout bar preview, badge, and notch indicator now correctly adapt colors to the active display's menu bar background, including on notched MacBooks.
- Settings Sidebar: Sidebar width now auto-fits its content, icons are correctly sized, and the selected item foreground color is correct for inactive windows.
- Settings Window: Removed fixed maximum size constraints so the window resizes freely.
- Reset Layout Drag Errors: Increased the delay after Reset Layout to prevent drag errors immediately following a reset.
- Tooltip Layout: Fixed tooltip panel positioning with an improved label container layout.
- Thaw Bar Foreground Color: Fixed brightness detection ignoring its screen parameter, causing incorrect icon colors on secondary displays.
- Screen Capture: Replaced deprecated CGWindowList API with SkyLight private API for more reliable empty-space hit testing and background capture.
- App Termination Handling: App termination replies are now handled asynchronously with a single-attempt scope to avoid hangs.
- Presentation Mode: Fixed a crash when the app menu frame was nil during presentation mode calculation.
- New Items Badge: Profile capture now correctly saves the new items badge position.
Full Changelog: https://github.com/stonerl/Thaw/compare/1.3.0-beta.1...2.0.0-beta.1

### New Contributors
* @Skyearn made their first contribution in https://github.com/stonerl/Thaw/pull/406

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.3.0-beta.1...2.0.0-beta.1

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.3.0-beta.1] - 2026-04-16

Hello everyone,

This beta introduces Settings Profiles, allowing you to save and switch between different Thaw configurations. Profiles can be triggered automatically based on display changes or Focus modes.

### New

- Settings Profiles: Save your entire Thaw configuration as a profile and switch between different setups instantly. Perfect for different workflows, presentations, or multi-monitor configurations.
  - Create, duplicate, rename, and delete profiles
  - Import and export profiles for backup or sharing
  - Update existing profiles with current layout, configuration, or both

  Thanks to @nightah for implementing this feature!
- Display Auto-Switch: Assign profiles to specific displays. When you connect a display, its associated profile is automatically applied.
- Focus Mode Integration: Switch profiles automatically when Focus modes activate. Add Thaw as a Focus Filter in System Settings → Focus → Mode → Focus Filters to assign a profile to each Focus mode. The previous profile is restored when the Focus mode deactivates.
- Profile Hotkeys: Assign keyboard shortcuts to quickly switch between your favorite profiles.
- New Items Badge: A draggable badge in Menu Bar Layout settings lets you control exactly where newly detected menu bar items will appear. Drag it to position new items to the left or right of existing icons.
- Option-Click Always Hidden: New setting to toggle the always-hidden section with Option+click on empty menu bar space.
- Icon Overflow for Notch Displays: Improved handling of menu bar items on MacBooks with a notch. Items that would be hidden behind the notch are now properly managed.
- Keep Search Toggle: New toggle in the search panel to preserve the search text when reopening.

### Improvements & Fixes
- App Menu Click-Through: Fixed issues where clicking on application menus (File, Edit, View, etc.) would incorrectly trigger Thaw's show-on-click, hover, or scroll behaviors. App menus now work reliably.
- Event Monitor Recovery: Added automatic health checking and recovery for background event monitors. If mouse click detection stops working, Thaw now recovers automatically instead of requiring a restart.
- Layout Bar Stability: Fixed items disappearing from the layout bar during reorder operations, after reset, or when new items appear.
- New Items Badge Position: Fixed the badge jumping to incorrect positions when reordering other items around it. The badge now stays in place unless explicitly dragged.
- Search Panel Focus: Fixed the text field sometimes not receiving focus when opening the search panel via keyboard shortcut.
- IceBar Click Responsiveness: Reduced click jitter when interacting with items in the IceBar.
- Context Menu Size: Fixed context menus appearing unexpectedly large in certain situations.
- Secondary Display Support: Fixed right-click context menu not working on secondary displays.

### New Contributors
* @SAY-5 made their first contribution in https://github.com/stonerl/Thaw/pull/362
* @looseboy made their first contribution in https://github.com/stonerl/Thaw/pull/360
* @gitmichaelqiu made their first contribution in https://github.com/stonerl/Thaw/pull/305
* @kylewhirl made their first contribution in https://github.com/stonerl/Thaw/pull/349
* @exsesx made their first contribution in https://github.com/stonerl/Thaw/pull/387

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.2.0-rc.4...1.3.0-beta.1

## [1.2.0] - 2026-04-13

**The Global Thaw**

Hey everyone,

Finally, `1.2.0` is here.

**Important Note:** This release introduces significant improvements to how Thaw manages menu bar item positions. Your icon positions are now automatically saved and restored across app restarts. If you experience any issues with icon positioning, use the new **"Reset Thaw"** button in Advanced Settings to restore default settings.

### New

- **Icon Position Persistence:** Thaw now remembers where your icons belong! Menu bar items are automatically restored to their saved sections (visible, hidden, or always-hidden) after app restarts or system reboots. No more manually re-sorting icons after logging in.
- **Custom Menu Bar Item Names:** You can now rename any menu bar item with a custom name of your choice. Perfect for giving cryptic icons a more descriptive label or organizing your workflow.
- **Menu Bar Item Tooltips:** Enable optional tooltips that appear when hovering over items in the actual menu bar. Know exactly what each icon represents without clicking.
- **URL Scheme Support:** External tools like Raycast can now control Thaw via the `thaw://` URL scheme. Toggle the Thaw Bar, show or hide sections, and more using custom commands.
- **Manual Application Menu Toggle:** Added a configurable hotkey to manually toggle application menu visibility. Useful for presentations or when you need the full menu bar width temporarily.
- **Thaw Bar Hover Highlight:** Items in the Thaw Bar now show a subtle background highlight when hovered, making it easier to identify which item you're about to interact with.
- **Conflicting Apps Detection:** Thaw now detects when other menu bar management apps are running and warns you about potential conflicts.
- **Per-Display Settings:** Configure "Always show hidden items" and Thaw Bar positioning independently for each connected display. Perfect for multi-monitor setups with different screen sizes or notch configurations.
- **Reset Thaw Button:** A new reset button in Advanced Settings allows you to quickly restore all Thaw settings to their defaults when troubleshooting.

### Improvements & Fixes
- **Startup Stability:** Fixed the "icon parade" issue where icons would continuously shuffle for 10–15 seconds after login. Thaw now enters a settling period during startup to prevent premature rearrangement.
- **Multi-Icon App Support:** Apps with multiple menu bar icons (such as Stats, Hammerspoon, and iStat Menus) now stay properly organized in their designated sections instead of gradually migrating to the visible menu bar over time.
- **Memory Optimizations:** Reduced memory usage by skipping wallpaper captures when not needed, clearing stale caches when displays disconnect, and adding proper cleanup for background tasks.
- **Performance:** Throttled mouse event handling and optimized image caching to reduce CPU usage and improve overall responsiveness.
- **Privacy:** Added screen recording permission checks for tooltips and search features. These options are now hidden in settings when permissions are not granted.
- **Visual Refinements:** Improved IceBar item highlight sizing with better corner radius and padding for a more modern appearance that matches macOS design language.
- **Same-Icon Differentiation:** Fixed a bug where different apps sharing the same icon were conflated. Thaw now correctly identifies items by their source application.
- **Auto-Rehide Reliability:** Improved the rehide logic to prevent items from staying visible longer than intended, and fixed cases where manual hide states could get stuck.

### Localization
Thaw now supports **17 languages** with 100% completion! A huge thank you to our community contributors:
| Language | Contributor |
|----------|-------------|
| Bahasa Indonesia | @volcbs |
| Čeština (Czech) | *new in this release* |
| Deutsch | @Mutzki13 |
| Español | @diazdesandi |
| Français | @PipaCode |
| Italiano | @zichichi |
| 日本語 (Japanese) | *new in this release* |
| 한국어 (Korean) | @YuriHan |
| Magyar (Hungarian) | @johnnybakucz |
| Nederlands (Dutch) | @SeBr28 |
| Polski (Polish) | *new in this release* |
| Português (Brasil) | *new in this release* |
| Русский (Russian) | *new in this release* |
| 简体中文 (Chinese Simplified) | @PiCpo |
| 正體中文 (Chinese Traditional) | @7a6163 |
| ภาษาไทย (Thai) | @priesdelly |
| Türkçe (Turkish) | *new in this release* |

### New Contributors
* @MarcoTerzulli made their first contribution in https://github.com/stonerl/Thaw/pull/132
* @dyxushuai made their first contribution in https://github.com/stonerl/Thaw/pull/136
* @afuno made their first contribution in https://github.com/stonerl/Thaw/pull/139
* @mrclrchtr made their first contribution in https://github.com/stonerl/Thaw/pull/156
* @josericardo-fo made their first contribution in https://github.com/stonerl/Thaw/pull/152
* @camguillory made their first contribution in https://github.com/stonerl/Thaw/pull/168
* @FormalSnake made their first contribution in https://github.com/stonerl/Thaw/pull/210
* @musanmaz made their first contribution in https://github.com/stonerl/Thaw/pull/214
* @william-laverty made their first contribution in https://github.com/stonerl/Thaw/pull/221
* @coygeek made their first contribution in https://github.com/stonerl/Thaw/pull/238
* @Tsingv made their first contribution in https://github.com/stonerl/Thaw/pull/241
* @alinco8 made their first contribution in https://github.com/stonerl/Thaw/pull/253
* @exsesx made their first contribution in https://github.com/stonerl/Thaw/pull/256
* @weihaog1 made their first contribution in https://github.com/stonerl/Thaw/pull/263
* @IraXu made their first contribution in https://github.com/stonerl/Thaw/pull/269
* @SeBr28 made their first contribution in https://github.com/stonerl/Thaw/pull/290
* @wizaard88 made their first contribution in https://github.com/stonerl/Thaw/pull/294

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.0...1.2.0

## [1.2.0-rc.4] - 2026-03-23

### Changed

- Finalized Czech (CS) language updates for the 1.2.0 release cycle.
- Updated Turkish (TR) translations.

### Fixed

- Reverted "Robust Icon Position Handling" to address regression issues and maintain system stability while the feature is further refined.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.2.0-rc.3...1.2.0-rc.4

## [1.2.0-rc.3] - 2026-03-22

Hey everyone,

This release introduces significant under-the-hood improvements to icon management and display logic, specifically targeting "icon jumping" and MacBook notch compatibility.

### New Features & Improvements

* **Robust Icon Stability:** Implemented a multi-layered tracking system including an InstanceTracker for multi-item apps, PositionConsensus (requiring 3 consistent observations), and an AppLifecycleTracker to defer restoration during app initialization.
* **Intelligent Notch Handling:** Added logic to calculate if items fit in available space, automatically falling back to the Thaw Bar if items would be hidden by the notch or screen edge.
* **Overlay Precision:** Added an `ignoreNotch` parameter for the overlay panel to allow the split shape to render correctly even when the menu extends past the notch.

### Fixed

* **Click Detection:** Fixed an issue where clicking newly-shown hidden items would incorrectly hide the section immediately.
* **Window Server Fallback:** Added a fallback to query the Window Server directly when the cache misses, ensuring clicks on newly-visible items are correctly detected.
* **Startup Reliability:** Resolved a bug where the IceBar could appear over the menu bar during startup by using sensible height estimates (37pt for notched, 22pt for standard).
* **Modifier Key Precision:** Captured `modifierFlags` directly from the event instead of global state, fixing intermittent issues with Option-clicking the Always-Hidden section.
* **Overlay Visibility:** Fixed panel visibility at launch by consistently initializing at the `.statusBar` level.
* **Stuck Item Recovery:** Added a mechanism to automatically detect and recover menu items that become stuck at invalid coordinates `(x = -1)`.
* **Cache Management:** Improved width calculations with a `bypassCache` parameter to prevent showing the previous application's menu width when switching apps.

### Localization & Documentation

* **Translations:** Updated Czech (CS) translations based on the 1.2.0 RC1 baseline.
* **Documentation:** Added official contributing guidelines and updated `CONTRIBUTING.md`.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.2.0-rc.2...1.2.0-rc.3

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.2.0-rc.2] - 2026-03-19

Hey everyone,

this is the second release candidate, primarily fixing bugs.

### Improvements & Fixes

* **Fixed Icon "Jumping":** Resolved an issue where icons in hidden sections would unexpectedly relocate when other apps (like OneDrive) launched and triggered a macOS windowID refresh.
* **Identity-Based Relocation:** Refined logic to only relocate items if their identity (namespace and title) is truly unknown, rather than moving them based on new windowIDs.
* **Improved Multi-Icon Protection:** Enhanced protection for apps with multiple icons (e.g., Stats, Hammerspoon) by extracting bundle IDs directly from the saved section order.
* **Section Persistence:** Fixed a bug where protection failed for multi-icon apps when the "always-hidden" section was disabled.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.2.0-rc.1...1.2.0-rc.2

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.2.0-rc.1] - 2026-03-18

### Improvements & Fixes
* **Multi-Icon App Protection:** Fixed a regression where apps with multiple icons (such as Stats, Hammerspoon, and iStat Menus) would unintentionally migrate from hidden sections to the visible menu bar over time.
* **Smart Relocation Refinement:** Improved logic to skip auto-relocation for items with explicitly saved sections, ensuring multi-icon apps stay in their designated areas while still allowing new items to relocate.
* **Compatibility Update:** Removed **TopNotch** from the conflicting apps list as it only modifies menu bar appearance and does not provide menu bar icon handling.
* **Code Quality:** Fixed unused variable warnings in the application termination process and performed general string cleanup.

### Localization
* **New Language:** Added support for **Czech (cs)**.
* **Updated Translations:**
    * **Thai & Indonesian:** Added more Thai translations and revised Indonesian strings for consistency.
    * **Chinese:** Extensive corrections for Simplified Chinese and improved clarity for menu bar display settings.
    * **Spanish:** Fixed errors and added missing strings in `Localizable.xcstrings`.
    * **Additional Updates:** Korean (ko), Italian (it), and Dutch translations have been updated with missing entries.

### New Contributors
* @SeBr28 made their first contribution in https://github.com/stonerl/Thaw/pull/290
* @wizaard88 made their first contribution in https://github.com/stonerl/Thaw/pull/294

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.11...1.2.0-rc.1

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.11] - 2026-03-15

Hello everyone,

this is beta.11 which mainly updates translations and fixes some issues with disappearing icons.

### Menu Bar Reliability & Performance
This beta focuses on resolving issues with third-party menu bar items becoming "blocked" or invisible, alongside performance optimizations to reduce interaction latency.

### Improvements & Fixes

* **Menu Bar Recovery:** Fixed a critical issue where third-party items (like SwiftBar) could become permanently invisible by getting stuck at off-screen coordinates.
* **Smart Relocation:** Removed bundle ID pinning to ensure new menu bar items are automatically moved to the visible section instead of being blocked in hidden sections.
* **Termination Cleanup:** The app now automatically restores items stuck in a "blocked" state (x=-1) to the visible section upon quitting.
* **Move Validation:** Added background safeguards to detect and recover items that fail to move correctly into hidden sections.
* **Reduced Latency:** Optimized click interactions by removing redundant window lookups, eliminating unnecessary Window Server IPC round-trips.

### Localization

* **Updated:** Russian, Traditional Chinese, Simplified Chinese, Brazilian Portuguese, French, and German.

### New Contributors
* @IraXu made their first contribution in https://github.com/stonerl/Thaw/pull/269

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.10...1.1.99-beta.11

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.10] - 2026-03-13

Hello everyone,

This beta focuses on modernizing the **Thaw Bar** visual experience to align with the latest macOS design language and significantly improving memory management during display changes.

### New

#### Thaw Bar & Visuals

- **Hover Highlights**: Added a subtle rounded-rectangle background highlight when hovering over items in the Thaw Bar (IceBar).

### Changed

#### Thaw Bar & Visuals

- **Adaptive Styling**: Highlight colors now derive from actual menu bar brightness for perfect integration across all system appearances.
- **Modern Geometry**: Increased the hover backdrop corner radius from 4pt to 16pt to better match macOS 26's design language.
- **Improved Interaction**: Increased backdrop opacity and implemented `NSTrackingArea` in `IceBarItemClickView` for more reliable mouse enter/exit detection.

#### Memory & Performance

- **Wallpaper Optimization**: The app now skips periodic wallpaper captures when `showsMenuBarBackground` is enabled to reduce memory overhead.
- **Aggressive Cleanup**: Added logic to clear stored wallpapers, `windowImage`, and `averageColorInfo` when panels are hidden or displays are changed.

#### Permissions & Localization

- **Privacy Controls**: Screen recording permissions are now checked before enabling tooltips or search features; relevant controls are hidden if permissions aren't granted.
- **I18n**: Updated the **German** translation.

### Fixed

#### Thaw Bar & Visuals

- **Refined Sizing**: Added vertical padding to the hover backdrop so it no longer extends the full height of the menu bar, matching the Ice icon's native appearance.

#### Memory & Performance

- **Display Stability**: Fixed memory growth issues by cleaning up caches for disconnected displays, specifically `menuBarHeightCache` and `applicationMenuFrameCache`.
- **Leak Fixes**: Resolved a notification observer leak in the Search Panel and improved the `close()` routine to release all retained states.

### New Contributors
* @weihaog1 made their first contribution in https://github.com/stonerl/Thaw/pull/263

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.9...1.1.99-beta.10

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.9] - 2026-03-11

Hello everyone,

here is beta 9, and we hopefully have finally fixed the random icon shuffling.

### New

**URL Scheme Integration**
* Registered `thaw://` URL events for external tools (like Raycast) and added support to handle Apple Events.
* Added CFBundleURLTypes to fully implement URL scheme handling for specific actions.

### Improvements & Fixes

**Startup & Layout Stability**
* Introduced a startup settling period to suppress restore operations during login.
* Prevented the "icon parade" consisting of 10–15 seconds of continuous icon shuffling caused by app launch notifications.
* Prevented a race condition during app restarts that could reverse icon order by stopping concurrent cache calls from saving the incorrect order.
* Prevented multiple concurrent settling tasks from accumulating on setup re-entry by properly tracking and cancelling in-flight tasks.
* Ensured user-initiated layout resets immediately end the settling period.
* Fixed a bug where different apps sharing the same icon were conflated into a single logical item.
* Resolved issues where clicking triggered the wrong item or caused auto-hide to twitch by comparing the `instanceIndex` to differentiate items.

**Visual & UI Refinements**
* Aligned the control item hover background.
* Fixed an issue where `isManuallyHidingApplicationMenus` could get stuck if a hide action failed.

### Under-the-Hood

**Performance**
* Optimized menu bar height retrieval with a new caching mechanism to fix cursor sweep IPC floods.
* Ensured stale menu bar height caches are cleared on reset.

**Architecture**
* Removed redundant `Sendable` conformance that is already implicitly synthesized by the Swift compiler.

**Localization**
* Added a new Japanese translation and updated the Italian translation.

### New Contributors
* @Tsingv made their first contribution in https://github.com/stonerl/Thaw/pull/241
* @alinco8 made their first contribution in https://github.com/stonerl/Thaw/pull/253
* @exsesx made their first contribution in https://github.com/stonerl/Thaw/pull/256

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.8...1.1.99-beta.9

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.8] - 2026-03-01

Hello everyone,

This new beta hopefully fixes the issues of shuffling icons that where introduced with beta.6 & beta.7

### New

* **Advanced Reset Options:** Added a new 'Reset' section in Advanced Settings that allows users to reset all settings to their default values.
* **Reset Confirmation:** Includes a confirmation dialog to prevent accidental resets.
* **Screen Sharing Support:** Added `SSMenuAgent` (Screen Sharing) to the immovable items list to prevent "item response timeout" errors and unnecessary retries.

### Improvements & Fixes
#### Restoration Reliability:
* **Identity Tracking:** Updated the restoration logic to track item tags (namespace and title) rather than window IDs to accurately detect app restarts and prevent random icon movement.
* **Shuffle Prevention:** Added a base identifier fallback to handle apps that change their instance index after a restart, preventing icon shuffling and duplicates.
* **Infinite Loop Fix:** Resolved a bug where an infinite restoration loop occurred if items were already in their correct positions.
* **Multi-Icon Handling:** Improved reliability by skipping restoration for multi-icon apps and indexed items that handle their own positioning.

#### Visual & UI Refinements:
* **Overlay Logic:** The overlay now defaults to a higher drawing level for better visibility, only drawing behind icons when "Show menu bar background" is enabled.
* **Frame Updates:** Fixed an issue where the overlay panel failed to redraw when the frame changed.
* **Auto Layout:** Resolved vertical constraint ambiguity for control items to ensure consistent UI alignment.

#### Under-the-Hood:
* **Architecture:** Centralized all default values and reset logic into a unified namespace for better maintainability.
* **Circular Dependencies:** Extracted `RehideStrategy` and `SectionDividerStyle` enums into standalone files to improve project organization.
* **Project Maintenance:** Updated Xcode recommended settings and applied global code formatting.

### Localization
* Updated Indonesian and German translations.

### New Contributors
* @musanmaz made their first contribution in https://github.com/stonerl/Thaw/pull/214
* @William-Laverty made their first contribution in https://github.com/stonerl/Thaw/pull/221
* @coygeek made their first contribution in https://github.com/stonerl/Thaw/pull/238

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.5...1.1.99-beta.8

## [1.1.99-beta.5] - 2026-02-24

Hey everyone,

This beta release focuses on improving the reliability of menu bar item placement and optimizing internal caching mechanisms for better system performance.

### New

* **Layout Persistence**: Implemented functionality to restore menu bar items to their saved sections.

### Improvements & Refinements
* **Enhanced PID Caching**:
    * Improved the efficiency and reliability of the `SourcePIDCache`.
    * Optimized `MenuBarItemService` to handle PID cache updates and cleanups more effectively.
    * Refined and renamed the negative cache reset logic for better clarity and performance.
* **Memory Management**: Added `autoreleasepool` to the cache cleanup process (`performCleanup`) to ensure better memory handling during background tasks.
* **Event Accuracy**:
    * Fixed a bug where clicking visible section items would incorrectly trigger the hidden section to reopen because window bounds were stale.
    * Now queries fresh bounds from the Window Server and rebuilds the lookup immediately before checking click locations in `handleShowOnClick`.

### New Contributors
* @FormalSnake made their first contribution in https://github.com/stonerl/Thaw/pull/210

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.4...1.1.99-beta.5

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.4] - 2026-02-23

Hello everyone,

this beta contains more performance and stability improvements contributed by @7a6163, fixes some newly discovered bugs and refines the overall UX.

### New Features:

* **Mission Control Integration:**
    * The menu bar overlay now hides instantly during Mission Control and App Exposé for a seamless system transition.
    * Implemented an invisible "probe" window and high-frequency timer to reliably track system-wide window transformations.
* **Enhanced Search Window:**
    * Added a magnifying glass icon and clickable edit buttons to the search panel bottom bar.
    * Improved keyboard handling: pressing `Esc` now clears the search field or closes the window if the field is empty.
    * Search results now feature a periodic refresh loop to keep animated icons, like sync spinners, live while the panel is open.
* **Advanced Customization:**
    * Added a configurable "Icon refresh rate" slider (1–30 fps) to Advanced settings, allowing users to tune the live refresh interval.
    * The application now persists and restores specific item orders per-section for more reliable layout management.

### Improvements & Fixes:

* **Performance & Battery Life:**
    * Rewrote the transparency check engine to read alpha bytes directly from memory, eliminating constant allocations during the refresh loop.
    * Reduced interaction latency by 100-500ms when clicking Ice Bar items by skipping redundant input pause polling.
    * Moved initial cache preloading to background tasks to ensure smoother UI transitions in the settings and search panels.
* **Menu Bar Stability:**
    * Fixed a race condition that could cause missing menu bar items after a drag operation.
    * Improved stability for external drags and suppressed caching during active move operations to prevent layout flickering.
* **Bug Fixes & Maintenance:**
    * Removed debug log spam from computed properties that were evaluated dozens of times per render pass.
    * Excluded internal control items from image captures to eliminate unnecessary failure and retry cycles.
    * Updated the Sparkle framework to version 2.9.0 for improved update reliability.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.3...1.1.99-beta.4

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.3] - 2026-02-22

Hello everyone,

This beta release introduces significant performance optimizations (big THANKS goes out to @7a6163) to reduce CPU impact and energy consumption, alongside new customization options for multi-display setups and menu bar styling.

### New

* **Per-Display Settings**: You can now toggle "Always show hidden items" and the "Thaw Bar" for specific monitors.
* **Advanced Appearance**:
    * Added horizontal margin controls (left and right) for the menu bar shapes.
    * New menu bar icon option: Vertical chevrons (up/down) are now available as a section divider.
* **Dynamic Wallpapers**: Improved support for dynamic system backgrounds and third-party wallpaper apps (like Motiondesk), eliminating the "black gap" issue by compositing layers correctly.
* **Interaction Refinement**: "Show on click" and "Double-click for always-hidden" are now separate toggles for finer control over how you interact with hidden sections.

### Performance & Efficiency
* **CPU Optimization**: Drastically reduced WindowServer queries and mouse event overhead by implementing a height cache for the menu bar.
* **Energy Savings**: Throttled mouse events and debounced notifications to minimize system wakeups and improve battery life.
* **Instant Ice Bar**: The Ice Bar now reveals instantly using cached data. Additionally, animated icons (like sync spinners) now stay live while the panel is open.

### Improvements & Fixes
* **Reliability**: Fixed a potential hang or crash in event handling related to `CheckedContinuation` double-resumes.
* **Tooltips**: Improved positioning accuracy by re-reading window bounds after the display delay to ensure they appear in the correct spot.
* **UX**: The main icon is now excluded from triggering secondary context menus to prevent accidental activations.
* **Localization**: Updated and expanded German translations.

### New Contributors
* @camguillory made their first contribution in https://github.com/stonerl/Thaw/pull/168

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.2...1.1.99-beta.3

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.2] - 2026-02-20

Hello everyone,

This beta focuses on performance optimizations for users with many menu bar items and adds a positioning feature for hotkey users.

### New

* **IceBar at Mouse Pointer:** Added the `iceBarLocationOnHotkey` setting to allow users to override the IceBar's position when triggered via hotkey.
* **Dynamic Positioning:** Updated `IceBarPanel` to center at the mouse pointer (X and Y) when the hotkey override is active, while maintaining standard positioning for other activation methods.

### Performance Improvements
* **Batch Resolution:** Implement batch creation of `WindowInfo` objects in `MenuBarItem` to reduce expensive WindowServer round-trips.
* **Optimized PID Caching:** Refactor `SourcePIDCache` to perform a single batch AX traversal when a cache miss occurs, instead of redundant per-window scans.
* **Concurrency Control:** Add `scanLock` to `SourcePIDCache` to prevent concurrent AX traversals when resolving multiple windows.
* **Image Cache:** Improved LRU tracking efficiency within the image cache.

### Fixed

* **Sticky Tooltips:** Fix a bug where tooltips remained on screen after hiding the IceBar.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.99-beta.1...1.1.99-beta.2

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.99-beta.1] - 2026-02-19

Hello everyone,

This beta introduces features for managing complex menu bars, including custom naming for items, better handling of duplicate icons (like multiple OneDrive accounts), and a new custom tooltip system.

### New

* **Custom Item Naming**: You can now rename any menu bar item via **Cmd+E** in the search panel.
* **Persistent Custom Names**: Custom names are stored in `UserDefaults` so they survive app restarts.
* **Multi-Instance Support**: Added an `instanceIndex` to uniquely identify and track multiple icons from the same application, such as multiple accounts for the same service.
* **Advanced Tooltip System**:
    * Replaced the system tooltip mechanism with a custom `NSPanel`-based tooltip for full control over timing and style.
    * Added a "Tooltip delay" slider (0–1s) in Advanced Settings.
    * Added an option to show tooltips for items directly in the system menu bar.

### Improvements & Fixes

* **Smart Rehide Logic**:
    * Sections will no longer auto-hide if the mouse is hovering inside the menu bar or the IceBar.
    * The "Thaw" icon is now protected from being moved into hidden sections to ensure it remains accessible.
* **Persistence Fixes**:
    * Removed `windowID` from persistence keys for non-system items, as these IDs change every launch.
    * Added fallbacks for helper processes (like Little Snitch) to ensure they are identified by bundle ID or process name rather than a random UUID.
* **Performance & Reliability**:
    * Optimized image updates with debounce and deduplication.
    * Throttled mouse events to reduce CPU usage.
    * Serialized temporary show operations using `@MainActor` to prevent race conditions.
* **UI Tweaks**:
    * Suppressed AutoFill popovers on search and rename text fields.
    * Improved tooltip behavior to prevent interference between different UI controllers.

### Localization

* Added **Brazilian Portuguese (pt-BR)** localization.
* Added **Russian (ru)** localization.
* Updated **Thai** and **Italian** translations.

### New Contributors
* @MarcoTerzulli made their first contribution in https://github.com/stonerl/Thaw/pull/132
* @dyxushuai made their first contribution in https://github.com/stonerl/Thaw/pull/136
* @afuno made their first contribution in https://github.com/stonerl/Thaw/pull/139
* @mrclrchtr made their first contribution in https://github.com/stonerl/Thaw/pull/156
* @josericardo-fo made their first contribution in https://github.com/stonerl/Thaw/pull/152

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.1.0...1.1.99-beta.1

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.1.0] - 2026-02-17

**Breaking the Ice**

Hello everyone,

Thaw's first major update is here! Out of the gate, I have to thank all of you who gave Thaw a shot, reported bugs and feature requests, and helped to test. I'm really overwhelmed by the response.

> [!IMPORTANT]
>Due to essential internal changes in how Thaw manages menu bar items, your current icon positions will be reset to "Always Visible." I sincerely apologize for the inconvenience, but this manual re-adjustment is unavoidable to ensure future stability.

### Localization Support (100% Completion)
Thaw is now fully localized in 12 languages. A massive thank you to our community contributors who made this possible:

* **Chinese (Simplified):** by @picpo
* **Chinese (Traditional):** by @7a6163
* **Dutch:** by @SeBr28
* **French:** by @UYTR5
* **German:** by @Mutzki13
* **Hungarian:** by @johnnybakucz
* **Indonesian:** by @volcbs
* **Italian:** by @zichichi
* **Korean:** by @yurihan
* **Spanish:** by @diazdesandi
* **Thai:** by @priesdelly

### Key Changes & Fixes

#### New Interactions & UI Polish
* **Double-Click Gesture:** You can now double-click directly on the menu bar to reveal the "Always Hidden" section.
* **Instant UI Refresh:** Menubar shapes (split/full) now update immediately when configuration changes, removing the previous 30-second delay.
* **Refined Tooltips:** Updated "Show on click" instructions to explicitly guide users on the new double click interaction.

#### Display & Layout Improvements
* **Ultrawide Monitor Fix:** Resolved a specific issue where items from the primary display were incorrectly included in calculations for external monitors. This previously caused "Always Hidden" items to appear incorrectly on the left side of ultrawide screens.
* **Thaw Bar Scaling Fix:** Resolved rendering issues by capping item height and clamping the menu bar content height to ensure a consistent appearance across different display scales.
* **Intelligent Multi-Monitor Support:** Thaw now detects the active menu bar for each screen and hides the app menu when items would otherwise overflow the screen edge.
* **Advanced Notch Detection:** Improved accuracy using `auxiliaryTopLeftArea` and added a new option to enable the Thaw Bar specifically for displays that feature a hardware notch.

#### Performance & Cleanup
* **CPU Optimizations:** Reduced overhead by debouncing image cache updates, adding polling delays, and skipping background work when panels are hidden.
* **Simplified Settings:** Removed the redundant "temporary item delay" setting as the smart rehide logic now handles these transitions automatically.

### New Contributors
A special thank you to everyone who contributed code, translations, or documentation to this release:

* @UYTR5 made their first contribution in https://github.com/stonerl/Thaw/pull/45
* @7a6163 made their first contribution in https://github.com/stonerl/Thaw/pull/47
* @diazdesandi made their first contribution in https://github.com/stonerl/Thaw/pull/48
* @Mutzki13 made their first contribution in https://github.com/stonerl/Thaw/pull/52
* @picpo made their first contribution in https://github.com/stonerl/Thaw/pull/58
* @yurihan made their first contribution in https://github.com/stonerl/Thaw/pull/68
* @priesdelly made their first contribution in https://github.com/stonerl/Thaw/pull/77
* @volcbs made their first contribution in https://github.com/stonerl/Thaw/pull/80
* @p-linnane made their first contribution in https://github.com/stonerl/Thaw/pull/101
* @zichichi made their first contribution in https://github.com/stonerl/Thaw/pull/111
* @johnnybakucz made their first contribution in https://github.com/stonerl/Thaw/pull/116
* @mittal-gunjit made their first contribution in https://github.com/stonerl/Thaw/pull/123

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.0...1.1.0

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat.

* GitHub Sponsor: https://github.com/sponsors/stonerl
* Patreon: https://www.patreon.com/c/stonerl

## [1.0.1-beta.8] - 2026-02-15

Hello everyone,

This will be the final beta before we release version `1.1.0`. This update focuses on optimizing background performance and adding display support for modern MacBook hardware.

### Changes
#### New Features
* **Notched Display Support**: Added a new option to use the Thaw Bar exclusively on notched displays.

#### Improvements & Fixes
* **Performance Optimization**: Reduced CPU overhead by skipping expensive timer work when panels are not visible.
* **Refined Rehide Logic**: Simplified the rehide system by removing the temporary item delay setting, as the smart rehide logic now better handles user activity and open menus.
* **Setup Updates**: Refined the Homebrew installation instructions in the README.

#### Localization
* **Traditional Chinese**: Received further translation updates.
* **German**: Received further translation updates.

### New Contributors
* @p-linnane made their first contribution in https://github.com/stonerl/Thaw/pull/101

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.1-beta.7...1.0.1-beta.8

#### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.1-beta.7] - 2026-02-14

Welcome to **beta.7**! This update focuses heavily on under-the-hood performance improvements, multi-monitor stability, and refining the overall feel of the app to make interactions smoother.

A huge thank you to everyone contributing translations and reporting bugs!

### Changes

#### Performance
* **Faster Restarts:** Added a disk cache for images, meaning Thaw will boot up and restore your layout much faster.
* **Reduced Background Usage:** We've heavily optimized the image cache to debounce and cancel redundant updates, significantly cutting down on background processing.
* **Smoother Dragging:** Refactored the move logic to remove unnecessary "nudges" and simplified item targeting by using the center of the items.

#### UI & Interaction Refinements
* **Menu Bar Interaction:** You can now double-click the "Always-Hidden" section when in "Show on click" mode.
* **Context Menus:** Added SF Symbol icons to all context menus (including the status item and menu bar right-clicks).
* **No More Ghosting:** Replaced SwiftUI shadows with native `NSPanel` shadows to eliminate visual artifacts/ghosting when the Ice Bar is hidden.
* **Flicker Prevention:** Added a 500ms grace period to stop the Ice Bar from flickering right after being shown.
* **Smart Search Panel:** The Menu Bar Search panel now automatically closes when it loses focus.
* **Warning:** Implemented a new warning that notifies you when macOS system settings are hiding your section dividers.

#### Multi-Monitor & Stability Fixes
* **Notch & Space Awareness:** Improved the app menu hiding logic to properly account for screen notches and limited space across different monitors.
* **Layout Race Condition:** Fixed a bug during layout resets by ensuring background tasks finish completely before the cache refreshes.

#### Localization
Our community translators are amazing!
* 🇫🇷 **French**, 🇩🇪 **German** & 🇨🇳 **Simplified Chinese** translations are now 100% complete!
* Added and updated 🇮🇩 **Indonesian**, 🇰🇷 **Korean** and 🇹🇼 **Traditional Chinese**.
* Updated 🇪🇸 **Spanish** localization.

### New Contributors
* @yurihan made their first contribution in https://github.com/stonerl/Thaw/pull/68
* @priesdelly made their first contribution in https://github.com/stonerl/Thaw/pull/77
* @volcbs made their first contribution in https://github.com/stonerl/Thaw/pull/80

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.1-beta.6...1.0.1-beta.7

#### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.1-beta.6] - 2026-02-10

### New

#### Expanded Localization:
- Simplified Chinese (zh-Hans) translation by @picpo
- French localization is now 100% complete.
- Improved translatability for various labels.

#### Enhanced Diagnostics:
- High-priority system messages are now written to both the console and diagnostic log files to assist with troubleshooting.

### Improvements & Fixes
#### System Reliability & Self-Healing:
- Implemented a health check and recovery system for HID events and event taps; the app now automatically detects and resets if system monitors become stuck or invalidated.
- Added a 5-second timeout to internal semaphores to prevent the app from permanently disabling input if a task is delayed or lost.

#### Menu Bar & Multi-Monitor Logic:
- Hot Corner Protection: Adjusted synthesized drag events to stay 5 pixels from the top of the screen, preventing accidental activation of macOS Hot Corners.
- Active Screen Targeting: On multi-monitor setups, the hidden section and Ice Bar now only appear on the monitor with the active menu bar.
- Position Verification: Added a polling loop and post-move verification to ensure items actually reach their destination and stabilize before interaction.
- Improved rehide detection for apps with non-standard popup windows using a 2-second grace interval and window scanning.

#### Ice Bar & Layout Stability:
- Icon Scaling: Icons in the Ice Bar now scale to fill the available height, preventing them from appearing too small on large displays.
- Show Desktop Fix: The Ice Bar now remains stationary and visible during "Show Desktop" gestures.
- Layout Refresh: The layout pane now correctly refreshes new items even if the Settings window was already open.
- Persistence: Added logic to automatically relocate items back to their original sections if an app quits or relaunches unexpectedly.

#### Image Cache:
- Reduced the blacklist cooldown from 5 minutes to 30 seconds for faster recovery of transient items.
- Cached images are now preserved for items with recent capture failures to prevent empty icons.
- Added deduplication to prevent duplicate window reports during move operations.

### New Contributors
* @Mutzki13 made their first contribution in https://github.com/stonerl/Thaw/pull/52
* @picpo made their first contribution in https://github.com/stonerl/Thaw/pull/58

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.1-beta.5...1.0.1-beta.6

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.1-beta.5] - 2026-02-09

This beta focuses on bringing Thaw to a global audience with extensive localization support and refinements for macOS 26 stability.

### Localization

- French Support by @UYTR5
- German Support by @Mutzki13
- Spanish Support by @diazdesandi
- Traditional Chinese by @7a6163

Project-Wide Localizability: Refactored the codebase to ensure all user-facing strings in AppKit and SwiftUI components are localizable.

### Improvements & Fixes
#### Enhanced Image Caching:

- Raised the maxCacheSize from 50 to 200 to prevent icons from silently disappearing for power users.
- Optimized LRU eviction to skip items in currently displayed sections, preventing capture-then-evict cycles.
- Improved logging to track the full LRU order for better debugging.
- Notched Display Awareness: Added a getMenuBarHeightEstimate() helper with a three-tier fallback (live query, cached value, or notch-aware default) to prevent icon clamping issues on MacBooks.
- Ultra-Wide Monitor Fix: Implemented chained 9,999pt spacers to ensure hidden items are pushed fully offscreen on displays wider than 5,000 points.

#### Watchdog & Stability:

- Increased the watchdog timer to 6 seconds during layout drags to prevent premature cursor restoration.
- Added logic to reset the layout UI automatically after a watchdog timeout.
- Restored millisecond/microsecond cases in timeouts to satisfy linter requirements.
- Temporary Item Logic: Added a grace period to prevent temporary menu items from rehiding instantly when window layer detection fails.

#### Diagnostics

- New Logging Pipeline: Added a user-facing toggle in Advanced settings to enable diagnostic logging for the menu bar item cache pipeline.
- Finder Integration: The "Show Log Files in Finder" button and latest log filenames now remain visible whenever logs exist on disk.

### New Contributors
* @UYTR5 made their first contribution in https://github.com/stonerl/Thaw/pull/45
* @7a6163 made their first contribution in https://github.com/stonerl/Thaw/pull/47
* @diazdesandi made their first contribution in https://github.com/stonerl/Thaw/pull/48

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.1-beta.4...1.0.1-beta.5

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.1-beta.4] - 2026-02-08

> [!IMPORTANT]
>Due to essential internal changes in how Thaw manages menu bar items, your current icon positions will be reset to "Always Visible." I sincerely apologize for the inconvenience, but this manual re-adjustment is unavoidable to ensure future stability.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.1-beta.3...1.0.1-beta.4

## [1.0.1-beta.3] - 2026-02-07

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.1-beta.2...1.0.1-beta.3

## [1.0.1-beta.2] - 2026-02-06

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.1-beta.1...1.0.1-beta.2

## [1.0.1-beta.1] - 2026-02-05

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.0...1.0.1-beta.1

## [1.0.0] - 2026-02-05

**The Big Thaw**

Hello everyone,

Earlier than expected, but here is the first stable release of Thaw. I hope that all bugs, that surfaced during the beta releases, are fixed now.

### Overview

### Fixed

- Fixed a soft lock, when the chevron section dividers where enabled and a user would move the chevron for the hidden section into the always-hidden section #11.
- Fixed an issue where menubar clicks would not be recognized by Thaw anymore.

### Known issues
Bug #1 is still not fixed and needs further investigation. If you are on macOS 14/15, continue using Ice for now. If you are satisfied with the default settings in Thaw and don't use the Thaw bar (floating bar) you should be good to go, though.

A big thank you to all who helped to test and wrote me encouraging messages, @BillChirico who convinced me to go forward with the fork, and of course @jordanbaird, for creating Ice in the first place.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.0-beta.4...1.0.0

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.0-beta.4] - 2026-02-03

Hello everyone,

It feels like groundhog day 😁, a new release. This is the fourth and most likely final beta release of Thaw. If you have set the update channel to `Development` in Thaw now is a good time to switch back to `Stable`.

This release primarily addresses bug-fixes for macOS 14/15 and should finally resolve #1.

### New

- Double-clicking the Thaw icon now reveals the always hidden section.

### Changed

- The settings importer now only shows up when old Ice settings are detected.

### Fixed

- On macOS 14/15 temporary icons should now show up again when the Thaw icon is enabled.
- Rehiding temporary icons on macOS 14/15 do not trigger the "Apple Menu" anymore.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.0-beta.3...1.0.0-beta.4

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.0-beta.3] - 2026-02-02

Hello everyone,

A new day, a new beta :grin:. This is the third beta release of Thaw. The main focus for this was UI polish and minor bug fixes.

### Changed

- The Menubar Appearance Editor is now again a pop-over window and automatically focused.
- Thaw now restarts itself when a new display is connected to refresh its state.
- All remaining Ice UI strings have been removed.
- The "Check for updates automatically" window is now a modal inside the settings app.
- The default Icon for Thaw in the menu bar is now the Ice Cube.

### Fixed

- The importer now correctly imports the Hotkey bindings from Ice.
- New icons now always show up in the visible section (see #4)
- Possibly fixes #1, but that needs to be tested since I cannot reproduce the issue.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.0-beta.2...1.0.0-beta.3

### Revamped Menubar Appearance Editor
For some reason, in Ice, this was reverted to a normal window. Here is the restored pop-over.

<img width="50%" height="50%" alt="Menubar Appearance Editor" src="https://github.com/user-attachments/assets/a0fa9b52-336a-4684-acbb-274ca0398251" />

### New Auto-Update Request
In Ice, the update request window did not show up correctly in certain cases. The request is now part of the settings window and shows up on the first start of the settings window.

<img width="50%" height="50%" alt="Update Request" src="https://github.com/user-attachments/assets/d3e2f5da-21d6-47a7-9c96-a9903e6c76c9" />

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.0-beta.2] - 2026-02-01

Hi everyone,

This is the second beta release of Thaw. It mainly includes some cleanups since I forked but also some bug fixes and enhancements.

### New

- New Icon based on the original.
- Added `Command + ,` to quickly open settings directly from the search window.
- Added an Importer for Ice settings.

### Fixed

- Fixed some issues with the timed and smart rehide strategy.
- Fixed an issue where auto-hiding the menubar on external monitors would not show the hidden section or floating bar.
- Fixed an issue where the cursor would suddenly disappear.

### Known issues
- There are still some issues left with the timed and smart rehide in multi-monitor setups.

**Full Changelog**: https://github.com/stonerl/Thaw/compare/1.0.0-beta.1...1.0.0-beta.2

### Settings Import
You can now import your old settings from Ice on first start. If you currently use beta 1 you should also see the permissions window to import the settings. But you might need to restart Thaw since there are already exiting settings in place. Only tested with Ice settings from version `0.11.13-dev.2`.

<img width=50% height=50% alt="Import Settings" src="https://github.com/user-attachments/assets/69b0748d-c5d4-44d6-acbf-26dfe4384893" />

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl

## [1.0.0-beta.1] - 2026-01-30

Hi everyone,

This is the initial release to get things going. There will be more beta release in the future to fix some of the bugs that where present in Ice and are therefore present in Thaw.

I currently don't have an ETA for a stable release. Furthermore, I won't work on new features as of now, since my primary focus is on fixing bugs. If you find any, please do not hesitate to report them.

### Fixed

#### This release mainly addresses the following issues:

- Fix menu bar items not displaying when "Displays have separate spaces" is disabled on macOS 26 (Tahoe).
- Fix crashes on macOS 26 (Tahoe).
- Reduce high memory usage and memory leaks, especially in multi-monitor setups.
- Reduce UI flicker on about page when interacting with control elements.

### Known issues

**Full Changelog**: https://github.com/stonerl/Thaw/compare/ed5c972...690f6c3
- Smart and timed menu bar re-hiding does not function properly, especially in multi-monitor setups.
- Still uses the old Ice icon.

### Updates
If you want to get future development updates, set the Update channel to `Development` in the about section.

<img width=75% height=75% alt="Updates" src="https://github.com/user-attachments/assets/890e0020-3707-482b-9201-23df9694f658" />

### Donations

If you find Thaw useful and want to support its further development, consider throwing a coin in my hat: https://github.com/sponsors/stonerl
