## Why
Queries with the correct result count can still give addons the wrong branch. Current captures reproduce false answers for enchant slots, idle arenas, absent units, file IDs and equipment eligibility (#938, #939).

## What Changes
Replay individual fields for the six queries using current values on each track. Reuse the instant item provider and retain the pinned Forever enchant wrapper.

## Impact
Level 9 fixtures, tests and candidate verification. No addon version or recording changes.
