# Focus

"Which window did the user use last?" decides where the switcher starts, which tab stands for its window, what a snap acts on, and what the Dock previews show first. The answer is one list, the focus order, with the current window first.

Focus is hard to read because macOS moves far more windows to the front than the user does. And it is hard to set, because no single call puts another app's window in front.

## Only two things may move a window to the front of the order

- **An attention decision.** The user clicked a window, or an app said which of its windows has focus.
- **A repair.** The first window closed and something has to take its place, or a tab group shows another tab. That is no claim about the user.

An app that is only known by its placeholder, having no windows, also moves up when it becomes active. Glazier does not list it.

**Glazier's own switch is not on the list.** Picking a window asks macOS to focus it. The order moves when macOS says it happened. If the order moved at once and the focus did not take, nothing would ever put it right: the app that kept the focus has no reason to say anything.

**The window server is not on it either.** It says that a window came forward (808) or came on screen (815), and those are facts about windows. In twelve ways of moving focus, recorded with all sources on one clock:

- Accessibility named the window in 10 of 12, and was the first to name it in 8.
- The window server never named a window that Accessibility had not already named, and was always later: 0.5 to 4 ms for a window raised inside its app.
- When an app is activated, it sends its event once for each of the app's windows on the Space. That is a set and not an answer.

So a wake or Mission Control, which show every window again, need no rule of their own.

**One exception.** WeChat puts its window away instead of closing it, and brings the same one back without a create event. Its coming on screen, while its app is in front, is remembered. When the window is found it takes the place that belongs to that moment, behind anything focused since. Known gap: a surface refused for a long time and accepted much later still lands at that old moment.

## The way of a decision

```
an app becomes active            the app names its window          the user clicks a window
or a focus read comes back       (Accessibility notification)      of another app
        |                                 |                                 |
        |                       wait until the app is quiet                 |
        +---------------------------------+---------------------------------+
                                          v
                 AttentionDriver     what does this event say?
                 AttentionModel      who has attention now?
                                          |
                                          v
                 .attentionCommitted -> WindowEventReducer -> the order
```

`AttentionEngine` is the shell around the two: it knows which process a number belongs to, and it waits. A decision is carried out in the same turn that made it. One turn later, the switcher could draw a frame from the old order.

A decision that names a window nobody has found yet waits for its window server row. If the row is missing, belongs to another process or is no window, the decision is dropped and not guessed.

## Attention is two facts

**Which app is in front** comes from macOS, or from a click. **Which window of an app is focused** comes from that app. The two are never compared. The current window is looked up: the focused window of the app in front.

This settles most disputes by itself. A late answer from an app the user has left is true about that app and moves nothing now. Going back to the app then lands on that window without another question.

- **"Nobody has said" is an answer.** Activating an app that has never named a window asks it once (at most 250 ms). If it does not know, the order stays as it is. The last confirmed window is a duller answer than a guess from what lies on top, and a safer one.
- **The question keeps the time it was asked at.** If the app has spoken for itself meanwhile, that is newer and stays.
- **After Glazier's own switch, the app's old answer is not used.** The activation it causes arrives first, and what the app last said is the window being left. Using it would put that window on top. The answer that is on its way moves the front, even if it names the window that was known already.
- **The same tile is not always a repeat.** A tab that was just given a window of its own is still named on its old group's tile. Going back to that group must count as a move.
- **What an app said is forgotten** when the process ends, when the window is gone, or when the window is minimised and another one took its place in front. Otherwise the app naming it again would look like a repeat.

An app that was in front before Glazier started never becomes active in Glazier's eyes. So the app in front is also read from the model before each answer is weighed.

## An app is believed once it stops talking

An app that raises all its windows makes each of them its key window in turn, 29 ms apart, and reports every step. Each report is true, and the run ends where it began. So the last one counts: **each app's answers wait for 60 ms of quiet after the user pressed something in the last half second, and 200 ms otherwise.** The longer time covers a measured run of 150 ms that a program caused.

A click is not made to wait. It keeps its time of arrival, so a click during the wait wins.

Making the wait longer is not free. Every real switch is late by the same amount, and the fastest a person ever did was 219 ms. Raises further apart than the wait still scramble the order.

One case cannot be seen by anyone: a click on another window of an app that is in front and hung. No source says a thing.

