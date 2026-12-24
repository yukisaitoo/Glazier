# Spaces and what is on screen

For every window the engine keeps three facts from the window server: which Spaces it is on, whether it is on screen now, and whether it is minimised. From these it decides what the user would call a window at all. Wrong answers are costly in one direction only: a tile too many is a blemish, a hidden real window is gone. So wherever an answer is missing or doubtful, the window stays.

The numbers of the window server's events are in docs/research/window-tracking-facts.md "The window server names a change by number".

## A Space change is handled in two halves

macOS announces a Space change with a burst of notifications, and moves, creates and orders many windows while it lasts.

- **At once: which Space is current.** That is one question of about 0.1 ms, and the answer is right from the first notification on. Waiting for the burst to end left the current Space wrong for some 273 ms. A switcher opened in that time showed the Space the user had just left, and new windows were filed under it.
- **A quarter of a second after the last notification: everything per window.** While the burst runs, an early answer is wrong and would have to be asked for again.

**The first half must not redraw.** The switcher would be sorted by facts that are about to change, and the user would watch it reorder.

For half a second after each notification, window events are marked as part of the change, and the reducer discounts them. See docs/research/spaces.md "Window events around a Space change are discounted for half a second".

**A swipe that is let go too early** starts a change and ends where it began. The reducer cannot tell it from a real one. It asks again either way, and both end in the right state.

## What Glazier does differently from the fork

Its own switches land in about 50 ms and can follow each other at once. Dock previews and snapping also need a new window before the switcher is opened, which is when every window is looked at. Hence two rules, whose times are in `SpaceTransitionPolicy`:

- **Every notification asks for the current Space, not only the first of a burst.** With switches 60 ms apart the burst never ends between them, and the engine would stay on the first stop.
- **A change has an end.** A window created during one is remembered. Half a second later, those that still exist and are not tracked get the look that any new window gets. Without it, a window opened right after a switch would stay unknown: it sends no further event.

A switch that Glazier posts starts the marking by itself, because the windows move before the window server says so. If no announcement comes, it ends after a second.

## An empty answer is not a verdict

"This window is on no Space" is the strongest sign that a window is not real. But an empty list means three things: no Space, no such window, or a read that found nothing (docs/research/window-tracking-facts.md "An empty list of Spaces does not say why"). So:

- **An empty list is checked against the window server's own row.** If that places the window on a Space, the window keeps the last Spaces it was known to be on. They may be old, but hiding it would leave no way back, and making up a Space would be taken for truth by other rules. A real answer always wins.
- **A window nobody asked about keeps what it has.** Windows appear while a question is out. Taking the silence for "no Space" would hide a window that had just told us its Space.
- **Asked and not answered is also silence.**
- **An answer counts even if nobody asked.** The list is made by going through all Spaces, so a window that appeared meanwhile is usually in it.

## The newest question wins, not the last answer

Questions run side by side, so an old answer can land after a newer one. Each question takes a number when it is asked. An answer is dropped if a newer question has been asked.

There are two such rows of numbers, one for which Spaces exist and one for which windows are on them (`QueryIssueOrder`, `SpaceSyncFence`). An open switcher asks the first question right after every Space change. With one row, that would throw away the slow answer about the windows. A window that joins or leaves a Space while the slow question runs is left out of its answer, since the event is newer.

## The current Space is the main display's

`Spaces.currentSpaceId` is the current Space of the display that `NSScreen.main` names. AltTab notes that this is the primary display while an app is full screen on another, so with two displays it can be the wrong one. That was not measured here. It is used for a new window's first guess, for `TrackingEngine.spaces()`, and for the repair after a switch to another Space, which leaves windows of other displays alone. **Code that wants to know what is on screen reads `visibleSpaces`.**

## Phantom windows

A phantom is a window that macOS lists and its app does not mean to show. There are two kinds, and the window server states both outright:

| Kind | Made by | How it shows |
| --- | --- | --- |
| Not on screen | Electron apps that hide a window instead of closing it: Slack, Joplin, Sprig. WeChat, Teams and DingTalk do the same | The on-screen bit is off |
| Fully transparent | Outlook's reminders | Alpha is 0 |

