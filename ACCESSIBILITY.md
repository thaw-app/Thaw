# Accessibility

Thaw should work for people who use VoiceOver, Voice Control, a keyboard instead of a pointer, or the display settings in System Settings > Accessibility. This page says what Thaw supports today, what we know doesn't work yet, and how to tell us about a problem.

It describes Thaw 3 on macOS 27. Thaw 2, for macOS 15 and 26, hasn't been checked against it.

## What Thaw supports

### VoiceOver

- **Menu bar search.** Each result is a button, and the highlighted one is announced as selected. When the arrow keys, Page Up, Page Down, Home, End or Tab move the highlight, VoiceOver reads the new row. It also reads the number of results as they change.
- **Thaw Bar.** Each item has a name, is announced as a button, and has **Click**, **Right-click** and moves to the left or right, or up and down in a vertical bar, in VoiceOver's actions menu. Items in an open folder have no moves. An app's items are named apart, such as iStat Menus: CPU. While VoiceOver or Switch Control is on, Thaw doesn't cover the menu bar to refresh pictures.
- **The right-click pane.** A right click on Thaw's icon opens it. Each app reads its name and section, and its moves to other sections are in VoiceOver's actions menu. An app macOS keeps in place says why. Section titles are headings, and where a moved app went is read out. As a sidebar, each section's header is a button that says whether its card is open and how many apps it lists, and folds or opens the card. The bar under the cards reads Thaw's name and holds the list switch, **Settings**, **More** and the pin; **More** says when an update is waiting.
- **Layout window.** Each item row is a button that reads its section, and the selected rows are announced as selected. Typing in the filter field reads how many items match.
- **Layout bars.** Each item is a button. An item you can move has its moves in VoiceOver's actions menu, including moves inside its group. Until you press **Edit**, the items are read as dimmed and offer no moves.
- **Headings.** Section titles in Settings and the section headers in the Layout window are marked as headings, so the VoiceOver rotor can jump between them.
- **Announcements.** Some results are read out without moving focus: where moved items went, in Settings > Layout and the Layout window, and the outcome of backups, repairs and resets in Settings > Troubleshooting.

### Keyboard

The item list in the Layout window (**Pop Out Editor** in Settings > Layout) works without a pointer:

| Keys | What they do |
|---|---|
| Up Arrow, Down Arrow | Select the previous or next item. Hold Shift to extend the selection. |
| Page Up, Page Down | Move the selection a page at a time. |
| Home, End, or Command-Up Arrow, Command-Down Arrow | Select the first or last item. |
| Option-Left Arrow, Option-Right Arrow | Move the selected items one place along their section. |
| Option-Up Arrow, Option-Down Arrow | Move the selected items to the section above or below. |
| Command-1, Command-2, Command-3 | Move the selected items to Visible, Hidden or Always Hidden. |
| Return | Open the item's menu, the same one a right click opens. |
| Space | Open the item's editor. |
| Command-A | Select all items. |
| Command-Z, Shift-Command-Z | Undo or redo a move. |
| Escape | Clear the filter, then close the window. |

On Layout's bars the arrow keys, Home and End move between items, also before you press **Edit**. While editing, Option with an arrow key and Command-1, Command-2 and Command-3 move the focused item, not the selection, Command-Left Arrow and Command-Right Arrow go to the first or last item, Command-Z and Shift-Command-Z undo or redo a move, Shift-Option-Left Arrow and Shift-Option-Right Arrow move an item inside its group, Return or Space opens the item's inspector, and Shift-F10 or Control-Return opens its menu.

In a Thaw Bar opened with a shortcut or under VoiceOver, the arrow keys move the highlight, which shows the item's name after a moment. Return or Space opens the item, Option with an arrow key moves it unless it is in an open folder, and Shift-F10 or Control-Return opens its menu.

Menu bar search works the same way: the arrow keys, Page Up, Page Down, Home and End move the highlight, and Tab and Shift-Tab jump between sections. Return with no result to open outlines the search field in red.

In the right-click pane, Up Arrow and Down Arrow move between rows, Left Arrow and Right Arrow move the highlighted app to the section before or after its own, Return or Space runs the row, and Escape goes back from Profiles, then closes the pane. As a sidebar, the arrow keys also stop on each section's header, where Return or Space folds or opens the card, and end on the bar's buttons, where Return or Space on **More** opens its menu. While something is typed there, Return opens the highlighted app's item, or the only match's; among several matches it highlights the first, and with no match it outlines the search field in red.

### Display settings

- **Reduce Motion.** Animations are cut, or become a short fade where only opacity changes.
- **Reduce Transparency.** Glass surfaces become a solid material with a clearer edge.
- **Increase Contrast.** Glass surfaces and selections get stronger edges.
- **Differentiate Without Color.** In the Profiles list, the display picker and the swap bar, a selection also gets a bar or a ring, so it doesn't rely on color alone.

### Text size

**Text size**, in Settings > General, sets Thaw's text to Small, Default, Large or Extra Large in Settings, onboarding, search, the Layout window, the Thaw Bar and Thaw's other panels. Open windows change at once, and the rows and icons around the text grow with it.

### Time limits

Items you reveal don't have to hide again on a timer. In Settings > Visibility, **Hide items again** can be **Never**, **When I click elsewhere**, **When I switch apps**, or after a delay you set from 1 second to 5 minutes.

## Known limits

- Text size doesn't reach what macOS draws for Thaw: the menu bar, menus, alerts and the item names shown over the menu bar. The Widgets, Triggers and Scripts windows keep the system's size too. macOS Zoom, in System Settings > Accessibility > Zoom, works with all of them.
- Voice Control's Show numbers hasn't been tested on Thaw Bar items. With Native hiding, Thaw can cover the menu bar with a picture of itself while the Thaw Bar is open, and stops once Voice Control or Full Keyboard Access reads the Thaw Bar. That hasn't been tested with either yet. If a number is on the wrong menu bar item, close the Thaw Bar first.
- Full Keyboard Access hasn't been tested across all of Settings. Some custom controls may not be reachable with Tab.
- The focus ring can be hard to see on some custom menu bar appearances, because macOS draws the ring and Thaw's appearance settings change the colors behind it.
- macOS 27 draws the menu bar itself. Thaw's icon and the other items are drawn by macOS, so how VoiceOver reads them there is up to macOS. If it reads something wrong, tell us anyway: we can check whether Thaw can help and report it to Apple.

## Report a problem

Use the [accessibility form](https://github.com/thaw-app/Thaw/issues/new?template=4-accessibility.yml). Tell us what you were trying to do, what happened, and which accessibility features you use. You don't need to attach a log, and you never need to tell us about a disability or your health.

If the GitHub form is hard to use with your setup, describe the problem on [Discord](https://discord.gg/KDfWjWDnR4) instead.

## What to expect

Thaw is made by a small team, so treat these as targets.

- We aim to reply within 7 days.
- We aim to fix a problem that stops you from using Thaw within 30 days, and other problems within 90 days.
- When a fix depends on macOS, we say so, report it to Apple, and share a workaround if there is one.
- Accessibility reports don't need a log, and they aren't closed automatically for inactivity.

## For contributors

The [coding standards](docs/CODING_STANDARDS.md#accessibility) list the helpers to use for motion, contrast, selection and VoiceOver. The [pull request template](.github/pull_request_template.md) asks whether you tried the change with VoiceOver and with the keyboard alone.
