# WindowSurfaceInventory — Specs

The inventory is the physical WindowServer plane. It retains surfaces which are not switch destinations so
AX tab adoption and parent-surface resolution can still reason about the complete app layout.

## Snapshot ordering

A whole all-Space scan receives its sequence before leaving main. Targeted event/discovery mutations receive
later sequences as they happen. When the full answer lands:

- a newer full snapshot makes the entire older answer stale;
- a row upserted after issue survives even when absent from the older answer;
- a row removed after issue cannot be resurrected by the older answer;
- a process exit fences every row of that pid, including surfaces not yet present in the inventory;
- rows untouched since issue are replaced normally.

Downstream discovery and physical reevaluation consume the rows accepted by this inventory, not the original
snapshot payload. Otherwise a rejected old row could still overwrite the live model after missing the cache.

A targeted query is fenced the other way round. Its answer can land after its window closed, and written back that
window would be alive again: a query a click or a focus change made would track it and give it a tile. So each query
is stamped when it is issued, and a row whose window or process was removed since is dropped. Only a removal counts.
Two answers about a living window are both let in, whichever lands first. The removals are recorded only while a
query is out, and apart from the fences above, because a full snapshot drops those while an older query may still be
on its way.

Window numbers are unique for the login session. Removal tombstones exist to protect against outstanding old
queries, not because numeric reuse is expected.

## Capture area

A ScreenCaptureKit capture of a window also draws its child windows, so it covers the union of the window's
frame and the frames of its visible same-process descendants. A sheet taller than a small window hangs past
its bottom edge, and the capture and the tile must take that larger shape, or the picture is shrunk into
part of a frame shaped like the window alone. A sheet inside the window, an ordered-out sheet, other windows
and their children, and cross-process or cyclic chains change nothing; a child of a child counts.

Attaching a child window posts no event, so the inventory only proposes the app's non-destination surfaces as
candidates; their parent and visibility are re-read from the WindowServer when the capture is taken.

## Parent traversal

WindowServer parent ids are private and not trusted to form a finite, same-process tree. Traversal follows
at most 32 same-process, acyclic parent rows and keeps the last trustworthy row when the next edge is
missing, cyclic, or cross-process. `representativeWid` walks the inventory's own rows with the same stops
but no depth cap; the cycle stop alone keeps it finite. In a cycle a representative has a representative of its own, so
it is looked up once and never again on the result.

## Query guard

The private WindowServer iterator accepts only requested, unique rows and cannot advance more times than the
number of unique requested windows.

## First summon during discovery

The first summon retains the existing bounded launch grace while the initial full inventory is absent or any
requested surface description is still pending. One early window does not establish that the inventory is
complete: TextEdit can arrive before the frontmost Finder tab group. Successful descriptions and failed
acquisitions release their pending entry; removed surfaces and exited processes cannot retain it. Once all
requested descriptions have landed, the first summon shows at once, like every other. Subsequent summons do
not use this startup gate.

In Glazier: there is no such wait. The switcher opens on what is tracked so far, and the open panel updates as
windows arrive. `isDiscoveryPending` is read only by the probes, through `Desktop.isDiscovering`, to know when the
inventory is over.
