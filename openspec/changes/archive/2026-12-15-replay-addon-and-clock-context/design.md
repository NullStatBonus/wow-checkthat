## Decisions

Reuse the existing addon list. Track differences from the account default by character as in the pinned AddonList callers. Resolve loadability for the requested character through dependencies. Keep earlier levels unchanged.

Model the one-second difference as a tick between consecutive calls. Require exact equality for simultaneous reads and test midnight and month boundaries independently.

## Non-Goals

No full roster simulation, persistent clock skew or current build claim. See #913 and #900.
