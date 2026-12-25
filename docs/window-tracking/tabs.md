# Tabs

In macOS a tab is a window. A Finder window with three tabs is three windows, of which one is on screen. The other two are ordered out, on no Space, and frozen at the frame they had when they were last in front. Glazier has to show one tile for the three, and macOS has no call that says which windows belong together. So the engine works it out, and this file says how.

**The two mistakes are not equally bad.** Missing a tab costs little: a background tab is on no Space, so it is hidden anyway, and the next look finds it. Taking a real window for a tab hides that window, and the user cannot get to it. So every rule here refuses when it is in doubt. Two tiles for a moment are better than a window gone.

A **group** is a set of two or more windows that are tabs of one window. One of them is **shown** as the tile. `TabGroupsTable` holds the groups, `TabGroupResolver` makes the decisions, and `WindowEventReducer` says when.

## What gives a tab away

No single sign is enough, so five are used. From strong to weak:

| Sign | What it says | Where it fails |
| --- | --- | --- |
| **Token** | The front tab's tab bar is one element, and every window of the group names the same one when it is in front. Two windows that named it belong together | Only the front tab has a tab bar, so a tab nobody has seen in front has no token. macOS makes a new element on Merge All Windows and on entering or leaving full screen. It is a token that windows agree on while it lives, never an identity |
| **Tab count** | A tab bar means tabs, and its number of buttons is exact | Says how many, never which |
| **Handover** | One window left a Space just as another of the same app joined it | Paired by time. Below |
| **Titles** | The bar lists the tabs' titles, which are matched with window titles | Finder windows share titles. Terminal's window titles never equal its tab titles |
| **Looks** | Same app, same frame, one on a Space and the others on none | Separate windows look like that for a moment during a Space change |

**No way leads from a tab button to its window.** Everything one can ask a button for gives the window that holds the bar (`_AXUIElementGetWindow`, `AXWindow`, `AXParent` and `AXTopLevelUIElement`, tried again on macOS 26). The buttons are no identity either: Finder makes all of them anew on one Command T.

The token was measured in Finder, Terminal and TextEdit across new tabs, switches, reordering, merging, tearing out, dragging between windows and full screen.

## Facts of ours are not facts of macOS

To keep a tile in place, the engine writes some things into the model that macOS never said:

- **Hold.** A tab that has just gone to the back stays visible while its successor is being found.
- **Borrowed Space.** A background tab is on no Space, so it is lent the Space of the tab in front. A tab on its way to the back may be lent its old one back.
- **Mirrored full screen.** A background tab copies the full screen and minimised state of the tab in front.

Each has a mark, and rules about tabs must ask for the mark. **A lent Space or a hold is not proof that a window is on screen.** Rules that forgot this left tabs standing as second tiles, since "on a Space" protects a window from being taken for a tab.

- **An event replaces a lent Space and is never added to it.** Added, our guess would turn into a fact: a tab would be on the desktop's Space and on its window's full screen Space, and its own group could not claim it any more.
- **Leaving a group does not take the lent Space away.** "On no Space" would be a statement of ours too, and it hides living windows. The mark is enough.
- **Every tab of a group is lent the Space,** however it got in. Otherwise some later pass would do it, and the model would never settle.
- **A window that was torn out still wears the marks** for a while. Whether it stands alone is read from what macOS said last about its Spaces, and from the on-screen bit. Measured in Finder on 2026-09-17: on screen, marked as lent, and in truth on Space 1.
- **A hold is no sign of a tab.** A window that enters full screen is held by accident: it is on no Space for a moment, while macOS makes surfaces of its own. When the app then names its other window, joining the two would make one group of two windows, and nothing splits a group that stands. (Measured 2026-09-09 with two windows of 620 × 472.) So a held window hands over its group only to a window that wears its width and origin, or has no size yet. If it has no group, both must be in one chain of new tabs that replaced each other.

## An on-screen window is nobody's background tab

A window has one tab on screen. So a window that macOS shows is never folded into another one, even if it seems to be on no Space. That only means our facts about Spaces are wrong.

