## Why
The offline loader could report a successful load for an unavailable stock addon or reject valid XML during a timer. Tooltips and idle queries also differed from recorded results.

## What Changes
Require H4, I12, M15 and T3 replays. Apply client-specific availability, preload and rejection rules. Keep XML compilation available to the loader during callbacks. Support fixture spell details and correct idle mastery and scenario results.

## Impact
Level 9 harness, verification tools and author guidance. No player addon changes.
