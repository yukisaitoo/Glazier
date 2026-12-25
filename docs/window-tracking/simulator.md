# The simulator

Most faults in window tracking are races. A tab goes away 5 ms before its successor is known, and for a moment the window has no tile. By the time anyone looks, all is well again. A test of one captured failure pins one such moment out of thousands.

So the tests also have a make-believe Mac. It knows the truth: which windows are real, which tabs they have, which tab is in front. It turns "the user opens a tab" into the events macOS would send, in several orders, and feeds them to the real reducer. Then it checks what must always hold: **as many tiles as windows, and no tile ever vanishes or doubles.**

The words hold, borrowed Space, mint and handover are explained in docs/window-tracking/README.md "Words".

## The parts

| Type in `Tests/WindowTrackingTests/WindowModel` | Does |
| --- | --- |
| `TestScenario`, `TestUserAction` | What the user does, such as `[newWindow, openTab(0), show]`. A test is this list. |
| `TestInteractionModel` | The make-believe Mac. Knows the truth and says which events each action causes. |
| `TestOsBehaviour` | How this Mac and its apps behave: equal titles, a new window for an old tab, windows at one frame, windows that were there first. |
| `TestUser` | Where the user is, and so what they can do next. |
| `TestReducerRunner` | Feeds events to `WindowEventReducer` and checks the invariants after every step. |
| `TestScenarioSimulator` | Runs a scenario in every order and compares the tiles with the truth. |
| `TestScenarioGenerator` | Makes random scenarios from a number, and shrinks a failing one to a few actions. |
| `RealWorldScenariosTests` | Values captured from real windows, given to a single decision. |

The runner differs from the app in two known ways. The placeholder for an app without windows is missing, so after an app's last window goes, focus ranks are not the ones the app has. And a window whose surface was replaced (docs/window-tracking/discovery.md "When a window is gone") arrives as a stranger, where the app hands it the old one's place.

It sorts the windows by last focus before every input, as the app does. That is not cosmetic: matching a tab title takes the first window that fits. One difference remains: a focus change made while another event is handled is reduced in the app without sorting again.

## Where a new test belongs

- **One decision was wrong:** a test of that decision, with exact values. A failure names the broken rule, and both sides of a race can be written down as two inputs.
- **The reducer took one event wrongly,** such as a late discovery or a tab bar that is gone: the few events that lead there, given to `TestReducerRunner`, in the `WindowEventReducer…Tests` of that subject.
- **The decisions were right and their order was wrong:** a scenario. It then guards every order, and every later change runs through it. Such a fix usually leaves a small rule behind. Test that too, on its own.

Never replace a test of a decision with a scenario. A scenario only says that the number of tiles is right, which is far weaker.

**See the test fail first.** Undo the fix and run it. Do so again after changing the model: a scenario can go on passing for a reason that is no longer the one it was written for. The same holds for an invariant: each has a test that feeds it the fault it exists for.

## Rule out the model first

When a random scenario fails, first ask whether the Mac would ever do that. Each of these mistakes was made once, and each looked exactly like a fault in the app:

| The model said | On a real Mac |
| --- | --- |
| Going to the Space you are on is a Space change | Nothing happens |
| After a Space change, the tab that was in front when it began arrives | The one in front when it ends does |
| Everything must be settled between the two halves of a swap | The halves belong together |
| You can click a tab on a Space you are not on | You cannot see it |
| A new window can open while you stay in full screen | It takes you to its Space |
| A window on the desktop leaves its Space when you come back to it | It never moved |
| A background tab can be found before its window is | Finding it needs the window's tab bar |
| The background tabs of a full screen window can be found | The search starts from tab titles, and those are not read there |
| A tab switch changes neither what is on screen nor any frame | The tab comes on screen, and its frame is read again |
| Asked for its Spaces, a background tab gives no answer | It answers "none" |
| Working in a window leaves the focus order as it was | The app names the window, and it comes first |
| The windows of a Space you leave stay on screen | They are ordered out, and those of the next Space in |
| A tab found behind a minimised window is minimised too | The search takes no window with that mark for a tab |
| Finding a background tab has no consequence | The tab bars of all the app's windows are read again |

## What was measured

From live captures on macOS 26, 2026-07-18 unless noted.