A report showed the harm: four Firefox windows at one frame, one of them going full screen, and three folded behind it. Firefox has no tab bar that could be read, so nothing could ever have undone it.

A real background tab reads as off screen, on no Space, with `spaceTypeMask` 0.

## Two ways to make a group

**From the tab bar** (`matchSiblings`), whenever the tab bar of a front tab is read. Each title takes one window that looks like a background tab: it is a tab already, is on no Space, or has a lent one. Windows with the same token are taken without a title. Windows that belong to the group and that no title names stay in it, so a renamed or doubled title does not throw a tab out.

**From looks** (`geometryGroups`), after every change of frame or Space. It needs no answer from the app, so it is quick, and it is the only way in full screen.

**A rule that is fixed in one must be fixed in the other.** They look at the same facts on separate paths, so a theft closed in one stays open in the other.

### Looks alone never make a group

Windows of an app often share a size, and drop off their Space for a moment during a Space change or a bad read. So one more thing has to vouch for the group:

- the window in front is in a group already, or
- one of them is full screen, where no tab bar can be read, or
- a candidate's group has lost its front tab, or
- the tab bar says there is more than one tab.

The last one exists for Terminal, whose titles never match. **Then the count is also a limit.** More candidates than tabs means that one of them is no tab, and nobody can say which, so none is taken. A group that rests on the count alone is marked as such. If its links counted as proof next time, the limit would be gone, and a window moved to another desktop would be swallowed. The limit does not apply to the other three: while tabs are being switched, retired window numbers are still around, and there are rightly more windows than tabs.

### A standing group is not to be broken by looks

- **A group whose front tab is on screen is alive,** and gives nobody away. A tab that merely went to the back inside window A looked like a tab of window B, and a real window was hidden.
- **Two groups are never merged.** That needs better proof than a shape. It once happened when all members of a window were on no Space for a moment.
- **A frame can lie.** Two Finder windows of one size were seen on 2026-08-02 and 2026-08-26, whose background tabs reported the other window's position.
- **The exception is the tab that has just become active** and takes over its own group. It is known by focus: the window focused last. "Newly discovered" would be too narrow, as in one of the two orders of a new tab in full screen nothing is newly discovered.

### Newly created is not newly found

When the user opens a tab, the old one may still be on its Space for a moment. The new tab may then take one window that is on screen, if it has the same frame and a title from the bar: the one the handover names, or else the one focused last. One only, because a new tab replaces one tab, while the titles often outnumber the windows.

This holds only for windows the user has just made. At launch every window is newly found, and two real windows that share a tab title would swallow each other.

### Answers can be old

Reads of the tab bar queue up. One can land after the user has gone on to another tab. So a member that is on screen and was focused later than the tab that answers is kept, and stays the one shown. And while a new tab has no size yet, the whole group is kept: throwing out the old tab would show two tiles during a quick run of Command T.

## Positions must match exactly

Tabs of one window share its frame, so a window at another place is another window. **There is no tolerance, not even of one point.** macOS places each new window 29 points from the last one, so any tolerance is exactly where a second window lives. Two Finder windows in such a cascade, with every tab called the same, once claimed each other's tabs.

Exactness is affordable because it only guards the way in. Windows that are linked already may drift apart: a background tab stays where it was when its window moves.

Size is compared first, position second. A tab bar makes a window taller, so members of a group may differ in height, never in width. Full screen is the exception: only the front tab takes the size of the screen, and the others keep the one they had.

If one of the positions is unknown, or one of the windows is full screen, only the title decides.

## Merge All Windows

This menu command breaks the rule above. The merged window is a new one, a step further along the cascade, and the windows it took in stay where they were, for good. Measured in Finder and Terminal on 2026-07-30: four tabs, one size, four positions 29 points apart. That is also just how four separate windows look.

What settles it is the count. **If the tab bar in front says exactly as many tabs as there are windows of that size, all of them are accounted for,** and position does not matter. Each condition closes a case that was seen:

