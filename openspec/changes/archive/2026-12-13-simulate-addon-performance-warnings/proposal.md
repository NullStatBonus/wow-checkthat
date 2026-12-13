## Why
The level 9 profiler supplied metrics but could not report a warning. Blizzard's handlers and popup actions were stubs on both clients.

## What Changes
Accept a validated profiler message, load the stock warning singleton and dialogs, and restore the captured addon list's row factory.

## Impact
Level 9 character state, optional Blizzard UI source and integration document 29. Existing fixtures and addon versions remain unchanged.
