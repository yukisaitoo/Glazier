# Tabs

## Passing a group on to a tab that is not known yet

When a new tab takes over, its window number is not tracked yet, so there is nothing to put into the group. The group is remembered under that number and joined when the window is discovered (`pendingGroupInheritance`).

- **It is remembered while the outgoing tab is held,** from the handover: when the join came first, in the hold branch of `spaceMembershipChanged`. When the leave came first after a create, in `armInheritanceAfterJoin`. During a Space change no handover is recorded, and the hold is paired by time with an unknown window that joined the same Space. The random scenarios never reach those last two ways. Only named tests do.
- **It survives when the new tab is itself replaced before it was found,** as in a burst of Command T. The group is handed on to the next one, if it is of the same app. If there is no next one it stays, because a Space change also takes the window off its Space for a moment. Dropping it splits one window over two groups, and the old one stands as a second tile until its hold runs out after 20 seconds. Ending the hold early instead does not work: while the groups are split, nothing tells a leftover from the window's only group.
- **A tab that was replaced before it was found joins when it is found** (`pendingGroupMembership`), as a member and never as the one shown. Nothing else would link it: it has no token, and its title is already taken by the retired window it replaced. The group is looked up through its members, so it does not matter if the tab that replaced it has gone since. The pairing is by time only, so the entry is dropped when the tab comes on screen in its own right or has found a group by itself.
