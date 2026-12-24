# Finding windows, and losing them

Two sources know about windows, and neither knows enough.

- **The window server** knows what is on the screen: every surface, its frame, its level, its Space. It never waits for an app. It does not know what a surface is. A menu, a tooltip and a document all look alike.
- **Accessibility** knows what a window is for: its title, its kind, its tabs. It is the app that answers, so it may be slow, silent or wrong.

So the window server says that something is there, and Accessibility says whether it is a window worth listing. Neither may answer in the other's place.

## Ways a window is found

| By | When | Reaches |
| --- | --- | --- |
| An event | A surface is created, comes on screen, is resized, moves or joins a Space | The Spaces in front |
| A sweep | At launch, when the switcher opens, after a wake or an unlock | Every Space |
| Focus | The user clicks a window or an app names it | That one window, known by its window server row until Accessibility describes it |
| The search for tabs | A tab bar names a tab that no window stands for | Background tabs of one window, see docs/window-tracking/tabs.md |

The app's own list of windows is asked first. It leaves out windows on other Spaces, except the app's key and main window (docs/research/window-tracking-facts.md "An app lists the windows of the Spaces in front, and its key and main window"). Asking for all three at once costs one round trip, so those two come for free. That saves the sweep one window per app at best. Minimised windows and those of hidden apps are on the list anyway. For the rest there is only the slow way, see docs/window-tracking/calls.md "Searching an app's elements by number".

**An empty list is not an empty answer.** An app with all its windows on other Spaces gives an empty list and still names its key window. Stopping at the empty list would throw away the only case the extra questions are for.

**An app that speaks brings its element along.** Every notification holds the element of a window, also of one on another Space. A window that has none yet takes it (`Applications.applyObservedElement`).

Things that follow from the table:

- A window that opens in the background on another Space waits for the next sweep, usually the next time the switcher opens. Its element does arrive with the created notification, but is only kept for two seconds and used once the window is found by another way. Using it at once is not safe: a background tab can be missing from the app's list for the same reason, and would come in without the special care for tabs.
- Focus may stand in for Accessibility only because it names one window. Tracking every surface that has no element would take background tabs for windows, and the search for tabs would then not look for them.
- A window known by focus alone is dropped again when three searches have not found an element for it. One that was described once is never dropped for that reason, so an app that hangs later keeps its windows.
- A window that is found with no size is asked about again. An app can create it at 0 × 0 and size it a millisecond later, while nobody is listening to it yet.

## An untracked window that moves is looked at once a second

A surface that is not listed can be a window still being set up, or a popup that will never be one. Asking an app about a popup on every frame of its 350 ms glide is waste. So the first move of an untracked surface is looked at right away, and further moves for one second are not.

**A resize is never held back,** because size is what a window is judged by. A window can grow from 0 × 0 into a real one on any frame of its opening. Nothing in the event tells it from a popup, so one that animates its size is asked about for as long as it does. Coming on screen and getting focus are not held back either. A Space change starts the count anew, and at most 256 surfaces are remembered.

## An element may be a part of a window

Ask an element for its window number and it gives the number of the window it is *in*. Every button and tab bar answers like the window itself, and they often have lower element numbers. So three places check that the element is a window (`AXWindow`) before they believe it:

- **The search by number.** Stopping at the first match returned an outline or a button. The window was then refused, and gone from the switcher. That is how a plain Finder window could vanish, and how Telegram's "Main menu" stood in for Telegram.
- **An element that arrives with a notification.**
- **A title that arrives with a notification,** below.

Check the role and not the subrole. The subrole is judged later, and some apps have odd ones on real windows.

## Which surfaces are windows

`WindowAdmissionResolver` decides. A window is something a user could want to switch to, and not every rectangle on the screen. In order:

1. A surface attached to another one is not listed. The other one stands for it.
2. Floating panels and system dialogs are out, by subrole. AppKit can call such a panel the app's main window, and that does not change it.
3. **It must sit at the ordinary level or fill the screen, unless the app calls it its main window.** Above that level apps put their overlays, and the subrole does not give them away: ChatGPT's dictation strip is a "dialog" with a title, and its sidebar a "standard window". This holds for focus too, because an app focuses its overlay exactly as it focuses a window. **Below the ordinary level nothing helps:** QSpace Pro draws a desktop of its own there, and it becomes the main window when an icon on it is clicked.
4. Focus makes a surface a window even if the app says nothing about it. It never overrules an answer such as "I am a group", and never refuses what would have been listed anyway. Emacs calls its frames text fields of the standard window kind, and they stay.
5. Otherwise listed are: the main window, standard windows, dialogs with a title, and any other titled window of at least 100 × 50. The last rule covers Steam, Wine and their like without naming an app. Otherwise size only decides whether a surface above the ordinary level is asked about at all: a small one is looked at once it gets focus.

