# Tabs

In macOS a tab is a window. A Finder window with three tabs is three windows, of which one is on screen. Glazier has to show one tile for the three.

## The rule

**A window that is off screen and on no Space is not listed.** A background tab is exactly that, so only the tab in front is left. Nobody has to work out which tabs belong together, and macOS has no call that would say it.

- **There is no exception for a minimised window or a hidden app, and there must be none.** The tab in front keeps its Space in both cases and is listed. The others have none, and would each come up as a window. See docs/research/window-tracking-facts.md "Only the tab in front has a Space".
- **Frames, titles and tab bars are not asked.** Snapping puts windows at the same frame all the time, titles repeat, and a tab bar cannot be read in full screen. A rule built on them hides real windows, and a hidden window is the worst mistake: the user cannot get to it.
- **An empty answer about Spaces is checked first,** because a failed read looks the same. See docs/window-tracking/spaces-and-visibility.md "An empty answer is not a verdict".

`PhantomWindowDetector.isPhantom` is the rule. `WindowEventReducerTabTests` holds it to the orders of events macOS was seen to send.

## What a switch looks like

The tab that goes to the back leaves the Space and the one that comes forward joins it. The two halves come in either order. Mostly they are less than a tenth of a second apart, and up to a quarter of a second was seen.

- **A tab that is known** is listed again the moment it joins. If its app is in front, it also moves to the front of the focus order at once: until the app has named it, the order would point at the tab that was left, and a snap would hit another window.
- **A tab nobody has seen in front yet** is unknown, since a sweep only goes through Spaces. Its joining starts the search for it.
- **A new tab** is the same, with a create event before it. It does not move the focus order by being born. Its app names it.
- **A tab that is gone to the back before it was found** is remembered (`pendingSpaceRemoval`), because the answer about its Space can be old.

## What it costs

**Between the leave and the moment the next tab is found, the window has no tile.** For a new tab that took some 220 to 250 ms in AltTab's captures. A switcher opened just then lacks the window, and a snap can hit the window used before. That is accepted. If it ever gets in the way: keep the old tab listed for up to 0.7 seconds after a window of its app was created. That needs no groups.

A closed background tab is noticed like any other window (docs/window-tracking/discovery.md "When a window is gone"). One that is dropped by mistake was hidden anyway, and is found again when the user goes to it.

## Who has to know of tabs all the same

- **`SnapHistory`:** a snap is noted under the tab that was in front. Another tab of the window takes it over when its frame is the same and the noted one is in the background now.
- **`SwitcherSelection`:** W closes one tab, and the next one comes up as a new tile of the same app in the same place. It takes the selection over. Until it is there, for at most 0.7 seconds, no command goes to the tile that is selected meanwhile.
- **Pictures:** a background tab cannot be captured (docs/window-tracking/captures.md "Which call takes the picture"). A tab that comes forward shows its old picture until the new one lands.
