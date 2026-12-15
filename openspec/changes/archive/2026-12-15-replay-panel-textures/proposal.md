## Why
Direct calls with empty layout definitions produced blank panels. The Era loader swallowed two measured failures (#494).

## What Changes
Generate layout data from pinned Lua including the Camelot overrides. Preserve errors on direct layout calls and replay W10.

## Impact
Level 9, private calibration and maintainer source checks on both clients.
