# Window tracking

`Sources/WindowTracking` keeps the list of windows that the switcher, the Dock previews and snapping work with: which windows exist, on which Space, in which order they were used, and which of them are tabs of one window. It came from the AltTab fork and is Glazier's own code now.

These files explain what cannot be seen in one place in the code: rules that several types share, what was measured, and fixes that were tried and are wrong. A reason that concerns one function is in its comment.

| File | Read it before you change |
| --- | --- |
| [tabs.md](tabs.md) | Anything that decides which windows are tabs of one window. The hardest part, and the one where a wrong guess hides a window |
| [focus.md](focus.md) | The focus order, or how a window is brought to the front |
| [discovery.md](discovery.md) | How windows are found, which ones count, titles, and when one is gone |
| [spaces-and-visibility.md](spaces-and-visibility.md) | Space changes, phantoms, minimising |
| [captures.md](captures.md) | Pictures of windows |
| [calls.md](calls.md) | How other apps are asked: lanes, retries, the search by number, observers |
| [simulator.md](simulator.md) | The tests that replay events, or a new captured case |

What macOS itself does is in [window-tracking-facts.md](../research/window-tracking-facts.md).

## Who knows what

Three sources, and each is believed only about its own subject.

- **The window server** knows the surfaces on the screen: frame, level, Space, on screen or not, minimised, full screen. It never waits for an app.
- **The app, through Accessibility,** knows what its windows are: title, kind, tabs, and which one has focus. It may be slow or hung, and is only ever asked off the main thread.
- **macOS, through `NSWorkspace`,** knows which app is in front.

## From an event to a changed list

```
window server event ─┐
app's notification ──┤                                                ┌─> the live windows
an answer lands ─────┼─> TrackedWindowStateBridge ─> WindowEventReducer ┤
a timer fires ───────┘     (snapshot of the model)    (pure)          └─> effects: ask, capture, redraw
```

`WindowEventReducer.reduce` takes the whole state and one input, changes the state and returns a list of effects. It asks nobody and knows no clock: the time comes with the input. So a log of real events can be played again as a test. The bridge takes the snapshot, applies the result and carries out the effects, all in one turn on the main thread. Whatever the reducer remembers between two inputs must be in `TrackedWindowState.Carried`, or it is empty the next time.

The reducer says what happens when. The hard single decisions are in pure types of their own: `TabGroupResolver`, `PhantomWindowDetector`, `WindowAdmissionResolver`, `AttentionModel`, `FocusIntentPolicy`, `TabReadPolicy` and the policies in `SchedulingPolicy.swift`.

`RescanAudit` compares the model with every full search and logs what it had wrong. `scripts/report.py` shows it.

## Words

- **Tile:** what the switcher shows for one window. A window with five tabs has one tile.
- **Group:** two or more windows that are tabs of one window. The group's **representative** is the tab that stands for it as the tile.
- **Active** and **background tab:** the tab in front, and the others. Each is a window of its own to macOS.
- **Space-less:** on no Space. Normal for a background tab, and suspicious for anything else.
- **Held:** a tab that has gone to the back and stays visible until its successor is found. Example: Command T in Finder. For some 640 ms the new tab cannot be drawn, and without the hold the window would have no tile.
- **Borrowed** (or lent): a Space that was copied from another tab of the group. It is our note and not something macOS said. A background tab is on no Space, and without the note the switcher would hide it or put it on the wrong display.
- **Mirrored:** the same for full screen and minimised, copied from the active tab.
- **Genuine:** the opposite of the last three. macOS said so.
- **Minted:** a window number macOS has just made. Finder may give an old tab a new window when it is selected, without announcing it as created. A **superseded** mint was replaced by the next one before it was found.
- **Handover:** one window leaves a Space just as another of the same app joins it. That is what a tab switch looks like to the window server.
- **Token:** the element of a tab bar. Windows that name the same one are tabs of one window.
- **Phantom:** a window macOS lists and its app does not mean to show, such as a Slack window that was closed.
- **Latch:** a verdict that is kept until something better is known. It is used for phantoms, because the full check runs only now and then.
- **Attention:** where the user is, told from focus and clicks. **Exact attention** is a signal that names one window.
- **Surface:** anything the window server draws: windows, menus, tooltips.
- **Element:** what Accessibility gives for a window or a part of one.
- **Sweep:** looking through all surfaces of all Spaces, or through an app's elements by number.
- **Placeholder:** the entry that keeps an app's place in the order when it has no window. Never listed.
- **wid, pid, MRU, CGS, SLS, AX, WS:** window number, process number, most recently used, the two prefixes of the window server's private calls, Accessibility, window server. The code writes them short.
