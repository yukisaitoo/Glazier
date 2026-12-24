# Pictures of windows

The switcher and the Dock previews show a picture of each window. ScreenCaptureKit takes them, one at a time and at some 40 ms each, so the questions are: which call to use, how many to ask for, and how long to wait.

## Which call takes the picture

| | `captureScreenshot` (new in macOS 26) | `captureSampleBuffer` |
| --- | --- | --- |
| Used for | Every window that is not full screen | Full screen windows |
| Why not for all | Fails with `SCStreamError` -3811 for a full screen window whose Space is not showing, and for a background tab. It does work for minimised windows, windows on another Space, windows partly off the screen, and a full screen window whose Space is showing | Makes and destroys a capture stream on each call. On some Macs this leaks window server memory until macOS logs the user out |
| Gives back | A copied image, a little faster at our sizes | A shared surface, faster only for large pictures |

- **A background tab cannot be captured.** `captureScreenshot` gives the same -3811 for one: measured by the fork on macOS 27 with Terminal tabs, where the front tab worked. So a tab's picture is taken while it is in front. Here only the error has been seen, for Terminal windows, without a look at whether they were tabs.
- **After a failure nothing is tried again.** The known cause is a window caught on its way into full screen. It keeps its old picture and the next refresh picks the right call. Falling back to the other call would bring the streams back unnoticed.
- **A frame's status never makes us refuse it.** `captureSampleBuffer` may call a good frame idle for a full screen window on a Space that is not showing, which is the one case it is there for. Odd ones are logged at debug level.

Measured by the fork on 2026-07-11, macOS 26.5.1, 29 windows, the switcher opened 10 times, about 355 captures:

| | `captureSampleBuffer` | `captureScreenshot` |
| --- | --- | --- |
| Window server capture contexts and warnings | about 355 of each | 0 |
| Mean time, small pictures | 706 ms | 644 ms |
| Mean time, up to 5.2 megapixels | 709 ms | 664 ms |
| CPU of `replayd` | 2.0 s | 1.8 s |
| CPU of `systemstatusd` | 4.8 s | 4.7 s |

Both calls cost macOS the same permission checks, about four events per capture. So changing the call cures the leak and not that cost, and fewer captures is the only cure for it. Taking every window again on every Space change was once enough on a busy desktop to exhaust the permission service, and macOS asked for Screen Recording anew. Hence a Space change recaptures only the windows it brings on screen.

## How much is asked for at once

- **Two requests at a time.** `replayd` serves them one by one. A request that is with it cannot be taken back, and one that waits here can be dropped when the switcher closes. The measurement is on `ActiveWindowCaptures.maxInFlight`.
- **At most one capture per window in 200 ms,** and the newest request wins. A request an event made is still owed if the newer one came from a switcher that has closed (`OwedCaptures`).
- **Finding the windows is the costly part** (`SCShareableContent`), so its answer is kept, and asked for again only when a window is missing from it. One search runs at a time. A window it covered and did not list is not searched for again for 10 seconds: an app can make a window unshareable. Only this search writes the kept list. The check for the Screen Recording permission makes the same call and keeps its answer to itself, since it can arrive late and would replace a newer one.
- **A lost answer frees its place after 5 seconds.** Known gap: a search for the windows cannot be taken back, so while `replayd` is stuck, one more can pile up every 5 seconds. Quitting waits for captures that are out, because macOS shows a permission dialog when a process dies with one open. One given up on counts for another 30 seconds.
- **Both waiting lists hold 256.** Beyond that work is dropped and logged, and the next refresh asks again.

## Coming back from the Dock

macOS draws a window small for the whole 0.65 seconds it takes to come out of the Dock. That is just when its return sets off a capture, which would give a tiny window in an empty frame. So all captures of it wait until the animation is over, and then one is taken (`RestoreHolds`).

First the window server is asked if the window has gone back into the Dock meanwhile. The model cannot say, since it hears of that half a second late. The window server's own answer is slow to clear after a restore, so a first yes is checked again a quarter of a second later.

A window that a Space change brings back was never drawn small, and is captured at once.

## A sheet can hang past its window

A capture of a window also draws its child windows. A sheet taller than a small window makes the picture taller than the window, so the capture and the tile take that larger shape (`CaptureArea`). Otherwise the picture would be shrunk into part of the frame. Sheets inside the window, hidden sheets and the children of other windows change nothing.

Attaching a child window sends no event. So the app's other surfaces are only candidates, and each is asked for its parent and whether it shows when the picture is taken.

## Opening the switcher

**The panel takes the keyboard at the press and stays invisible until fresh pictures of all windows in view have landed, at most 300 ms.** Without the wait, a window that kept changing, such as a video, would show its old picture and then jump. The fork waits for the selected window only, for 100 ms. The owner prefers the wait to a jump, also right after a switch, when the 200 ms rule may hold a picture back.

- 300 ms is room for about six windows: the first picture takes some 45 ms and each further one 40.
- The selected window is captured first, then the tiles on screen, then the rest.
- Minimised windows and those of hidden apps are captured and not waited for. A picture known not to come ends its part of the wait, and nothing is waited for without the permission or with the screen locked.
- If Command is let go before then, the panel never appears. The switch happens all the same.
- A picture that lands later replaces the old one at once, without a transition.

## Opening a Dock preview

**A preview shows once the app's icon and a fresh picture of every window it has room for are there, at most 750 ms.** The fork waits 100 ms, and not at all when moving from one app to the next.

- The first preview waits invisibly. A preview that is up goes on showing the app before, and changes over in one step.
- 750 ms is room for about 17 windows. One picture took 41 to 54 ms, and 103 ms in a process that had not asked ScreenCaptureKit for its windows before (`scripts/probe-picture-times.sh`, macOS 27.2.1, 2026-12-22, two apps with one window each).
- An app's icon takes some 56 ms to read the first time, so the icons of all apps with a window are kept.
- A window that takes the place of one that closed during the wait is captured when the preview shows.
- A tile keeps the width its window gives it, also when a sheet makes the picture wider. Which windows fit is decided before the pictures are there.

`AppWindowsPresenterTests` and `PreviewWaitTests` hold these.