- **Switching to a tab uses the tab's own window.** All eight switches watched did. A new window number for an old tab (a mint) happens only when the tab's window no longer exists. The old number then stays alive and answers questions.
- **A switch sends, in this order:** the incoming tab joins the Space, the outgoing one is ordered out, it leaves the Space, the incoming one is ordered in. **A new tab sends:** created, joins, the old tab is ordered out, it leaves. Created always comes before the leave, since the new tab is what pushes the old one back.
- **Going to another Space** orders its windows in and those of the old one out, before macOS says that the Space changed (`testLeavingFullscreenDoesNotRefrontTheAppsOtherWindows`).
- **A background tab is on no Space.** Every question about one gave an empty list.
- **Full screen resizes only the tab in front.** The others stay as they were, 920 × 436 beside 1440 × 900. A tab keeps the frame it had when it was last in front.
- **The second tab makes the window taller,** by the tab bar: Terminal went from 757 × 547 to 757 × 583, with the background tab at 757 × 543. So the two disagree on height for as long as they live. In full screen the bar takes its room from the content.
- **Terminal makes its window title from more than the tab's:** `~/Documents — -zsh ▸ -zsh — 80×23` for a tab called `~/Documents`. No title ever matches. Finder is the opposite: every window has its folder's name, and all of them match.

Not measured: what the window server says of a tab that has just gone to the back in a full screen window, and how it answers for a window that is between two Spaces. The model leaves both questions open. When such a window comes on screen is not measured either: the model says so after it has joined its Space.

## What keeps a scenario honest

- **A second passes between two actions.** Events of one action are milliseconds apart, and the reducer tells "at the same time" by half a second. Without the gap, holds stay on that would be over in real use, and a held window is spared the very rules under test.
- **A hold's end is checked** when its replacement is found, and not before. An early check would schedule another one, which the model never plays.
- **A question is asked before it is answered.** Opening the switcher notes which windows are known then, so the answer never covers a window found meanwhile.
- **Background tabs are found last,** as in the app. A window that was there from the start needs the switcher opened twice.
- **A Space change takes about half a second,** so its end arrives after the next action. This is how "the switcher is opened in the middle of a Space change" is tested. Only one action late, and only this: everything else really does land within milliseconds, and holding it back gives false failures.

## The orders events can arrive in

Every scenario runs in twelve orders: 3 × 2 × 2. They are fixed, so a failure comes back.

- **How answers land:** as asked, in reverse, or with the Spaces and phantom answers first.
- **Which half of a handover comes first.** The join and the leave travel separately, and nothing pins their order. Every capture has the join first, so the other order rests on reasoning: if a scenario fails only there, doubt the model first. What gets swapped is a join and the next leave of a *different* window from the same Space. One window leaving a Space and joining another is a window that moves, and swapping that would invent a window on no Space.
- **Whether a tab title read lands one action late.** One did on a real Mac, 800 ms after the click that made it old. It is the one read that really queues.

## What must hold after every step

`TestReducerRunner` checks these. Each has a comment there.

1. A group with a claim to the screen shows a tile.
2. **The windows of a group agree on their frame, as far as the way the group was made vouches for it.** If only their looks joined them, the whole frame must match: that is exactly how one window steals from another. If macOS said there are tabs, only the width must. A tab bar changes the height, and after Merge All Windows the tabs keep their old positions for good. The width held in every case measured. Exempt are windows that are held, still being judged or without a size, and any group with a full screen window: its tabs rightly wear several frames.
3. The focused window is never hidden.
4. A real window on a Space is never taken for a tab.
5. A window on no Space, in no group and not held is hidden.
6. A group shows the tab that was focused last among those that can be drawn.
7. **Settling twice changes nothing.** Every single frame can look right while a group is made anew each time, and an open switcher then flickers for ever. After a join this check waits, since the leave may be a millisecond away.

At the end of a scenario the simulator also counts windows and tiles. During it, it wants one tile for each window but not necessarily the tab in front, because a held tab is rightly the tile for a moment. A tile must also not fall back to the app's icon once its window had a picture. **The count cannot tell whether tabs were found:** a tab that was missed is on no Space, so it is hidden anyway. Scenarios about finding tabs therefore turn on `requireCompleteGroups`.

## Random scenarios

A number always gives the same scenario, so a fixed range of them runs as an ordinary test. The behaviour of the Mac is drawn along with the actions: two desktops, equal titles, and up to three windows that were there first, some in full screen. The random scenarios want complete groups too. Only actions a user could perform are made, also while shrinking.

**Windows at one frame are left out of them,** because the known faults below would stop every run. Named scenarios have the cases that work.

`knownFailingSeeds` should stay empty. After any change to `scenario(seed:)`, work it out anew, since each number then stands for another scenario. A fix whose scenario still fails for another reason needs a test of its own: a known failure is skipped whole.

## Windows that were there first

Watching a window from its birth is the one case in which a rule built on history cannot fail. So the simulator can also start with windows it sends no events for. All there is to go on is what can be read at that moment: the tab bar and the frames. Such a scenario opens with the switcher shown twice, once to find the windows and once for their background tabs. The app does both at launch.