- **Exactly as many.** With one more, one of them is no tab, and across positions nobody can say which. Finder once listed 11 titles for 8 windows. With fewer, some tabs are not found yet, which is the ordinary state for a moment. They are hidden meanwhile, and the next read decides.
- **The count of the one window that is truly on screen.** A background tab keeps the count from when it was in front. After dragging a tab out of three, that old "3" would fit the three windows and pull the torn-out one back in.
- **All in one group, or in none.** By size alone the windows of two groups mix, and their number can fit by accident.
- **No window without a group that has a tab bar of its own, at another place.** That is the front tab of another window. Two Finder windows of three tabs each are nothing rare.

Reading the tab bar cannot find such a group by itself, and must not learn to: without position, the two cascaded Finder windows would be back. The link that comes from the looks is then honoured by both ways.

- **The merged window can be 0 × 0 at first.** Then the same exact count, over the windows its titles name, makes the group.
- **The count can come late.** In one capture it arrived 11 ms after the last event about the windows, so nothing would have asked again. So a changed count starts a new look.
- **Known gap:** merging a window that had tabs already leaves more windows than tabs. The count does not fit, and that case stays apart.

## Full screen

No tab bar is read in full screen. Finder and Script Editor have it one level down, Terminal and TextEdit in a separate window that cannot be reached that way. Reading it for some apps only is worse than for none: a full screen window that suddenly reads titles can claim a desktop window's tab.

What helps instead: **a full screen Space holds one window and its tabs.** So on one such Space everything belongs together, and windows on two of them are two windows. That needs care:

- **A Space only counts if a window names exactly one.** During a change it names both, and a new tab names none. An unsettled window proves nothing about others. Without this, a second window going full screen swallowed the whole group of the first.
- **Each Space is judged on its own.** All full screen windows have the screen's size, so by looks they are one heap. A tab on no Space goes with the Space it has just left. A desktop whose windows fill the screen is judged as if the full screen window were not there.
- **A full screen window is never taken for a tab** of a desktop window. On the way to its Space it is on none for a moment, which is how a tab looks.
- **Only what macOS says counts as full screen,** not the mirrored copy. The copy once switched off the check of positions, and 25 windows at three places became one group.
- **The flag of a new tab comes late.** So if any window of the heap is full screen, the heap is not split by position.
- **A tab dragged out gets a full screen Space of its own.** This, and only in full screen, is how a member is seen to have left. On a desktop the same sign is false: background tabs of Terminal were seen on a Space their window was not on. A member that has left also lends no picture to the group.

**Split View is the exception.** Two windows share one full screen Space. They sit side by side, so a member that is truly on the Space at another origin is a window of its own. If one of the positions is unknown, nothing is decided.

Known gap: with two full screen windows of one app, a new tab that is on no Space yet and has left none belongs to neither, so its window goes on showing the old tab until the new one joins its Space. Adding it to both is no cure. It would win in the wrong window too, and could fold it in.

## Telling windows apart that look the same

Two rules use history, because the present does not hold the answer.

**The Space a window left last** (`lastLeftSpaceId`). A tab that has just gone to the back in full screen window A, and a new tab of full screen window B, are the same by every present fact: on no Space, the same app, the size of the screen, not linked. The event that took the first one off its Space named the Space. It is a fact from macOS and needs no mark. Do not try "newly discovered" instead: a full screen window must be able to group without it.

**The handover** (`replacedByWid`, `replacedWid`). On a desktop, two windows share a Space, so the Space says nothing. Terminal even stacks its windows at one frame under one title. What is left is who took whose place: one window leaves a Space and another of the same app joins it, within half a second. A tab whose successor is here belongs to its successor's window. Both ways of making a group ask this. The way through the tab bar counts a successor only while it is the tab its window shows, since the note about it can be old.

A wrong handover would hide a window, so it is narrow: same app, not during a Space change, and only within that time. The two halves can arrive in either order. One of them is often a window that is not known yet, and then the note waits until it is.

**A successor that is still to come.** When a tab opens, the old one is on no Space before the new one is found, and then it looks just like a tab of a window beside it at the same frame. If it joined that one, its own window would have no tile until the new tab is found. So unless the two are linked already:

