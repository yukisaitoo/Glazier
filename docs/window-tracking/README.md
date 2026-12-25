# Window tracking

`Sources/WindowTracking` keeps the list of windows that the switcher, the Dock previews and snapping work with: which windows exist, on which Space, in which order they were used, and which of them the user can see. It came from the AltTab fork and is Glazier's own code now.

These files explain what cannot be seen in one place in the code: rules that several types share, what was measured, and fixes that were tried and are wrong. A reason that concerns one function is in its comment.

| File | Read it before you change | Its code |
| --- | --- | --- |
| [tabs.md](tabs.md) | Which windows are listed, or what happens when a tab comes or goes | `Reducer/` |
| [focus.md](focus.md) | The focus order, or how a window is brought to the front | `Focus/` |
| [discovery.md](discovery.md) | How windows are found, which ones count, titles, and when one is gone | `Discovery/` |
| [spaces-and-visibility.md](spaces-and-visibility.md) | Space changes, phantoms, minimising | `Spaces/`, `PhantomWindowDetector` |
| [captures.md](captures.md) | Pictures of windows | `WindowCapture/` |
| [calls.md](calls.md) | How other apps are asked: lanes, retries, the search by number, observers | `Scheduling/`, `Accessibility/` |

The rest: `Events/` hears macOS, `Reducer/` decides what follows, `WindowModel/` holds the live apps and windows, `WindowServer/` asks the window server, and `Support/` has what any of them may use.

What macOS itself does is in [window-tracking-facts.md](../research/window-tracking-facts.md).

## Who knows what

Three sources, and each is believed only about its own subject.

- **The window server** knows the surfaces on the screen: frame, level, Space, on screen or not, minimised, full screen. It never waits for an app.
- **The app, through Accessibility,** knows what its windows are: title, kind, and which one has focus. It may be slow or hung, and is only ever asked off the main thread.
- **macOS, through `NSWorkspace`,** knows which app is in front.

## From an event to a changed list

```
window server event ─┐
app's notification ──┤                                                ┌─> the live windows
an answer lands ─────┼─> TrackingStateBridge ────> WindowEventReducer ┤
a timer fires ───────┘     (snapshot of the model)    (pure)          └─> effects: ask, capture, redraw
```

`WindowEventReducer.reduce` takes the whole state and one input, changes the state and returns a list of effects. It asks nobody and knows no clock: the time comes with the input. So a log of real events can be played again as a test. The bridge takes the snapshot, applies the result and carries out the effects, all in one turn on the main thread. Whatever the reducer remembers between two inputs must be in `TrackingState.Carried`, or it is empty the next time.

The reducer says what happens when. The hard single decisions are in pure types of their own: `PhantomWindowDetector`, `WindowAdmissionResolver`, `AttentionModel`, `FocusIntentPolicy`, `RetryPolicy` and `SurfaceAcquisitionPolicy`.

## Words

- **Tile:** what the switcher shows for one window. A window with five tabs has one tile.
- **Background tab:** a tab that is not the one in front. It is a window of its own to macOS.
- **Phantom:** a window macOS has and the user cannot see, such as a Slack window that was closed, or a background tab.
- **Latch:** a verdict that is kept until something better is known. It is used for phantoms, because the full check runs only now and then.
- **Attention:** where the user is, told from focus and clicks. **Exact attention** is a signal that names one window.
- **Surface:** anything the window server draws: windows, menus, tooltips.
- **Element:** what Accessibility gives for a window or a part of one.
- **Sweep:** looking through all surfaces of all Spaces, or through an app's elements by number.
- **wid, pid, MRU, CGS, SLS, AX, WS:** window number, process number, most recently used, the two prefixes of the window server's private calls, Accessibility, window server. The code writes them short.