Accessibility lists the transparent kind as an ordinary window.

**A window on screen is never a phantom,** whatever its Spaces say. "On no Space" is also what a real window looks like when our facts about Spaces are wrong. And a reopened Slack window is called invisible by macOS for seconds after it is back.

**The reverse does not hold.** Going off screen proves nothing: minimising, hiding an app and changing Space look the same. So only the full check may call a window off screen a phantom. It runs when windows are looked for and asks for two lists:

- **All windows macOS has a record of.** One that is missing there is gone, whatever else says otherwise.
- **All visible windows.** This list can only clear a window, never condemn one. The on-screen bit is kept from events, and a window whose Space becomes current again need not send any. Without the list, a full screen window lost its tile when the switcher was opened right after going back to its Space.

The order of the questions is in `PhantomWindowDetector`. The verdict of the full check is kept (the latch) until something better is known: the window comes on screen, gets focus, or is on a Space again after having been on none. That it has a Space is no reason: a hidden Electron window keeps its own. A verdict from Spaces alone is worked out on every read and never kept, so it goes the moment the Spaces are right.

- **Being focused proves a window real,** and clears the latch at once. A change of focus does not start the full check, and the answer of the one that runs when the switcher opens lands after the panel is up. Without this, the window just focused could be missing.
- **A transparent window on screen is looked at again,** up to four times. That is how a window looks while it fades: Finder fades the window a tab is dragged out of, and no event says when the fade is over.

**Tabs are asked about as a group.** A background tab is on no Space by nature. While its group has a claim to the screen, no member is a phantom. If no member has one, each is judged alone, so the leftovers of a dead Finder tab can go.

Known gaps:

- A Space lent by another tab counts as a claim. The members of a dead group can go on lending each other one, so its tile stays. Why ignoring lent Spaces is no cure is on `TabGroupsTable.hasScreenClaim`.
- A member that got such a Space, lost its latch by it and then leaves the group is shown until the next full check.

An app whose last window goes gets a placeholder, and loses it when a real window is back. It keeps the app's place in the focus order. Glazier never lists it.

## Minimising and coming back

Minimising has no event of its own. The window goes off screen, and then the window server is asked for the minimised bit, which is set by then. Never ask the app instead: it answers only once its own animation is over.

Coming back is the hard half, because everything that could be asked is late. Measured on 2026-08-04, macOS 26, eight times out of eight, with a click on the window in the Dock:

| After | What happens |
| --- | --- |
| about 30 ms | The window server says the window came on screen |
| about 530 ms | The app stops calling it minimised |
| about 644 ms | The window server's minimised bit goes |

Restored through Accessibility instead, the app's answer changes after about 35 ms.

**So coming on screen is itself the news.** A minimised window is off screen by definition, and macOS brings one on screen for no other reason: a Space change leaves its minimised windows minimised. A "minimised" that arrives later is believed only while the window is off screen. A stale one would dim its tile and hide it from `LastFocusedWindowResolver`.

- **It does not change the focus order.** An app can bring a window back while the user is in another. The window moves up when its app says it has focus.
- **It redraws an open switcher.** Minimising from the switcher leaves it open, so the window comes back on a tile the user is looking at, and nothing else about the event would redraw it.
- **The whole group follows.** Background tabs copy the state of the tab in front.
- **A window found while it is on its way back** carries the stale bit too. So coming on screen is remembered for windows not tracked yet. The price: one that is minimised between coming on screen and being found counts as not minimised for some 500 ms, until it leaves the screen.

No test can notice if macOS changes these times. Measure them again after a macOS update.

## The on-screen bit has to reach the tab rules

An on-screen window is nobody's background tab, and that rule is only as good as the bit. It is set in four places: when a window comes on or goes off screen, when the window server is asked about it, when it is found (no event ever comes for windows that were open before Glazier), and when it leaves its last Space. Two traps:

- Moves and resizes take the same path as coming on screen. They must not be read as "went off screen". Entering full screen is a storm of resizes, and just when the rule is needed.
- A known background tab is found with an old row, which is not to be believed.