- By looks, a held tab that nothing has replaced yet joins no window that was there before. The leave may be told before the join, so at that moment only the hold says that a tab is being made.
- By title, a tab is not taken while the handover names a successor that is not known or has no size yet. The hold does not count there, since the window whose tab bar was read may be that very successor.

**Two windows at one frame on two Spaces.** The tabs of both are on no Space, and nothing says whose they are. So they are left alone until each is selected and its own tab bar speaks. A window that last named another tab bar is not kept in the group by its link. Otherwise both windows would become one tile, on one of the Spaces.

## Which tab stands for its window

**The one focused last,** among those that can be drawn. Being focused is what makes a tab the front one. Any other sign, such as "is not a tab" or "has a Space", was written by this engine and would ask itself.

A new tab is 0 × 0 for some 640 ms. Until it has a size, the old tab stands for the window, or the tile would be empty. The new one also takes the old one's picture until it has its own.

When the app names one of its background tabs, that tab becomes the one shown. In full screen, Finder can announce two new windows for one tab, and the handover may name the wrong one. The name from the app then settles it, by the rules for a hold above.

## Never without a tile: the hold

When a tab is replaced by one that is still to be found, its window would have no tile for some 640 ms. So the old tab is held. It needs a sign that something is coming: a window was created, or an unknown one joined the Space. Finder does the second when it makes a new window for an old tab, with no create event. A switch between known tabs needs no hold.

The hold ends when the new tab has taken the old one into its group, when another window of the app at the same frame can be drawn, or after 20 seconds.

- **"At the same frame" and not "of the same size".** Otherwise another window's tile would end the hold, and the gap it is there for would be back. In full screen all frames are alike, so there the Space must fit too, and for a held tab that is the Space it left.
- **Never end it on "nothing is waiting to be found".** That list is for all apps, so a Chrome window kept a Finder tab held. And it leaks: in a burst, tabs come and go without ever being found, and Finder sends no destroy event. Once it is never empty, every hold runs its full 20 seconds.

Known gap: a tab that is held a second time before the first hold is over has two checks running, and the first can end the second hold early.

## Passing a group on to a tab that is not known yet

When a new tab takes over, its window number is not tracked yet, so there is nothing to put into the group. The group is remembered under that number and joined when the window is discovered (`pendingGroupInheritance`).

- **It is remembered while the outgoing tab is held,** from the handover: when the join came first, in the hold branch of `spaceMembershipChanged`. When the leave came first after a create, in `armInheritanceAfterJoin`. During a Space change no handover is recorded, and the hold is paired by time with an unknown window that joined the same Space. The random scenarios never reach those last two ways. Only named tests do.
- **It survives when the new tab is itself replaced before it was found,** as in a burst of Command T. The group is handed on to the next one, if it is of the same app. If there is no next one it stays, because a Space change also takes the window off its Space for a moment. Dropping it splits one window over two groups, and the old one stands as a second tile until its hold runs out after 20 seconds. Ending the hold early instead does not work: while the groups are split, nothing tells a leftover from the window's only group.
- **A tab that was replaced before it was found joins when it is found** (`pendingGroupMembership`), as a member and never as the one shown. Nothing else would link it: it has no token, and its title is already taken by the retired window it replaced. The group is looked up through its members, so it does not matter if the tab that replaced it has gone since. The pairing is by time only, so the entry is dropped when the tab comes on screen in its own right or has found a group by itself.

## Dragging a tab out

A background tab that joins a Space is either the new front tab or was dragged out of its window. At that moment the two look the same, because a dragged tab starts at its window's frame. It is taken for a switch, which changes only the one shown, and looked at again after 0.4 seconds (`dragOutVerdict`):

- **The handover answers first.** If it replaced a tab of the group, it was a switch. If it replaced another window, it was dragged out.
- **Nobody left, and the time is up:** the old front tab is still on the Space, so it was dragged out. It has to be there in its own right and not on a lent Space.
- **Otherwise the frames decide,** compared with the tab that was in front. The others may have old frames. Both are read anew, since the stored position is about 215 ms behind.

The other way it can go is that the *front* tab is torn out. Then its tab bar is gone. That alone proves nothing, because a tab bar is also missing for a moment while tabs change. But two windows of one group that are both on screen, on the same Space, at different frames, are two windows. Every read that finds no tab bar starts this check, not only the first one: a tab that went to the back has none anyway, so the read that matters is rarely the first.