## When the first window goes

**macOS never moves focus to another app because a window closed.** So the next window of the *same* app takes the front, and not the next one in the order. After a REAPER dialog closed, the order put a Finder window first that had been left minutes before, and nothing corrected it: focusing the window that already has focus sends no event.

- If the app has no other window, nothing is moved.
- Minimised windows, background tabs and phantoms do not count, since the user cannot see them.
- Minimising the first window is the same case. Minimising one of an app in the background is not.

**A new window does not take the front by being born.** Otherwise an app that finishes starting behind the user, or a burst of new windows, would take it. If it really has focus, its app says so.

**App Exposé** shows all windows of the app again around the click that picks one, before or after it. Only the picked one moves.

## The app names a background tab

That is what a tab switch looks like from here. The tab becomes the one its group shows, and then the group moves to the front. See docs/window-tracking/tabs.md for how a tab that is not in a group yet is joined to one at this moment.

## Two switches at once

Bringing a window of another app to the front takes several calls, in `Window.focus()`. Only one of them puts the app in front (`_SLPSSetFrontProcessWithOptions`). The others, the click that makes the window key and the raise, only move the window in the stack. Bringing the window out of the Dock and the raise are Accessibility calls, so each can wait a second for a busy app, and finding a renewed element takes up to 1.25 seconds more. The user switches again in 200 ms.

So two switches can run at once and finish in either order. When the older one's raise lands last, the menu bar belongs to the new app while the old app's window lies on top.

`FocusIntentPolicy` keeps them apart:

- **Only the newest may go on.** Each switch checks before each step.
- **An older one that has already moved something owes a repair.** A call to another process cannot be taken back, so the newest window is brought forward again. It owes nothing if it moved nothing yet, if it aims at the same window, or if the newest switch is more than a second old: by then the user may have chosen something else.
- **One repair for each switch, not one for each late step.** A repair is not a new switch, so it cannot cause another repair.
- **A window of Glazier's own** also ends what is under way, with nothing to repair.
- **A window coming out of the Dock** is the one step before anything has moved, so it owes nothing. Repairing it is useless: macOS is still drawing it out of the Dock and draws it on top afterwards. It would take a repair after the animation, which this is not.
- **The Space that was left is always put right** once the app was brought forward, also by an older switch.

## Hearing where the focus landed

After a switch the app is asked which window it has focused. Until it answers, for at most a second after the last step, what it said before the switch is not used.

So a switcher opened again within that moment still starts on the window the user came from. That is on purpose: moving the order early is what the first section rules out.

- **The first answer can be too early.** The calls come back before the app has moved its focus. Measured in a macOS 27 VM on 2026-10-04: 7 ms after the switch Finder still named the window before. An answer that names another window of the app is asked for again, up to three times, 100 ms apart. If it stays, the switch did not take. Answers take 16 ms at the median and 181 ms at the 75th percentile.
- **No answer is not an answer.** A busy app that recovers says nothing by itself, so the question is asked again for up to 60 seconds. Measured in the same VM on 2026-10-21 with Finder stopped for 5 seconds: without this the order never moved.

## Checking that it worked

Every step can report success and another app's window still lies on top. A report showed it on macOS 26.6.2 with Zoom, Finder and Terminal: covered from 30 to 150 ms after the switch, and nothing changed it by itself. A second raise did.

So the stack is read once, 150 ms after the switch. If an ordinary, visible window of another app overlaps the target from above, the target is raised again. Only the raise is repeated: the app is in front already, and the made-up click must not be sent twice. Nothing is done if there was a newer switch, if another app is in front, or if the window above belongs to the same app. Right before the raise the app must still name the target as focused. The user's own clicks do not count as a switch of Glazier's, so asking about newer switches is not enough. After one second the check gives up.

## Known gaps

Left as they are. Each needs two switches into the same app, or a race inside one window server call, and no report shows one.

- A repair is not followed up. If the app still names the window before it, that is believed.
- An answer names an app and not the switch it belongs to. "No focused window" to an older switch ends the wait of a newer one into the same app.
- A newer switch that starts between the decision to repair and the repair can leave the menu bar with the repaired app.
- A switch that waits for a free worker is dropped if its window goes away meanwhile.