## Adding a capture

1. Run `/usr/bin/log stream --level debug --style compact --predicate 'subsystem == "com.yukisaitoo.Glazier" AND category == "windows"'` into a file. Check that lines arrive: debug lines are only made while something listens. There is one line per event, with what the reducer made of it. Tab reads are the `axTabGroup` lines.
2. Do the thing once, as a user would.
3. For frames, Spaces and state, run `scripts/probe-desktop-model.sh` right after. It shows the state after the event only, without subroles and tab titles.
4. Write the raw values into a `CapturedWindow`, with a comment that says app, macOS version, date and gesture. Nothing worked out belongs in it, such as "is a tab".
5. If it has two or more windows and means something without further state, add it to `frameCorpus`.

**Never change the numbers to make a test pass.** If the behaviour changed, change what is expected. If the capture shows a race, it shows one side of it: write down which order is certain, and test every order that is not.

`frameCorpus` exists because every theft captured so far was one fault: a window at one frame grouped with a window at another. The corpus is run through both ways a group is made, so a third way would have to pass too. Its one exception is Merge All Windows, and only for the way that looks at frames. See docs/window-tracking/tabs.md "Merge All Windows".

## What it does not cover

- **The app names a window when the user turns to it,** and not again for a tab they open or select there. The switch itself brings that tab forward, so a scenario cannot show what happens when the app's answer comes late or names another tab.
- **A tab opened in a window that is between two Spaces** is put on its Space at once, so a rule that only fails while such a window has no Space is never tried. Left until a capture shows what macOS sends.
- **The background tabs of a full screen window that was there first** stay unknown until each is visited. This is accepted: the window shows its one tile either way, and a visit repairs it. The tab count is no help, since nothing was ever read there. Looking one level deeper is not the way in: it reaches the bar in Finder and Script Editor but not in Terminal and TextEdit, and a full screen window that reads tabs in only some apps can claim a desktop window's tab. A real fix would go through the toolbar's own window: `SLSCopyAssociatedWindows`, its bounds, hit tests, and up to the window. That needs it on screen, one window server call and up to a dozen Accessibility calls for each window and read.
- **A minted tab whose leave arrives before its join loses its group.** No capture shows that order. If one ever does: when an unknown window joins the visible Space, hold the known window that left it within the last half second. To see it, run `[newWindow, openTab(0), switchTab(0, tab: 0), show]` with duplicate titles, new windows for tabs and the swapped order, without the exception for mints.
- **Bursts of Space events,** as Mission Control sends them. Many joins and leaves on one Space make pairing ambiguous, and that has never been run.
- **The tabs of a minimised window that was there first.** Nobody has measured whether they carry the mark for minimised. If they do not, a tab of one can be filed under another window of the app: the minimised window is left out of the count, and the tab then fits the other window's. To see it: two windows with two tabs each, one of them minimised between the first and the second time the switcher is shown.
- Not modelled: dragging a tab out, closing a window, moving a window in Mission Control, several displays, hidden apps, and the tabs of apps other than Finder and Terminal. Dragging one tab between two groups was never captured whole: a tab lands in a window only if dropped exactly on its bar, and in TextEdit Command T opens the fonts.

## Known faults

Each has a test that says what should happen and is expected to fail (`testKnownFault…` in `TestScenarioSimulatorTests`). It turns red when the fault is gone. All were found by the simulator, and none has been seen on a Mac.

| What goes wrong | When | Where |
| --- | --- | --- |
| **A window has no tile** until the new tab is found | Two windows of an app at one frame, one with tabs, and a new tab opens in the other | `TabGroupResolver.resolveGroup` folds the outgoing tab into the neighbour. Its successor is not known yet, so the handover does not speak |
| **A tab is filed under the wrong window,** for good. Selecting it leaves the other window without a tile for a moment | Two windows at one frame on one desktop with three tabs each when Glazier starts. Not in Terminal, whose tabs are not found by title | `resolveGroup`: the count vouches for each window alone. `matchByTitle` then never takes a tab from a group that is on screen |
| **Tabs of two windows change places** | The same on two desktops with equal titles, when a tab opens and a read of the old tab's bar lands late | `matchByTitle`: the check for a window at the same frame on another Space asks for the reader's own Space, and that is a lent one by then |
| **The tile is the wrong tab** until the window has focus again | The user goes to a tab nobody has seen yet and back before it is found | `inheritGroupOnArrival` makes the late tab the one shown, though the old one is on screen again |
| A hidden tab keeps the note of its old Space until the next event. Nothing shows | A window with three tabs goes full screen and changes tabs, and the leave arrives before the join | `makeActiveTabRepresentative` does not settle the group |
