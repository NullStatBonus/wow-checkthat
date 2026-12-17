## Decisions
Bind pcall only in the environment of a test callback that references it. Preserve arguments and all results. Inspect the active target by wrapper identity when a tail call removes the addon frame. Require addon source ownership. Restore the callback environment after dispatch.

## Non-Goals
No global pcall replacement, debug hooks, argument logging or inferred ownership for functions cached outside the callback.
