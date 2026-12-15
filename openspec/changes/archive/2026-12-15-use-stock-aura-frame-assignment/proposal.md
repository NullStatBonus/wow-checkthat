## Why
The Forever custom aura template used local assignment logic even when Blizzard's group manager was available.

## What Changes
Route fixture auras through the pinned priority table and group manager. Reuse the existing frame pool, public button display and standalone fallback.

## Impact
Forever source-enabled tests and the pinned UI check. No addon or plan changes.