In full screen, frames say nothing, and the rule about Spaces above does the work.

## A group shrinks only on a positive sign

A window that is gone, a tab that was seen to be dragged out, or a tab bar that names others. **Never because a tab bar was not found.** The front tab of Terminal has none for a moment while a tab opens. If the group were dissolved then, its members would be left on old Spaces, could not be told from real windows, and would never come together again. The same goes for a bar whose titles match nothing: that says the titles are useless, not that the tabs have left.

A group of one does not exist. A window whose other tabs are not found yet is in no group. The way through the looks would otherwise take the mark for proof.

## Finding background tabs

A background tab is in no list of a Space, so nothing finds it until the user goes to it. When a tab bar names titles that no window has, the app's elements are searched. How the search is kept short is in docs/window-tracking/calls.md "Searching an app's elements by number". Whose tab is it?

**It must not sit on another window of the app.** Titles cannot tell two Finder windows apart that show the same folders. If a tab of window B is put into A's group, nothing seems wrong until the user selects it. Then it stands for A's group, and A is gone. A tab sits where its window is, so its position names its window.

- **One-sided on purpose:** it need not sit on the window that asked. After a merge the tabs stay on their cascade, and nothing would find them.
- **The other windows are asked of the window server,** not of the model. At launch the second window is often not known yet, and then every tab would seem to fit.
- **A tab does not count as its own obstacle.** The inventory still holds the row from when it was a window of its own. Two of six merged tabs were lost for good that way on 2026-09-17.
- **Known gap:** a window that was selected a moment ago often has no row yet, and then everything fits. Its last known frame is no way out. A merged window has a new number and no row, and an old row at the same place would make it lose its tabs again. In the log it shows as `requester=…@nil` beside a list of `others=` that is not empty.

**Terminal needs another way,** since none of its window titles equals a tab title. The sign is that the front window's own title is missing from its own tab bar. Then windows are matched by what they are: off screen, on no Space, not minimised, at the front tab's level and position, with its width and about its height. The height matters because Finder, TextEdit and Terminal keep strips as wide as the screen at (0, 0).

A window an app keeps after closing it looks the same, and so do the tabs of another window at the same frame. **So their number must be exactly the tab bar's others.** One too many, and none is taken. "At most" would not do: a tab that sits elsewhere leaves a place, and a stranger fills it. If any window at that frame has a Space of its own, none is taken either.

Missed on purpose: tabs that have drifted from their window (one split off in Finder sat 14 points away), and those of full screen or merged windows. They come in once they are selected.

## When a tab bar is read

Finding the tab bar costs one round trip for each part of the window, and a window without tabs pays for all of them. For every window at every opening of the switcher that made several hundred. But every real change announces itself:

| Change | Announced by |
| --- | --- |
| A tab opens or closes | A window is created or destroyed |
| Another tab is selected | The app names its new main window |
| A tab is renamed | The title notification |
| A tab is dragged out | The check above |

So reading at the opening of the switcher is only a safety net, and `TabReadPolicy` picks who is read: windows never read, windows of apps nothing is known about, windows of an app that gained or lost a window since, and otherwise the five read longest ago.

- **The third rule covers the whole app** and costs most in Finder, which makes a new window on many tab switches. It stays, because a merge or a tear-out changes the groups of windows other than the one that came or went.
- **It compares a version, not a number of windows.** Closing one tab and opening another leaves the number as it was.
- **"This app has tabs, so read them all" is not a rule.** Finder and Terminal have the most windows and the most parts, and are the best at announcing.
- **Background tabs are read too,** though theirs can only say "no tab bar". That a window is a background tab is our belief, and the read is there to test it.
- **A read that was cut short says "unknown",** never "no tabs". After three in a row the window waits its turn like the others.
- **It is a safety net for more than tabs.** For apps that announce titles, only the windows picked here get their title read again, and only they are found out if they were closed unnoticed (docs/window-tracking/discovery.md "When a window is gone").