The answer is worked out again whenever the app describes the window anew. No verdict is for good.

**The toolbar of a full screen window is a window of its own,** which Accessibility does not list. A click into Chrome's names it. It is told by its place: a strip across the whole width of a full screen window, at its top. A settings window over it is narrower, a tab has the same frame, and a Split View neighbour does not overlap.

Known gap: a new description of a window that has no window server row at that moment is not kept. When the row is back, the window is judged by what was known before.

### Which apps count

Helper processes (XPC) are left out, unless the user focused a window of one. Apple's Passwords app and the Android emulator are helpers of that kind and always count. Two apps are always refused, since they own nothing a user can switch to: the window manager, which draws the wallpaper and Stage Manager, and Universal Control. Only ordinary apps get a placeholder when they have no window. Raycast or a Gatekeeper alert may have been in front for a moment, but there is nothing to go back to.

macOS sometimes gives -1 as an app's process number: for a moment around launch and quit, and for good for Xcode's Device Hub. The number the window server gave stays the app's identity then.

## Titles

Each app is listened to for title changes. That replaces reading every title whenever something moves.

**Only the window itself speaks for its title.** Chromium announces title changes of things inside its window, and theirs are empty. An empty title becomes the app's name, so a page was listed as "Chromium". A title from another element is dropped even if it reads well, since a plausible wrong title is harder to notice. It is not a hint to ask the window either: a window whose title changes says so itself, and asking each time would cost a call for all the others.

- **An empty title from the window itself is taken.** What to show instead is decided in one place (`Window.bestEffortTitle`).
- **No answer is not an empty answer,** and changes nothing.
- **The announcements replace the reading only for windows with a title.** Chrome's web apps have none and never announce one.

Titles can have several lines: Telegram uses the beginning of a post, and Warp a whole command. Everything that shows a title expects one line, so the model holds it as one (`WindowTitle.singleLine`).

## The sweep and the events must not undo each other

`WindowSurfaceInventory` holds every surface, listed or not, because tabs and attached windows can only be judged by looking at all of them. A sweep takes time, and events go on meanwhile. So a sweep gets a number when it starts, and every change a later one. When it lands:

- a row that changed since stays,
- a row that was removed since does not come back, and neither does one of an app that has quit,
- a sweep that started earlier than the last one that landed is dropped whole,
- everything after it uses the rows that were accepted, not the ones that arrived.

A question about single windows is the other way round. Its answer may land after its window has closed and would bring it back to life, so a row whose window went away since is dropped. Two answers about a living window are both taken.

Parents are a private number and not to be trusted to form a tree. Following them stops after 32 steps, at a loop, or at another process.

## When a window is gone

Closing a window should be the simplest event there is. But the window server's destroy event comes seconds late, or never for apps that keep the window's surface, as Finder does. And an app's "this element has ended" only means the element: Chromium and Electron rebuild elements of living windows all the time. WeChat ends its element when it is hidden.

**So nothing is taken off the list on one word.**

- **A window goes off screen.** Its element is asked for a sign of life, since it dies within about 20 ms of a close. A dead element is a reason to ask the app for the window again, exactly as strictly as a new window is asked for. A weaker test took living windows away, and they came back seconds later as new ones, last in the order.
- **An element ends.** The app and the window server are both asked. Gone from the window server means closed. Gone from the app's list while the surface remains means closed only if nothing else explains it.

What else can explain that a window is missing from its app's list (`MissingWindowPolicy`):

- The screen is locked. Every app lists nothing then. Once, locking the Mac took every window off the list within a second.
- A Space changed since the question, so nobody knows which Spaces the list is about. Both cases are asked again later.
- The app is hidden.
- **The window is a background tab.** Those are never on the list. A tab counts as closed only on a positive sign: the bar of a tab beside it lost one and does not name it any more, or no window on the group's Spaces carries the group's tab bar. If any other tab of the group still lives, the group is not closed.

While this is being settled, a window that has also left the screen is not listed. To the user it is closed, and switching right after closing a Slack window must not offer it. One that is still on screen stays. If nothing can be settled, it is listed as before.

**An app that is too busy to answer** is asked for up to a minute, because it will send nothing more. Not for tabs: the two ways of asking would hand a tab back and forth.

**A window closed while it was already off screen** sends nothing at all. It is found by its silence when the switcher opens. For apps that announce titles only a few windows are asked each time, so it can take several openings. Asking about every window each time would be quicker, and costs a round trip to the app and a turn of the main thread for each window while the switcher is open. Until then its old frame also misleads the search for tabs.

**A closed surface that comes back under a new number** hands on its place in the order, its picture and its group, if the new one has the very same element and arrives within two seconds. It does not get the front back if the user has focused anything since.

If an app keeps both the element and the surface of a closed window and says nothing, no question can find out. That is the limit.
